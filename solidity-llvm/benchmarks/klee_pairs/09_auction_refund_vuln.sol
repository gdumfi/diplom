// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: makeBid
// truth: vuln
// why: возврат прежней ставки до записи нового участника (инцидент Game)
contract Auction {
    address public bidder;
    uint256 public bid = 1e16 - 1;
    function makeBid() external payable {
        require(msg.value > (bid * 5) / 100, "bid is too low");
        if (bidder != address(0)) {
            (bool ok,) = payable(bidder).call{value: bid}("");
            require(ok);
        }
        bidder = msg.sender;
        bid = msg.value;
    }
}
