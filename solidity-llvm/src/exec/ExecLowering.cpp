#include "solc/exec/ExecLowering.h"

#include <algorithm>
#include <vector>

#include <llvm/IR/Constants.h>
#include <llvm/IR/DebugInfo.h>
#include <llvm/IR/GlobalVariable.h>
#include <llvm/IR/IRBuilder.h>
#include <llvm/IR/Instructions.h>
#include <llvm/IR/Verifier.h>
#include <llvm/Support/raw_ostream.h>
#include <llvm/Transforms/Utils/Cloning.h>

namespace solc::exec {

namespace {

constexpr unsigned kStorageAS = 1;

// номер ячейки, если ptr — константа inttoptr(N) в addrspace(1); null — это ячейка 0.
// -1, если адрес вычисляется во время исполнения
long constSlotOfPtr(const llvm::Value* ptr) {
    if (const auto* pn = llvm::dyn_cast<llvm::ConstantPointerNull>(ptr))
        return pn->getType()->getAddressSpace() == kStorageAS ? 0 : -1;
    const auto* ce = llvm::dyn_cast<llvm::ConstantExpr>(ptr);
    if (!ce || ce->getOpcode() != llvm::Instruction::IntToPtr) return -1;
    const auto* ci = llvm::dyn_cast<llvm::ConstantInt>(ce->getOperand(0));
    if (!ci) return -1;
    return static_cast<long>(ci->getZExtValue());
}

bool isStoragePtr(const llvm::Value* ptr) {
    return ptr->getType()->isPointerTy() &&
           ptr->getType()->getPointerAddressSpace() == kStorageAS;
}

// функция контракта, а не служебное объявление
bool isContractFunction(const llvm::Function& f) {
    if (f.isDeclaration()) return false;
    auto n = f.getName();
    return !n.starts_with("evm.") && !n.starts_with("scsa.") && !n.starts_with("scsa_");
}

}  // namespace

ExecResult lowerForExecution(const llvm::Module& src) {
    auto m = llvm::CloneModule(src);
    llvm::StripDebugInfo(*m);
    auto& ctx = m->getContext();

    auto* i32    = llvm::Type::getInt32Ty(ctx);
    auto* i64    = llvm::Type::getInt64Ty(ctx);
    auto* i256   = llvm::IntegerType::get(ctx, 256);
    auto* voidTy = llvm::Type::getVoidTy(ctx);
    auto* ptrTy  = llvm::PointerType::get(ctx, 0);

    // --- 1. то, что исполнять не умеем: отказ вместо неверного модуля ---
    for (const char* name : {"scsa.external_call", "scsa.map_elem", "scsa.opaque_store",
                             "evm.selfdestruct"}) {
        if (auto* f = m->getFunction(name)) {
            if (!f->use_empty())
                return {nullptr, std::string("контракт использует ") + name +
                                     " — исполнение такого IR не поддерживается"};
            f->eraseFromParent();
        }
    }

    // --- 2. storage: сколько ячеек и где к ним обращаются ---
    std::vector<llvm::Instruction*> storageInsts;
    long maxSlot = 0;
    for (auto& f : *m)
        for (auto& bb : f)
            for (auto& inst : bb) {
                llvm::Value* ptr = nullptr;
                if (auto* ld = llvm::dyn_cast<llvm::LoadInst>(&inst)) ptr = ld->getPointerOperand();
                if (auto* st = llvm::dyn_cast<llvm::StoreInst>(&inst)) ptr = st->getPointerOperand();
                if (!ptr || !isStoragePtr(ptr)) continue;
                long slot = constSlotOfPtr(ptr);
                if (slot < 0)
                    return {nullptr, "обращение к storage по вычисляемому адресу в функции '" +
                                         f.getName().str() + "' — не поддерживается"};
                maxSlot = std::max(maxSlot, slot);
                storageInsts.push_back(&inst);
            }

    const long nSlots = maxSlot + 1;
    auto* storageTy = llvm::ArrayType::get(i256, nSlots);
    auto* storageG = new llvm::GlobalVariable(
        *m, storageTy, false, llvm::GlobalValue::ExternalLinkage,
        llvm::ConstantAggregateZero::get(storageTy), "scsa_exec_storage");

    for (auto* inst : storageInsts) {
        const bool isLoad = llvm::isa<llvm::LoadInst>(inst);
        unsigned opIdx = isLoad ? llvm::LoadInst::getPointerOperandIndex()
                                : llvm::StoreInst::getPointerOperandIndex();
        long slot = constSlotOfPtr(inst->getOperand(opIdx));
        auto* gep = llvm::ConstantExpr::getInBoundsGetElementPtr(
            storageTy, storageG,
            llvm::ArrayRef<llvm::Constant*>{llvm::ConstantInt::get(i64, 0),
                                            llvm::ConstantInt::get(i64, slot)});
        inst->setOperand(opIdx, gep);
        inst->setMetadata("scsa.storage", nullptr);
    }
    // адресного пространства 1 больше нет — возвращаем обычную раскладку хоста
    m->setDataLayout("");
    m->setTargetTriple("x86_64-unknown-linux-gnu");

    // --- 3. контекст вызова: глобали, которые заполняет рантайм ---
    auto mkCtx = [&](const char* name) {
        return new llvm::GlobalVariable(*m, i256, false, llvm::GlobalValue::ExternalLinkage,
                                        llvm::ConstantInt::get(i256, 0), name);
    };
    auto* gSender = mkCtx("scsa_exec_sender");
    auto* gValue  = mkCtx("scsa_exec_value");
    auto* gTime   = mkCtx("scsa_exec_timestamp");
    auto* gNumber = mkCtx("scsa_exec_number");

    // тело для объявленной встроенной функции: вернуть значение глобали нужной ширины
    auto defineReader = [&](const char* name, llvm::GlobalVariable* g) {
        auto* f = m->getFunction(name);
        if (!f) return;
        if (f->use_empty()) { f->eraseFromParent(); return; }
        llvm::IRBuilder<> b(llvm::BasicBlock::Create(ctx, "entry", f));
        llvm::Value* v = b.CreateLoad(i256, g);
        b.CreateRet(b.CreateTruncOrBitCast(v, f->getReturnType()));
    };
    defineReader("evm.msg_sender", gSender);
    defineReader("evm.tx_origin", gSender);   // один участник: инициатор == отправитель
    defineReader("evm.msg_value", gValue);
    defineReader("evm.block_timestamp", gTime);
    defineReader("evm.block_number", gNumber);

    // откат: управление уходит в рантайм и оттуда не возвращается
    auto* rtRevert = llvm::Function::Create(llvm::FunctionType::get(voidTy, false),
                                            llvm::Function::ExternalLinkage, "scsa_rt_revert", *m);
    rtRevert->setDoesNotReturn();
    if (auto* f = m->getFunction("evm.revert")) {
        if (f->use_empty()) {
            f->eraseFromParent();
        } else {
            llvm::IRBuilder<> b(llvm::BasicBlock::Create(ctx, "entry", f));
            b.CreateCall(rtRevert);
            b.CreateUnreachable();
        }
    }

    // --- 4. обёртки функций контракта ---
    auto* rtArg = llvm::Function::Create(llvm::FunctionType::get(voidTy, {i32, ptrTy}, false),
                                         llvm::Function::ExternalLinkage, "scsa_rt_arg", *m);
    auto* rtResult = llvm::Function::Create(llvm::FunctionType::get(voidTy, {ptrTy}, false),
                                            llvm::Function::ExternalLinkage, "scsa_rt_result", *m);

    std::vector<llvm::Function*> contractFns;
    for (auto& f : *m)
        if (isContractFunction(f)) contractFns.push_back(&f);

    std::vector<llvm::Function*> wrappers;
    for (size_t i = 0; i < contractFns.size(); ++i) {
        auto* f = contractFns[i];
        auto* w = llvm::Function::Create(llvm::FunctionType::get(voidTy, false),
                                         llvm::Function::InternalLinkage,
                                         "scsa_exec_fn_" + std::to_string(i), *m);
        llvm::IRBuilder<> b(llvm::BasicBlock::Create(ctx, "entry", w));
        std::vector<llvm::Value*> args;
        for (unsigned j = 0; j < f->arg_size(); ++j) {
            auto* slot = b.CreateAlloca(i256);
            b.CreateCall(rtArg, {llvm::ConstantInt::get(i32, j), slot});
            llvm::Value* v = b.CreateLoad(i256, slot);
            args.push_back(b.CreateTruncOrBitCast(v, f->getArg(j)->getType()));
        }
        auto* ret = b.CreateCall(f, args);
        if (!f->getReturnType()->isVoidTy()) {
            auto* slot = b.CreateAlloca(i256);
            b.CreateStore(b.CreateZExtOrBitCast(ret, i256), slot);
            b.CreateCall(rtResult, {slot});
        }
        b.CreateRetVoid();
        wrappers.push_back(w);
    }

    // --- 5. диспетчер и таблицы для рантайма ---
    auto* dispatch = llvm::Function::Create(llvm::FunctionType::get(voidTy, {i32}, false),
                                            llvm::Function::ExternalLinkage, "scsa_exec_dispatch", *m);
    {
        auto* entry = llvm::BasicBlock::Create(ctx, "entry", dispatch);
        auto* done  = llvm::BasicBlock::Create(ctx, "done", dispatch);
        llvm::IRBuilder<> b(entry);
        auto* sw = b.CreateSwitch(dispatch->getArg(0), done, wrappers.size());
        for (size_t i = 0; i < wrappers.size(); ++i) {
            auto* bb = llvm::BasicBlock::Create(ctx, "fn", dispatch);
            sw->addCase(llvm::ConstantInt::get(i32, i), bb);
            llvm::IRBuilder<> cb(bb);
            cb.CreateCall(wrappers[i]);
            cb.CreateBr(done);
        }
        llvm::IRBuilder<>(done).CreateRetVoid();
    }

    auto mkConstI32 = [&](const char* name, long v) {
        new llvm::GlobalVariable(*m, i32, true, llvm::GlobalValue::ExternalLinkage,
                                 llvm::ConstantInt::get(i32, v), name);
    };
    mkConstI32("scsa_exec_nslots", nSlots);
    mkConstI32("scsa_exec_nfuncs", static_cast<long>(contractFns.size()));

    std::vector<llvm::Constant*> names, arities, hasRet;
    for (auto* f : contractFns) {
        auto* str = llvm::ConstantDataArray::getString(ctx, f->getName());
        auto* g = new llvm::GlobalVariable(*m, str->getType(), true,
                                           llvm::GlobalValue::PrivateLinkage, str, "scsa_exec_name");
        names.push_back(g);
        arities.push_back(llvm::ConstantInt::get(i32, f->arg_size()));
        hasRet.push_back(llvm::ConstantInt::get(i32, f->getReturnType()->isVoidTy() ? 0 : 1));
    }
    // хотя бы один элемент, чтобы массивы нулевой длины не мешали компоновке
    if (names.empty()) {
        names.push_back(llvm::ConstantPointerNull::get(ptrTy));
        arities.push_back(llvm::ConstantInt::get(i32, 0));
        hasRet.push_back(llvm::ConstantInt::get(i32, 0));
    }
    auto mkTable = [&](const char* name, llvm::Type* elemTy, std::vector<llvm::Constant*>& v) {
        auto* ty = llvm::ArrayType::get(elemTy, v.size());
        new llvm::GlobalVariable(*m, ty, true, llvm::GlobalValue::ExternalLinkage,
                                 llvm::ConstantArray::get(ty, v), name);
    };
    mkTable("scsa_exec_names", ptrTy, names);
    mkTable("scsa_exec_nargs", i32, arities);
    mkTable("scsa_exec_hasret", i32, hasRet);

    std::string err;
    llvm::raw_string_ostream es(err);
    if (llvm::verifyModule(*m, &es)) return {nullptr, "модуль не прошёл проверку: " + es.str()};
    return {std::move(m), ""};
}

}  // namespace solc::exec
