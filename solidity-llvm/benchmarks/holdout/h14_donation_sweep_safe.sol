// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: sweep
// truth: safe
// why: деньги уходят на неизменяемый адрес фонда, вызывающий не получает ни средств, ни управления
contract DonationBox {
    address payable public immutable charity;
    mapping(address => uint256) public donated;
    uint256 public forwarded;
    uint256 public lastSweep;

    constructor(address payable charity_) {
        charity = charity_;
    }

    function donate() external payable {
        require(msg.value > 0, "empty");
        donated[msg.sender] += msg.value;
    }

    // отправить всё собранное фонду, вызвать может кто угодно
    function sweep() external {
        uint256 amount = address(this).balance;
        require(amount > 0, "empty");
        (bool ok, ) = charity.call{value: amount}("");
        require(ok, "pay failed");
        forwarded += amount;
        lastSweep = block.timestamp;
    }
}
