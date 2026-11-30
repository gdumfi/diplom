#include "solc/analyzer/TrustModel.h"

#include <map>
#include <unordered_set>
#include <vector>

#include "solc/analyzer/IRTrace.h"

#include <llvm/IR/Instructions.h>

namespace solc::analyzer {
namespace {

using FnSet = std::unordered_set<const llvm::Function*>;

// скалярная (не элемент mapping) ячейка, к которой обращается load/store; иначе -1
int scalarSlot(const llvm::Instruction& inst, const llvm::Value* ptr) {
    if (ptr->getType()->getPointerAddressSpace() != 1) return -1;
    if (auto* c = llvm::dyn_cast<llvm::CallInst>(ptr))
        if (c->getCalledFunction() && c->getCalledFunction()->getName() == "scsa.map_elem")
            return -1;
    return trace::storageSlotOf(&inst);
}

// ячейки, с которыми функция сравнивает msg.sender в проверке, ведущей к откату
std::set<int> ownGates(const llvm::Function& fn, const FnSet& senderFns) {
    std::set<int> gates;
    for (const auto& bb : fn)
        for (const auto& inst : bb) {
            const auto* ic = llvm::dyn_cast<llvm::ICmpInst>(&inst);
            if (!ic || !ic->isEquality() || !trace::gatesRevert(ic)) continue;
            for (int side = 0; side < 2; ++side) {
                int slot = -1;
                if (trace::reachesMsgSenderX(ic->getOperand(side), senderFns) &&
                    trace::reachesStorageLoad(ic->getOperand(1 - side), slot) && slot >= 0)
                    gates.insert(slot);
            }
        }
    return gates;
}

struct Gates {
    const llvm::Module& m;
    FnSet senderFns;
    std::map<const llvm::Function*, std::set<int>> memo;

    // проверки, под которыми исполняется тело функции: свои, проверки вызываемых
    // функций-стражей (_checkOwner), а для внутренней функции — ещё и общие для всех
    // мест вызова
    std::set<int> of(const llvm::Function& fn, int depth = 0) {
        if (auto it = memo.find(&fn); it != memo.end()) return it->second;
        std::set<int> g = ownGates(fn, senderFns);
        memo[&fn] = g;                       // защита от рекурсии
        if (depth > 8) return g;
        for (const auto& bb : fn)
            for (const auto& inst : bb)
                if (auto* c = llvm::dyn_cast<llvm::CallInst>(&inst))
                    if (auto* callee = c->getCalledFunction())
                        if (!callee->isDeclaration() && trace::isAuthGuardFn(*callee, senderFns))
                            for (int s : ownGates(*callee, senderFns)) g.insert(s);
        if (fn.getMetadata("scsa.internal")) {
            bool first = true;
            std::set<int> common;
            for (const llvm::Function& caller : m)
                for (const auto& bb : caller)
                    for (const auto& inst : bb) {
                        auto* c = llvm::dyn_cast<llvm::CallInst>(&inst);
                        if (!c || c->getCalledFunction() != &fn || &caller == &fn) continue;
                        std::set<int> cg = of(caller, depth + 1);
                        if (first) { common = cg; first = false; continue; }
                        std::set<int> both;
                        for (int s : common) if (cg.count(s)) both.insert(s);
                        common = both;
                    }
            for (int s : common) g.insert(s);
        }
        memo[&fn] = g;
        return g;
    }
};

}  // namespace

std::set<int> trustedAddressSlots(const llvm::Module& m) {
    // 1. адресные ячейки и все записи в скалярные ячейки
    std::set<int> trusted;
    std::vector<std::pair<int, const llvm::Function*>> writes;
    for (const llvm::Function& fn : m)
        for (const auto& bb : fn)
            for (const auto& inst : bb) {
                if (auto* ld = llvm::dyn_cast<llvm::LoadInst>(&inst)) {
                    int s = scalarSlot(inst, ld->getPointerOperand());
                    if (s < 0) continue;
                    for (const auto* u : ld->users())
                        if (auto* tr = llvm::dyn_cast<llvm::TruncInst>(u))
                            if (tr->getType()->isIntegerTy(160)) trusted.insert(s);
                } else if (auto* st = llvm::dyn_cast<llvm::StoreInst>(&inst)) {
                    int s = scalarSlot(inst, st->getPointerOperand());
                    if (s >= 0) writes.emplace_back(s, &fn);
                }
            }

    // 2. убираем ячейки, в которые можно записать без проверки против доверенной
    Gates gates{m, trace::collectMsgSenderFns(m), {}};
    for (bool changed = true; changed;) {
        changed = false;
        for (const auto& [slot, fn] : writes) {
            if (!trusted.count(slot)) continue;
            bool guarded = false;
            for (int g : gates.of(*fn))
                if (trusted.count(g)) { guarded = true; break; }
            if (!guarded) { trusted.erase(slot); changed = true; }
        }
    }
    return trusted;
}

}  // namespace solc::analyzer
