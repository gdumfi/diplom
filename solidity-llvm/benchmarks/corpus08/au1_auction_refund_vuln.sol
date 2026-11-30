// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// expect: reentrancy
// аукцион: прежнему участнику возвращают ставку ДО обновления bidder/bid. в callback
// он делает новую ставку — функция видит старое значение bid и возвращает его ещё раз.
// по мотивам инцидента Game (Ethereum, 11.02.2024). минимальная ставка считается через
// константы контракта: они не лежат в storage и должны понижаться в свои значения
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
        if (bidder != address(0)) {
            sendEther(bidder, bid);   // возврат прежней ставки — внешний вызов
        }
        bidder = msg.sender;          // эффекты ПОСЛЕ вызова
        bid = msg.value;
    }
}
