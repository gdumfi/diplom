// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: reclaim
// truth: safe
// why: замок взводится до тела функции, повторный вход отклоняется, хотя долг обнуляется после перевода
contract EnglishAuction {
    address public seller;
    uint256 public endsAt;
    address public leader;
    uint256 public leadingBid;
    bool public settled;
    mapping(address => uint256) public outbid;   // перебитые ставки к возврату
    bool private entered;

    modifier guarded() {
        require(!entered, "busy");
        entered = true;
        _;
        entered = false;
    }

    constructor(uint256 duration) {
        seller = msg.sender;
        endsAt = block.timestamp + duration;
    }

    function bid() external payable {
        require(block.timestamp < endsAt, "ended");
        require(msg.value > leadingBid, "low bid");
        if (leader != address(0)) {
            outbid[leader] += leadingBid;
        }
        leader = msg.sender;
        leadingBid = msg.value;
    }

    // забрать свои перебитые ставки
    function reclaim() external guarded {
        uint256 amount = outbid[msg.sender];
        require(amount > 0, "nothing");
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "pay failed");
        outbid[msg.sender] = 0;
    }

    function settle() external {
        require(block.timestamp >= endsAt, "running");
        require(!settled, "settled");
        settled = true;
        payable(seller).transfer(leadingBid);
    }
}
