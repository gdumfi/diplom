// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: refundTickets
// truth: vuln
// why: билеты возвращаются в цикле, а список билетов очищается только после цикла
contract TicketOffice {
    address public organizer;
    uint256 public price;
    bool public cancelled;
    mapping(address => uint256[]) private paidFor;   // цена каждого купленного билета

    constructor(uint256 price_) {
        organizer = msg.sender;
        price = price_;
    }

    function setPrice(uint256 price_) external {
        require(msg.sender == organizer, "organizer only");
        price = price_;
    }

    function buy() external payable {
        require(!cancelled, "cancelled");
        require(msg.value == price, "ticket price");
        paidFor[msg.sender].push(msg.value);
    }

    function ticketsOf(address who) external view returns (uint256) {
        return paidFor[who].length;
    }

    function cancelEvent() external {
        require(msg.sender == organizer, "organizer only");
        cancelled = true;
    }

    // событие отменено: вернуть деньги за все свои билеты
    function refundTickets() external {
        require(cancelled, "not cancelled");
        uint256[] storage mine = paidFor[msg.sender];
        require(mine.length > 0, "no tickets");
        for (uint256 i = 0; i < mine.length; i++) {
            (bool ok, ) = msg.sender.call{value: mine[i]}("");
            require(ok, "pay failed");
        }
        delete paidFor[msg.sender];
    }
}
