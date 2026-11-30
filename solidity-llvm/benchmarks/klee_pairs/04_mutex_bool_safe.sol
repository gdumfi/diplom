// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// why: логический замок: повторный вход останавливается на require(!locked)
contract Vault {
    mapping(address => uint256) public bal;
    bool private locked;
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw() external {
        require(!locked);
        locked = true;
        uint256 a = bal[msg.sender];
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        bal[msg.sender] = 0;
        locked = false;
    }
}
