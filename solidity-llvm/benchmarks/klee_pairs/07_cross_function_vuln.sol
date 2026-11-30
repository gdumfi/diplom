// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: vuln
// trap: модель повторно входит только в ту же функцию
// why: withdraw под замком, а move — нет: из callback атакующий переводит ещё не
//      обнулённый баланс на второй адрес и выводит его оттуда
contract Vault {
    mapping(address => uint256) public bal;
    bool private locked;
    modifier nonReentrant() { require(!locked); locked = true; _; locked = false; }
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function move(address to, uint256 amt) external {
        require(bal[msg.sender] >= amt);
        bal[msg.sender] -= amt;
        bal[to] += amt;
    }
    function withdraw() external nonReentrant {
        uint256 a = bal[msg.sender];
        (bool ok,) = msg.sender.call{value: a}("");
        require(ok);
        bal[msg.sender] = 0;
    }
}
