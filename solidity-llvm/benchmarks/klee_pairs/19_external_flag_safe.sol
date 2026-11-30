// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: release
// truth: safe
// trap: состояние внешнего контракта в модели не хранится
// why: повторный вход закрыт флагом во внешнем контракте: первый вызов mark()
//      выставляет его, второй вход останавливается на require(!registry.done())
interface IRegistry { function done() external view returns (bool); function mark() external; }
contract Escrow {
    IRegistry public registry;
    uint256 public amount;
    constructor(IRegistry r) payable { registry = r; amount = msg.value; }
    function release() external {
        require(!registry.done());
        registry.mark();
        (bool ok,) = msg.sender.call{value: amount}("");
        require(ok);
        amount = 0;
    }
}
