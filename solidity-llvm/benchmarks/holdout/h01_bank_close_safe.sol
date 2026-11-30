// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// entry: closeAccount
// truth: safe
// why: счёт удалён до перевода, повторный вход упирается в проверку существования счёта
contract SavingsBank {
    struct Account {
        uint256 amount;
        uint64 openedAt;
        bool exists;
    }

    mapping(address => Account) public accounts;

    function open() external payable {
        require(!accounts[msg.sender].exists, "already open");
        require(msg.value > 0, "empty");
        accounts[msg.sender] = Account(msg.value, uint64(block.timestamp), true);
    }

    function topUp() external payable {
        require(accounts[msg.sender].exists, "no account");
        accounts[msg.sender].amount += msg.value;
    }

    // закрыть счёт и забрать весь остаток
    function closeAccount() external {
        Account storage acc = accounts[msg.sender];
        require(acc.exists, "no account");
        uint256 amount = acc.amount;
        delete accounts[msg.sender];
        (bool ok, ) = msg.sender.call{value: amount}("");
        require(ok, "pay failed");
    }
}
