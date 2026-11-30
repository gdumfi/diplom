// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: vuln
// why: баланс обнуляется после внешнего вызова
contract Vault {
    uint256 public balance;
    function deposit() external payable { balance += msg.value; }
    function withdraw() external {
        uint256 a = balance;
        require(a > 0);
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        balance = 0;
    }
}
