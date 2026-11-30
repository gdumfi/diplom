// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: cancel
// truth: safe
// why: после перевода проверяется, что баланс контракта упал не больше чем на сумму возврата, лишняя выплата откатывает вызов
contract Subscriptions {
    uint256 public constant PERIOD = 30 days;
    uint256 public constant PRICE = 0.1 ether;
    mapping(address => uint256) public paidUntil;

    function subscribe(uint256 periods) external payable {
        require(periods > 0 && msg.value == periods * PRICE, "bad payment");
        uint256 from = paidUntil[msg.sender] > block.timestamp ? paidUntil[msg.sender] : block.timestamp;
        paidUntil[msg.sender] = from + periods * PERIOD;
    }

    function active(address who) external view returns (bool) {
        return paidUntil[who] > block.timestamp;
    }

    // отмена: возвращаются деньги за целые неиспользованные периоды
    function cancel() external {
        require(paidUntil[msg.sender] > block.timestamp, "not active");
        uint256 refund = ((paidUntil[msg.sender] - block.timestamp) / PERIOD) * PRICE;
        require(refund > 0, "nothing to refund");
        uint256 floor = address(this).balance - refund;
        (bool ok, ) = msg.sender.call{value: refund}("");
        require(ok, "pay failed");
        require(address(this).balance >= floor, "overpaid");
        paidUntil[msg.sender] = block.timestamp;
    }
}
