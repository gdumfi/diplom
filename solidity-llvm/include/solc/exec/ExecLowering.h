#pragma once
#include <memory>
#include <string>

#include <llvm/IR/Module.h>

namespace solc::exec {

// понижение размеченного EVM-IR в модуль, который можно скомпилировать обычным
// clang и исполнить на хосте. нужно для дифференциального тестирования: один и тот
// же контракт исполняется в настоящей EVM и в нашем IR, результаты сравниваются.
//
// что делает понижение:
//   - storage (load/store в addrspace(1)) -> глобальный массив @scsa_exec_storage;
//   - @evm.msg_sender / msg_value / tx_origin / block_* -> чтение глобалей,
//     которые перед вызовом заполняет рантайм (difftest/runtime.c);
//   - @evm.revert -> вызов @scsa_rt_revert (рантайм делает longjmp наружу);
//   - для каждой функции контракта — обёртка без параметров: берёт аргументы у
//     рантайма (@scsa_rt_arg), зовёт функцию, отдаёт результат (@scsa_rt_result);
//   - @scsa_exec_dispatch(i32) — вызов обёртки по номеру, таблицы имён и арности.
//
// чего НЕ умеет (возвращает ошибку, а не молча неверный модуль): mapping
// (@scsa.map_elem), внешние вызовы, selfdestruct, storage с вычисляемым адресом
struct ExecResult {
    std::unique_ptr<llvm::Module> mod;   // nullptr при ошибке
    std::string                   error; // причина, если mod == nullptr
};

ExecResult lowerForExecution(const llvm::Module& src);

}  // namespace solc::exec
