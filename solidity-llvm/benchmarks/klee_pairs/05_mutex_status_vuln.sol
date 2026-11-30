// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: vuln
// why: замок снимается до внешнего вызова
contract Vault {
    mapping(address => uint256) public bal;
    uint256 private status = 1;
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw() external {
        require(status != 2);
        status = 2;
        uint256 a = bal[msg.sender];
        status = 1;
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        bal[msg.sender] = 0;
    }
}
