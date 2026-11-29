contract Branch {
    uint256 last;

    function max(uint256 a, uint256 b) public returns (uint256) {
        if (a > b) {
            return a;
        } else {
            return b;
        }
    }

    function clamp(uint256 x, uint256 lo, uint256 hi) public returns (uint256) {
        uint256 r = x;
        if (x < lo) {
            r = lo;
        }
        if (x > hi) {
            r = hi;
        }
        return r;
    }

    function sign(uint256 a, uint256 b) public returns (uint256) {
        if (a == b) {
            return 0;
        } else {
            if (a > b) {
                return 1;
            } else {
                return 2;
            }
        }
    }

    function remember(uint256 a, bool keep) public returns (uint256) {
        uint256 old = last;
        if (keep) {
            last = a;
        }
        return old;
    }

    function absDiff(uint256 a, uint256 b) public returns (uint256) {
        uint256 d = 0;
        if (a > b) {
            d = a - b;
        } else {
            d = b - a;
        }
        return d;
    }
}
