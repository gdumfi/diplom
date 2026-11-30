// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: claimCashback
// truth: vuln
// why: перед выплатой вызывается метод получателя, а кэшбэк обнуляется после; transfer не спасает, вход идёт через уведомление
interface ICashbackHook {
    function onCashback(uint256 amount) external;
}

contract CashbackShop {
    uint256 public constant CASHBACK_BP = 1000;   // 10% от покупки
    address public owner;
    mapping(address => uint256) public cashback;
    uint256 public reserved;

    constructor() {
        owner = msg.sender;
    }

    function buy() external payable {
        uint256 back = (msg.value * CASHBACK_BP) / 10000;
        cashback[msg.sender] += back;
        reserved += back;
    }

    // владелец забирает выручку сверх обещанного кэшбэка
    function takeRevenue() external {
        require(msg.sender == owner, "owner only");
        payable(owner).transfer(address(this).balance - reserved);
    }

    function claimCashback() external {
        uint256 amount = cashback[msg.sender];
        require(amount > 0, "nothing");
        // контракты-покупатели получают уведомление о выплате
        if (msg.sender.code.length > 0) {
            ICashbackHook(msg.sender).onCashback(amount);
        }
        payable(msg.sender).transfer(amount);
        cashback[msg.sender] = 0;
    }
}
