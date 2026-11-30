// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// why: замок унаследован от базового контракта
abstract contract Guarded {
    uint256 private status = 1;
    modifier nonReentrant() { require(status == 1); status = 2; _; status = 1; }
}
contract Vault is Guarded {
    mapping(address => uint256) public bal;
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw() external nonReentrant {
        uint256 a = bal[msg.sender];
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        bal[msg.sender] = 0;
    }
}
