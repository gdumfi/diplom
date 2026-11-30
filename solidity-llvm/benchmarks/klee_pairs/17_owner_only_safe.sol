// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: sweep
// truth: safe
// trap: в модели отправитель произвольный, в том числе равный владельцу
// why: функция доступна только владельцу; повторный вход владельца не даёт ему
//      ничего сверх того, что он и так вправе забрать
contract Treasury {
    address public owner = msg.sender;
    uint256 public reserved;
    receive() external payable { reserved += msg.value; }
    function sweep() external {
        require(msg.sender == owner);
        (bool ok,) = owner.call{value: reserved}("");
        require(ok);
        reserved = 0;
    }
}
