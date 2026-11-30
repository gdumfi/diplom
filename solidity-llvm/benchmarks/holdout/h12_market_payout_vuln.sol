// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: withdrawProceeds
// truth: vuln
// why: замок привязан к адресу получателя, повторный вход с другим получателем проходит до обнуления выручки
contract Marketplace {
    struct Listing {
        address seller;
        uint256 price;
        bool sold;
    }

    Listing[] public listings;
    mapping(address => uint256) public proceeds;
    mapping(address => bool) private payingOut;   // замок по адресу получателя

    function list(uint256 price) external returns (uint256 id) {
        require(price > 0, "free");
        listings.push(Listing(msg.sender, price, false));
        id = listings.length - 1;
    }

    function buy(uint256 id) external payable {
        Listing storage l = listings[id];
        require(!l.sold, "sold");
        require(msg.value == l.price, "price");
        l.sold = true;
        proceeds[l.seller] += msg.value;
    }

    // продавец выводит выручку на любой свой адрес
    function withdrawProceeds(address payable to) external {
        require(!payingOut[to], "busy");
        payingOut[to] = true;
        uint256 amount = proceeds[msg.sender];
        require(amount > 0, "nothing");
        (bool ok, ) = to.call{value: amount}("");
        require(ok, "pay failed");
        proceeds[msg.sender] = 0;
        payingOut[to] = false;
    }
}
