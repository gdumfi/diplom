// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: vuln
// why: модификатор объявлен, но на withdraw не повешен
contract Vault {
    mapping(address => uint256) public bal;
    bool private locked;
    modifier nonReentrant() { require(!locked); locked = true; _; locked = false; }
    function deposit() external payable nonReentrant { bal[msg.sender] += msg.value; }
    function withdraw() external {
        uint256 a = bal[msg.sender];
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        bal[msg.sender] = 0;
    }
}
