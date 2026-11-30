// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: cashOut
// truth: vuln
// why: списание после перевода обёрнуто в unchecked, повторный вход проходит и баланс уходит в переполнение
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
        unchecked { tips[msg.sender] -= amount; }
    }
}
