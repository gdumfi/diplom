// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// why: тот же замок, но вынесен в модификатор
contract Vault {
    mapping(address => uint256) public bal;
    bool private locked;
    modifier nonReentrant() { require(!locked); locked = true; _; locked = false; }
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw() external nonReentrant {
        uint256 a = bal[msg.sender];
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        bal[msg.sender] = 0;
    }
}
