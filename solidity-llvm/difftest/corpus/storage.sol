contract Storage {
    uint256 total;
    address owner;
    bool paused;
    uint256 limit;
    bool flagA;
    bool flagB;

    function setTotal(uint256 v) public returns (uint256) {
        total = v;
        return total;
    }

    function setOwner(address a) public returns (address) {
        owner = a;
        return owner;
    }

    function setPaused(bool p) public returns (bool) {
        paused = p;
        return paused;
    }

    function setFlags(bool a, bool b) public returns (bool) {
        flagA = a;
        flagB = b;
        return flagA != flagB;
    }

    function swapLimit(uint256 v) public returns (uint256) {
        uint256 old = limit;
        limit = total;
        total = v;
        return old;
    }

    function readAll(address who) public returns (bool) {
        return who == owner && !paused && total <= limit;
    }
}
