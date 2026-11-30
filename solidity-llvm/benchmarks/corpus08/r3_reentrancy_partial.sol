// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// expect: none
// порядок нарушен (списание после вызова), но вычитание в 0.8 проверяемое: при повторном
// входе второе списание превышает баланс и откатывает всю транзакцию. вывести больше
// своего нельзя — проверено исполнением (klee_pairs/03_partial_checked_safe). анализатор
// по шаблону даёт здесь HIGH: это его ложное срабатывание, которое снимает KLEE
contract R3 {
    mapping(address => uint256) public bal;
    function withdraw(uint256 amt) external {
        require(bal[msg.sender] >= amt);
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok);
        bal[msg.sender] -= amt;           // эффект после вызова
    }
}
