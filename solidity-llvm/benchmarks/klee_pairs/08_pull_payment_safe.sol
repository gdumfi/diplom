// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: claim
// truth: safe
// why: выплаты начисляются в учёт, получатель забирает сам; обнуление до вызова
contract Payroll {
    address public owner = msg.sender;
    mapping(address => uint256) public owed;
    function fund(address to) external payable { require(msg.sender == owner); owed[to] += msg.value; }
    function claim() external {
        uint256 a = owed[msg.sender];
        owed[msg.sender] = 0;
        if (a > 0) {
            (bool ok,) = msg.sender.call{value: a}("");
            require(ok);
        }
    }
}
