// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// why: баланс обнуляется до внешнего вызова; повторный вход видит ноль
contract Vault {
    uint256 public balance;
    function deposit() external payable { balance += msg.value; }
    function withdraw() external {
        uint256 a = balance;
        require(a > 0);
        balance = 0;
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
    }
}
