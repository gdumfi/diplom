// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// why: порядок нарушен (списание после вызова), но в Solidity 0.8 вычитание проверяемое:
//      при повторном входе суммарное списание превышает баланс, внешнее вычитание
//      откатывает всю транзакцию. вывести больше своего баланса нельзя
contract Vault {
    mapping(address => uint256) public bal;
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw(uint256 amt) external {
        require(bal[msg.sender] >= amt);
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok);
        bal[msg.sender] -= amt;
    }
}
