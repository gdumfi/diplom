// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: buy
// truth: safe
// why: счётчик пишется после вызова, но наружу уходит только переплата самого
//      покупателя; повторный вход оплачивает каждую покупку заново
contract Shop {
    uint256 public constant PRICE = 1 ether;
    uint256 public sold;
    function buy() external payable {
        require(msg.value >= PRICE);
        (bool ok,) = msg.sender.call{value: msg.value - PRICE}("");
        require(ok);
        sold += 1;
    }
}
