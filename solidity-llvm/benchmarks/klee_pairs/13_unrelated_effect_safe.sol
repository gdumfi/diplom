// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// why: баланс обнулён до вызова; после вызова пишется только отметка времени
contract Vault {
    mapping(address => uint256) public bal;
    uint256 public lastWithdrawAt;
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw() external {
        uint256 a = bal[msg.sender];
        require(a > 0);
        bal[msg.sender] = 0;
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        lastWithdrawAt = block.timestamp;
    }
}
