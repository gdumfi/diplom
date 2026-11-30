// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: makeBid
// truth: safe
// why: новый участник и ставка записаны до возврата прежней ставки
contract Auction {
    address public bidder;
    uint256 public bid = 1e16 - 1;
    function makeBid() external payable {
        require(msg.value > (bid * 5) / 100, "bid is too low");
        address prevBidder = bidder;
        uint256 prevBid = bid;
        bidder = msg.sender;
        bid = msg.value;
        if (prevBidder != address(0)) {
            (bool ok,) = payable(prevBidder).call{value: prevBid}("");
            require(ok);
        }
    }
}
