// SPDX-License-Identifier: MIT
pragma solidity =0.6.6;

import "./ERC20.sol";
import "./Ownable.sol";

contract QuickToken is ERC20, Ownable {
    constructor(uint256 initialSupply, address owner) public ERC20("QuickSwap", "QUICK") {
        _mint(owner, initialSupply);
        transferOwnership(owner);
    }

    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }
}
