// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: collect
// truth: safe
// why: долг перед работником обнулён до перевода, после перевода пишется только статистика, не влияющая на суммы
contract Payroll {
    address public employer;
    mapping(address => uint256) public owed;
    mapping(address => uint256) public lastPaidAt;
    uint256 public totalPaid;
    uint256 public payouts;

    constructor() {
        employer = msg.sender;
    }

    function accrue(address worker) external payable {
        require(msg.sender == employer, "employer only");
        owed[worker] += msg.value;
    }

    function collect() external {
        uint256 amount = owed[msg.sender];
        require(amount > 0, "nothing");
        owed[msg.sender] = 0;
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "pay failed");
        // статистика выплат
        lastPaidAt[msg.sender] = block.timestamp;
        totalPaid += amount;
        payouts += 1;
    }
}
