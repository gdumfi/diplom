// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: refund
// truth: vuln
// why: возврат идёт через call со всем газом, а состояние сделки меняется после него
contract Escrow {
    enum State { None, Funded, Released, Refunded }

    struct Deal {
        address buyer;
        address seller;
        uint256 amount;
        uint256 deadline;
        State state;
    }

    mapping(uint256 => Deal) public deals;
    uint256 public nextId;

    function open(address seller, uint256 ttl) external payable returns (uint256 id) {
        require(msg.value > 0, "empty");
        id = nextId++;
        deals[id] = Deal(msg.sender, seller, msg.value, block.timestamp + ttl, State.Funded);
    }

    // покупатель подтверждает получение товара
    function release(uint256 id) external {
        Deal storage d = deals[id];
        require(msg.sender == d.buyer, "buyer only");
        require(d.state == State.Funded, "not funded");
        d.state = State.Released;
        (bool ok, ) = d.seller.call{value: d.amount}("");
        require(ok, "pay failed");
    }

    // срок вышел, покупатель забирает деньги назад
    function refund(uint256 id) external {
        Deal storage d = deals[id];
        require(msg.sender == d.buyer, "buyer only");
        require(d.state == State.Funded, "not funded");
        require(block.timestamp >= d.deadline, "too early");
        (bool ok, ) = d.buyer.call{value: d.amount}("");
        require(ok, "pay failed");
        d.state = State.Refunded;
    }
}
