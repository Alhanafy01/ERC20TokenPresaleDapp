// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

// REFERENCE IMPLEMENTATION, NOT THE DEPLOYED SOURCE.
// Written to match the published ABI in src/abis/PlaceholderToken.json.
// It is not the source of the token deployed on Sepolia at
// 0x54dB210F56Afa0dB6c249115d28A7Dfa133f7351, it has not been compared with
// that contract's bytecode beyond function selectors, and it is unaudited.
// See the "Reference contracts" section of the repository README.

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/// @title PlaceholderToken
/// @notice Capped ERC-20 token. The owner can mint up to the cap and pause
/// all balance changes. Any holder can burn their own tokens.
contract PlaceholderToken is ERC20Capped, Ownable {
    // The ABI has pause() and unpause() but no paused() getter and no
    // Paused/Unpaused events, so the flag is private and nothing is emitted.
    bool private _paused;

    /// @param name Token name.
    /// @param symbol Token symbol.
    /// @param cap Maximum total supply, in base units (18 decimals).
    /// @param initialSupply Amount minted to `initialOwner`, in base units.
    /// @param initialOwner Owner of the token and receiver of the initial supply.
    constructor(string memory name, string memory symbol, uint256 cap, uint256 initialSupply, address initialOwner)
        ERC20(name, symbol)
        ERC20Capped(cap)
        Ownable(initialOwner)
    {
        if (initialSupply > 0) {
            _mint(initialOwner, initialSupply);
        }
    }

    /// @notice Mints `amount` tokens to `to`. Reverts above the cap.
    function mint(address to, uint256 amount) external onlyOwner {
        _mint(to, amount);
    }

    /// @notice Burns `amount` of the caller's own tokens.
    function burn(uint256 amount) external {
        _burn(msg.sender, amount);
    }

    /// @notice Stops all transfers, mints and burns until unpause() is called.
    function pause() external onlyOwner {
        _paused = true;
    }

    /// @notice Allows transfers, mints and burns again.
    function unpause() external onlyOwner {
        _paused = false;
    }

    // transfer and transferFrom are overridden only to keep the parameter
    // names used in the published ABI (recipient, sender, amount).

    function transfer(address recipient, uint256 amount) public override returns (bool) {
        return super.transfer(recipient, amount);
    }

    function transferFrom(address sender, address recipient, uint256 amount) public override returns (bool) {
        return super.transferFrom(sender, recipient, amount);
    }

    // Every balance change (transfer, mint, burn) goes through _update.
    function _update(address from, address to, uint256 value) internal override {
        require(!_paused, "Token is paused");
        super._update(from, to, value);
    }
}
