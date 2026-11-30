// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: claim
// truth: vuln
// why: унаследованный замок стоит на покупке паёв, но не на выплате, а учёт выплаченного идёт после перевода
abstract contract Guarded {
    uint256 private _status = 1;

    modifier nonReentrant() {
        require(_status == 1, "reentrant");
        _status = 2;
        _;
        _status = 1;
    }
}

contract DividendClub is Guarded {
    uint256 public constant SHARE_PRICE = 1 ether;
    mapping(address => uint256) public shares;
    mapping(address => uint256) public claimed;
    uint256 public totalShares;
    uint256 public totalRevenue;

    // паи продаются до первой выручки, взнос остаётся капиталом клуба
    function buyShares() external payable nonReentrant {
        require(totalRevenue == 0, "closed");
        require(msg.value > 0 && msg.value % SHARE_PRICE == 0, "whole shares");
        uint256 n = msg.value / SHARE_PRICE;
        shares[msg.sender] += n;
        totalShares += n;
    }

    // выручка клуба
    receive() external payable {
        totalRevenue += msg.value;
    }

    function claim() external {
        uint256 owed = (totalRevenue * shares[msg.sender]) / totalShares - claimed[msg.sender];
        require(owed > 0, "nothing");
        (bool ok, ) = msg.sender.call{value: owed}("");
        require(ok, "pay failed");
        claimed[msg.sender] += owed;
    }
}
