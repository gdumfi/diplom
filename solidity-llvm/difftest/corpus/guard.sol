contract Guard {
    address owner;
    uint256 balance;
    bool locked;

    function deposit(uint256 amount) public returns (uint256) {
        require(!locked);
        balance = balance + amount;
        return balance;
    }

    function withdraw(uint256 amount) public returns (uint256) {
        require(msg.sender == owner);
        require(amount <= balance);
        balance = balance - amount;
        return balance;
    }

    function lock(bool value) public returns (bool) {
        require(msg.sender == owner);
        locked = value;
        return locked;
    }

    function transferOwnership(address next) public returns (address) {
        require(msg.sender == owner && !locked);
        owner = next;
        return owner;
    }

    function share(uint256 parts) public returns (uint256) {
        require(msg.sender == owner);
        return balance / parts;
    }
}
