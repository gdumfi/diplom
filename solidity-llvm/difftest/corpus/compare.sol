contract Compare {
    function lt(uint256 a, uint256 b) public returns (bool) {
        return a < b;
    }

    function le(uint256 a, uint256 b) public returns (bool) {
        return a <= b;
    }

    function gt(uint256 a, uint256 b) public returns (bool) {
        return a > b;
    }

    function ge(uint256 a, uint256 b) public returns (bool) {
        return a >= b;
    }

    function eqUint(uint256 a, uint256 b) public returns (bool) {
        return a == b;
    }

    function neUint(uint256 a, uint256 b) public returns (bool) {
        return a != b;
    }

    function eqAddr(address a, address b) public returns (bool) {
        return a == b;
    }

    function neBool(bool a, bool b) public returns (bool) {
        return a != b;
    }
}
