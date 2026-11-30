// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: ping
// truth: safe
// why: внешний вызов без ETH (уведомление), запись после него денег не касается
interface IHook { function onPing(address who) external; }
contract Pinger {
    IHook public hook;
    uint256 public pings;
    constructor(IHook h) { hook = h; }
    function ping() external {
        hook.onPing(msg.sender);
        pings += 1;
    }
}
