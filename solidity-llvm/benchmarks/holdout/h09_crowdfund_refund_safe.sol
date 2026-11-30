// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: refund
// truth: safe
// why: после перевода взнос уменьшается от текущего значения в хранилище, при повторном входе вычитание откатывает всё
contract Crowdfund {
    address public creator;
    uint256 public goal;
    uint256 public deadline;
    uint256 public raised;
    bool public collected;
    mapping(address => uint256) public pledged;

    constructor(uint256 goal_, uint256 duration) {
        creator = msg.sender;
        goal = goal_;
        deadline = block.timestamp + duration;
    }

    function pledge() external payable {
        require(block.timestamp < deadline, "closed");
        pledged[msg.sender] += msg.value;
        raised += msg.value;
    }

    function collect() external {
        require(msg.sender == creator, "creator only");
        require(block.timestamp >= deadline && raised >= goal, "goal not met");
        require(!collected, "collected");
        collected = true;
        payable(creator).transfer(raised);
    }

    // сбор не удался: взнос можно вернуть целиком или частями
    function refund(uint256 amount) external {
        require(block.timestamp >= deadline && raised < goal, "no refunds");
        uint256 mine = pledged[msg.sender];
        require(amount > 0 && amount <= mine, "bad amount");
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "pay failed");
        pledged[msg.sender] -= amount;
    }
}
