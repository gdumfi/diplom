// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// why: замок на счётчике в стиле OpenZeppelin (1 — свободно, 2 — занято)
contract Vault {
    mapping(address => uint256) public bal;
    uint256 private status = 1;
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw() external {
        require(status != 2);
        status = 2;
        uint256 a = bal[msg.sender];
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        bal[msg.sender] = 0;
        status = 1;
    }
}
