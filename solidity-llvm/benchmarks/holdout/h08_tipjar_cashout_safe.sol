// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: cashOut
// truth: safe
// why: списание после перевода идёт с проверкой переполнения, повторный вход откатывает всю транзакцию
contract TipJar {
    mapping(address => uint256) public tips;

    function tip(address creator) external payable {
        require(msg.value > 0, "empty");
        tips[creator] += msg.value;
    }

    // автор забирает часть накопленных чаевых
    function cashOut(uint256 amount) external {
        require(tips[msg.sender] >= amount, "not enough");
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "pay failed");
        tips[msg.sender] -= amount;
    }
}
