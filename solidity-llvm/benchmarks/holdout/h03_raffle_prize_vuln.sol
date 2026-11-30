// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: claimPrize
// truth: vuln
// why: отметка о выплате приза ставится после перевода, приз забирается несколько раз
contract Raffle {
    uint256 public constant TICKET = 1 ether;
    address public host;
    uint256 public round;
    address[] private players;
    mapping(uint256 => address) public winnerOf;
    mapping(uint256 => uint256) public prizeOf;
    mapping(uint256 => bool) public paid;

    constructor() {
        host = msg.sender;
    }

    function buyTicket() external payable {
        require(msg.value == TICKET, "ticket price");
        players.push(msg.sender);
    }

    // розыгрыш текущего круга, следующий круг открывается сразу
    function draw(uint256 seed) external {
        require(msg.sender == host, "host only");
        require(players.length > 0, "no players");
        winnerOf[round] = players[seed % players.length];
        prizeOf[round] = TICKET * players.length;
        delete players;
        round += 1;
    }

    function claimPrize(uint256 r) external {
        require(winnerOf[r] == msg.sender, "not winner");
        require(!paid[r], "already paid");
        (bool ok, ) = msg.sender.call{value: prizeOf[r]}("");
        require(ok, "pay failed");
        paid[r] = true;
    }
}
