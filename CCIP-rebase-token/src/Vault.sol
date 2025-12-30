// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {IRebaseToken} from "../src/Interfaces/IRT.sol";

/**
 * @title Vault
 * @author Timileyin Adedokun
 * @notice We need to pass the token address to the constructor
 * create a deposit function that mints tokens to the user equal the amount user deposited
 */
contract Vault {
    // ==========ERROR===========
    error RT_Vault_Redeem_failed();

    // =============EVENT=============

    event Deposit(address indexed user, uint256 amount);

    IRebaseToken private immutable i_rebaseToken;

    constructor(IRebaseToken _rebaseToken) {
        i_rebaseToken = _rebaseToken;
    }

    receive() external payable {}

    function getterAddress() external view returns (address) {
        return address(i_rebaseToken);
    }

    /**
     * The user deposit Eth and the valut mints RBT for them at the current globalRate.
     * The user's interest is calculated by how long they hold RBT.
     */
    function deposit() external payable {
        uint256 interestRate = i_rebaseToken.getGlobalInterestRate();
        i_rebaseToken.mint(msg.sender, msg.value, interestRate);
        emit Deposit(msg.sender, msg.value);
    }

    function redeem(uint256 _amount) external {
        if (_amount == type(uint256).max) {
            _amount = i_rebaseToken.balanceOf(msg.sender);
        }
        i_rebaseToken.burn(msg.sender, _amount); // will burning from an empty balance reverting bubble up to to here. it seems that reversion is the only thing we depend on against reentrancy here. the Assumption. test it to confirm.
        (bool succes,) = payable(msg.sender).call{value: _amount}("");
        if (!succes) {
            revert RT_Vault_Redeem_failed();
        }
    }

    function getRebaseTokenAddress() public view returns (address) {
        return address(i_rebaseToken);
    }
}
 