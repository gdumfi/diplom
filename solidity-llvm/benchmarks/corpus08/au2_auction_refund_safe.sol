// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// expect: none
// исправленный аукцион (пара к au1): состояние обновляется ДО возврата прежней ставки
// (checks-effects-interactions). повторный вход видит уже новые bidder/bid и получает
// обратно только собственный взнос
contract Auction {
    uint256 public constant STEP_SHARE = 5;
    uint256 public constant STEP_PRECISION = 100;
    address public bidder;
    uint256 public bid = 1e16 - 1;

    function minBid() public view returns (uint256) {
        return (bid * STEP_SHARE) / STEP_PRECISION;
    }

    function sendEther(address to, uint256 amount) internal {
        (bool ok,) = payable(to).call{value: amount}("");
        require(ok, "send failed");
    }

    function makeBid() external payable {
        require(msg.value > minBid(), "bid is too low");
        address prevBidder = bidder;
        uint256 prevBid = bid;
        bidder = msg.sender;          // эффекты ДО вызова
        bid = msg.value;
        if (prevBidder != address(0)) {
            sendEther(prevBidder, prevBid);
        }
    }
}
