// SPDX-License-Identifier: MIT
pragma solidity ^0.8.19;
// expect: reentrancy
// то же, что r3, но списание в unchecked: при повторном входе баланс переполняется
// вместо отката, и атакующий выводит больше своего (klee_pairs/03_partial_unchecked_vuln)
contract R3u {
    mapping(address => uint256) public bal;
    function withdraw(uint256 amt) external {
        require(bal[msg.sender] >= amt);
        (bool ok,) = msg.sender.call{value: amt}("");
        require(ok);
        unchecked { bal[msg.sender] -= amt; }   // эффект после вызова, без проверки
    }
}
