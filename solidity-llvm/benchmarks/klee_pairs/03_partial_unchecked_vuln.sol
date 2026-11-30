// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: vuln
// why: то же, что 03_partial_checked_safe, но вычитание в блоке unchecked:
//      при повторном входе баланс уходит в переполнение вместо отката
contract Vault {
    mapping(address => uint256) public bal;
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw(uint256 amt) external {
        require(bal[msg.sender] >= amt);
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok);
        unchecked { bal[msg.sender] -= amt; }
    }
}
