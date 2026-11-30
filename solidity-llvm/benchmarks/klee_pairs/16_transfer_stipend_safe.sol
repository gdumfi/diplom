// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdraw
// truth: safe
// trap: модель не различает transfer и call
// why: transfer передаёт получателю 2300 единиц газа — на повторный вызов с записью
//      в хранилище этого не хватает
contract Vault {
    mapping(address => uint256) public bal;
    function deposit() external payable { bal[msg.sender] += msg.value; }
    function withdraw() external {
        uint256 a = bal[msg.sender];
        payable(msg.sender).transfer(a);
        bal[msg.sender] = 0;
    }
}
