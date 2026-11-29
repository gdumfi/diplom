contract Arith {
    uint256 acc;

    function add(uint256 a, uint256 b) public returns (uint256) {
        return a + b;
    }

    function sub(uint256 a, uint256 b) public returns (uint256) {
        return a - b;
    }

    function mul(uint256 a, uint256 b) public returns (uint256) {
        return a * b;
    }

    function div(uint256 a, uint256 b) public returns (uint256) {
        return a / b;
    }

    function mixed(uint256 a, uint256 b, uint256 c) public returns (uint256) {
        return a + b * c - a / (c + 1);
    }

    function accumulate(uint256 a) public returns (uint256) {
        acc = acc + a;
        return acc;
    }
}
