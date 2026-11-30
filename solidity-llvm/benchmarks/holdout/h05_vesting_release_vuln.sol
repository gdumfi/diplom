// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: release
// truth: vuln
// why: счётчик выданного растёт после перевода, одна и та же созревшая доля выдаётся повторно
contract VestingVault {
    struct Grant {
        uint256 total;
        uint256 released;
        uint64 start;
        uint64 duration;
    }

    mapping(address => Grant) public grants;

    function fund(address beneficiary, uint64 duration) external payable {
        require(grants[beneficiary].total == 0, "grant exists");
        require(msg.value > 0 && duration > 0, "bad grant");
        grants[beneficiary] = Grant(msg.value, 0, uint64(block.timestamp), duration);
    }

    // линейное созревание
    function vested(address who) public view returns (uint256) {
        Grant storage g = grants[who];
        uint256 elapsed = block.timestamp - g.start;
        if (elapsed >= g.duration) return g.total;
        return (g.total * elapsed) / g.duration;
    }

    function release() external {
        Grant storage g = grants[msg.sender];
        uint256 due = vested(msg.sender) - g.released;
        require(due > 0, "nothing due");
        (bool ok, ) = msg.sender.call{value: due}("");
        require(ok, "pay failed");
        g.released += due;
    }
}
