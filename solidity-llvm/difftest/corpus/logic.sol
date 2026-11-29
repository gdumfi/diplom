contract Logic {
    function andSafe(bool a, bool b) public returns (bool) {
        return a && b;
    }

    function orSafe(bool a, bool b) public returns (bool) {
        return a || b;
    }

    function not(bool a) public returns (bool) {
        return !a;
    }

    function andGuardsDivision(uint256 a, uint256 b) public returns (bool) {
        return a != 0 && b / a > 1;
    }

    function orGuardsDivision(uint256 a, uint256 b) public returns (bool) {
        return a == 0 || b / a > 1;
    }

    function nested(bool a, bool b, bool c) public returns (bool) {
        return (a && !b) || (c && (a || b));
    }

    function inRange(uint256 x, uint256 lo, uint256 hi) public returns (bool) {
        return lo <= x && x <= hi;
    }
}
