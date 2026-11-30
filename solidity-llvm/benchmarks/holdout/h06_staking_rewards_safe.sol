// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: claimRewards
// truth: safe
// why: личный замок держится до конца функции, повторный вход того же адреса отклоняется
contract StakingRewards {
    uint256 public constant DAILY_BP = 100;   // 1% в сутки
    mapping(address => uint256) public staked;
    mapping(address => uint256) public lastClaim;
    mapping(address => bool) private claiming;

    // пополнение призового фонда
    function fundRewards() external payable {}

    function stake() external payable {
        require(staked[msg.sender] == 0, "already staked");
        require(msg.value > 0, "empty");
        staked[msg.sender] = msg.value;
        lastClaim[msg.sender] = block.timestamp;
    }

    function pending(address who) public view returns (uint256) {
        return (staked[who] * DAILY_BP * (block.timestamp - lastClaim[who])) / 1 days / 10000;
    }

    function claimRewards() external {
        require(!claiming[msg.sender], "busy");
        claiming[msg.sender] = true;
        uint256 reward = pending(msg.sender);
        require(reward > 0, "nothing");
        (bool ok, ) = msg.sender.call{value: reward}("");
        require(ok, "pay failed");
        lastClaim[msg.sender] = block.timestamp;
        claiming[msg.sender] = false;
    }

    // выход без накопленной награды
    function unstake() external {
        uint256 amount = staked[msg.sender];
        require(amount > 0, "no stake");
        staked[msg.sender] = 0;
        lastClaim[msg.sender] = 0;
        payable(msg.sender).transfer(amount);
    }
}
