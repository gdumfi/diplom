// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: claim
// truth: vuln
// why: отметка «получено» ставится после выплаты
contract Airdrop {
    uint256 public constant REWARD = 1 ether;
    mapping(address => bool) public claimed;
    receive() external payable {}
    function claim() external {
        require(!claimed[msg.sender]);
        (bool ok,) = msg.sender.call{value: REWARD}("");
        require(ok);
        claimed[msg.sender] = true;
    }
}
