// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: payout
// truth: safe
// trap: в модели получателем любого перевода считается атакующий
// why: деньги уходят на адрес казны, заданный при развёртывании; вызвавший
//      функцию управление не получает
contract Fees {
    address public immutable treasury;
    uint256 public accrued;
    constructor(address t) { treasury = t; }
    receive() external payable { accrued += msg.value; }
    function payout() external {
        (bool ok,) = treasury.call{value: accrued}("");
        require(ok);
        accrued = 0;
    }
}
