// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// why: общий замок закрывает и withdraw, и move — войти в соседнюю функцию нельзя
contract Vault {
    mapping(address => uint256) public bal;
    bool private locked;
    modifier nonReentrant() { require(!locked); locked = true; _; locked = false; }
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function move(address to, uint256 amt) external nonReentrant {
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
