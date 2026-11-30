// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: vuln
// why: поле структуры обнуляется после вызова
contract Vault {
    struct Account { uint256 amount; uint256 since; }
    mapping(address => Account) public accounts;
    function deposit() external payable {
        accounts[msg.sender].amount += msg.value;
        accounts[msg.sender].since = block.timestamp;
    }
    function withdraw() external {
        uint256 a = accounts[msg.sender].amount;
        require(a > 0);
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        accounts[msg.sender].amount = 0;
    }
}
