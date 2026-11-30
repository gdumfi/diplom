// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: claim
// truth: safe
// why: отметка «получено» ставится до выплаты
contract Airdrop {
    uint256 public constant REWARD = 1 ether;
    mapping(address => bool) public claimed;
    receive() external payable {}
    function claim() external {
        require(!claimed[msg.sender]);
        claimed[msg.sender] = true;
        (bool ok,) = msg.sender.call{value: REWARD}("");
        require(ok);
    }
}
