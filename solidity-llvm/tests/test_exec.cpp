#include <gtest/gtest.h>
#include <memory>

#include <llvm/IR/Instructions.h>
#include <llvm/IR/Module.h>
#include <llvm/IR/Verifier.h>

#include "solc/codegen/CodeGen.h"
#include "solc/exec/ExecLowering.h"
#include "solc/lexer/Lexer.h"
#include "solc/parser/Parser.h"
#include "solc/sema/Sema.h"

// исходник -> размеченный IR -> исполнимый модуль
struct Lowered {
    std::unique_ptr<solc::codegen::CodeGen> cg;   // держит LLVMContext живым
    solc::exec::ExecResult                  res;
};

static Lowered lowerExec(const char* src) {
    solc::DiagnosticEngine d;
    solc::Lexer lex(src, d);
    solc::Parser p(lex, d);
    auto c = p.parseContract();
    if (!c) return {};
    solc::sema::SemanticAnalyzer sa(d);
    if (!sa.analyze(*c)) return {};
    auto cg = std::make_unique<solc::codegen::CodeGen>(d);
    auto mod = cg->generate(*c);
    if (!mod) return {};
    auto res = solc::exec::lowerForExecution(*mod);
    return {std::move(cg), std::move(res)};
}

static const char* kCounter =
    "contract Counter {\n"
    "  uint256 public value;\n"
    "  address public owner;\n"
    "  function increment(uint256 delta) public returns (uint256) {\n"
    "    require(msg.sender == owner);\n"
    "    value = value + delta;\n"
    "    return value;\n"
    "  }\n"
    "  function isOwner(address who) public returns (bool) {\n"
    "    return who == owner;\n"
    "  }\n"
    "}\n";

TEST(Exec, LoweredModuleVerifies) {
    auto l = lowerExec(kCounter);
    ASSERT_NE(l.res.mod, nullptr) << l.res.error;
    EXPECT_FALSE(llvm::verifyModule(*l.res.mod, nullptr));
}

// после понижения не остаётся ни одного обращения в адресное пространство 1
TEST(Exec, NoStorageAddressSpaceLeft) {
    auto l = lowerExec(kCounter);
    ASSERT_NE(l.res.mod, nullptr) << l.res.error;
    for (auto& f : *l.res.mod)
        for (auto& bb : f)
            for (auto& inst : bb) {
                if (auto* ld = llvm::dyn_cast<llvm::LoadInst>(&inst))
                    EXPECT_EQ(ld->getPointerAddressSpace(), 0u);
                if (auto* st = llvm::dyn_cast<llvm::StoreInst>(&inst))
                    EXPECT_EQ(st->getPointerAddressSpace(), 0u);
            }
}

// storage — массив на все использованные ячейки; у Counter их две
TEST(Exec, StorageArrayCoversAllSlots) {
    auto l = lowerExec(kCounter);
    ASSERT_NE(l.res.mod, nullptr) << l.res.error;
    auto* g = l.res.mod->getNamedGlobal("scsa_exec_storage");
    ASSERT_NE(g, nullptr);
    auto* arr = llvm::dyn_cast<llvm::ArrayType>(g->getValueType());
    ASSERT_NE(arr, nullptr);
    EXPECT_EQ(arr->getNumElements(), 2u);
    EXPECT_TRUE(arr->getElementType()->isIntegerTy(256));
}

// встроенные функции получили тела, наружу смотрят только функции рантайма
TEST(Exec, OnlyRuntimeSymbolsStayExternal) {
    auto l = lowerExec(kCounter);
    ASSERT_NE(l.res.mod, nullptr) << l.res.error;
    for (auto& f : *l.res.mod)
        if (f.isDeclaration())
            EXPECT_TRUE(f.getName().starts_with("scsa_rt_")) << f.getName().str();
    auto* sender = l.res.mod->getFunction("evm.msg_sender");
    ASSERT_NE(sender, nullptr);
    EXPECT_FALSE(sender->isDeclaration());
    EXPECT_NE(l.res.mod->getFunction("scsa_exec_dispatch"), nullptr);
}

// конструкции, которые исполнять не умеем, дают ошибку, а не неверный модуль
TEST(Exec, MappingIsRejected) {
    auto l = lowerExec(
        "contract C {\n"
        "  mapping(address => uint256) balances;\n"
        "  function f(uint256 a) public { balances[msg.sender] = a; }\n"
        "}\n");
    EXPECT_EQ(l.res.mod, nullptr);
    EXPECT_NE(l.res.error.find("scsa.map_elem"), std::string::npos) << l.res.error;
}
