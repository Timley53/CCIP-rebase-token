// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {ERC20} from "../lib/openzeppelin-contracts/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "../lib/openzeppelin-contracts/contracts/access/Ownable.sol";
import {AccessControl} from "../lib/openzeppelin-contracts/contracts/access/AccessControl.sol";

/**
 * @title Reabse Token
 * @author Adedokun Timileyin
 * @notice This is a cross-chain rebase token that incentivizes users to deposit into a vault
 * The interest rate in the smart contract can only decrease.
 * Each user's interest rates should be the global interest rates at the time of depositing
 * The global interest rates changes over time, but it only decreases. Hence why it rewards early adopters. The later you deposit into the vault, the lower your interest rates are compared to the start.
 */
contract RebaseToken is ERC20, Ownable, AccessControl {
    // ============error============
    error RBT_InterestRateCanOnlyDecrease(uint256 oldInterestRate, uint256 newInterestRate);

    // ==============Events===============
    event IncreaseInterestRate(uint256 newInterestRate);

    // =======Variables=============
    uint256 public constant PRECISION_FACTOR = 1e18;
    uint256 private s_interestRate = (5 * PRECISION_FACTOR) / 1e8;
    mapping(address => uint256) public s_userInterestRates;
    mapping(address => uint256) private s_userLastUpdatedTimestamp;

    bytes32 private constant MINT_AND_BURN_ROLE = keccak256("MINT_AND_BURN_ROLE");

    constructor() ERC20("Rebase Token", "RBT") Ownable(msg.sender) {}

    function grantMintAndBurnRole(address _account) external onlyOwner {
        _grantRole(MINT_AND_BURN_ROLE, _account);
    }

 

 

    /**
     *
     *
     * we set users interest rate at the time of minting'
     * second time minting for a user will change their interest rates, so  we must mint their already accrued interest to them before chnaging the rates.
     * We reset the current interest rates to the global interest rates at the time of minting, but before that we make sure we mint the already accrued interests.
     * The interest rate we change to will be used to calculate the interests of hodl moving forward.
     */
    function mint(address _to, uint256 _amount, uint256 userInterestRate) external onlyRole(MINT_AND_BURN_ROLE) {
        _mintAccruedInterest(_to); // before we mint a new token at all, we mint the already accrued interests
        s_userInterestRates[_to] = userInterestRate;
        _mint(_to, _amount);
    }
    
    function burn(address _from, uint256 _amount) external onlyRole(MINT_AND_BURN_ROLE) {
        _mintAccruedInterest(_from); // balance of slightly increases here, Yes because the interest accrued up until now is first added to principal.

        _burn(_from, _amount); // when user burns they only burn the amount they passed, but what if a user wants to burn all, redeem all.
    } // function logic flaw, the uer's balance will never be empty sisnce mintAccruedInterest will always pass before burning.




    function transfer(address _recipient, uint256 _amount) public override returns (bool) {

        //   if (balanceOf(_recipient) == 0) { // if receipient has no balance, we can transfer user's interest rates 
        //     s_userInterestRates[_recipient] = s_userInterestRates[msg.sender];
        // } // if the account is empty, we want the token tied to the interest rate. So it follows it around.

        _mintAccruedInterest(msg.sender);
        _mintAccruedInterest(_recipient);// this gives user ability to reset a reciepient's accruement timer to new, is this desired?
        //  if we put resetting any user's interest rate inside the mintAccruedInterests, this solves the issue of giving new token to old user. but also gives sender ability to control when a user's interests is set.
        if (_amount == type(uint256).max) {
            _amount = balanceOf(msg.sender);
        }

        if (balanceOf(_recipient) == 0) {
             // if receipient has no balance, we can transfer user's interest rates 
            s_userInterestRates[_recipient] = s_userInterestRates[msg.sender];
        } // if the account is empty, we want the token tied to the interest rate. So it follows it around.


      

        return super.transfer(_recipient, _amount);
    }

    function transferFrom(address _sender, address _recipient, uint256 _amount) public override returns (bool) {
        _mintAccruedInterest(_sender);
        _mintAccruedInterest(_recipient);

        if (_amount == type(uint256).max) {
            _amount = balanceOf(_sender);
        }

        if (balanceOf(_recipient) == 0) {
            s_userInterestRates[_recipient] = s_userInterestRates[_sender];
        }

        return super.transferFrom(_sender, _recipient, _amount);
    }
       /**
     * @param _user user
     * This function gets users actual token balance without calculating the interest accrued since the last time., though overtime, the accrued interest compounds into the principal once minted.
     */
    function principalBalanceOf(address _user) external view returns (uint256) {
        return super.balanceOf(_user);
    }
        /**
     *
     * @param _user users balance we are checking.
     * Rebase tokens are different, user's balance shift and moves. I beleieve the total supply minted and current interests rates contributes to this, confirm if right or wrong as we go along? (this line is informational bias, factoring how i've heard that balance shift in wallets before, it doesn't relate to this project. but yes rebase tokens are different) 
     * Here is why, in the case of this project,our current balance changes based on accrued interests, meaning it increases everytime we check it within a period interval.
     * 
     */
    function balanceOf(address _user) public view override returns (uint256) {
        // get the current principal balance of the user ().
        return (super.balanceOf(_user) * _calculateUserAccumulatedInterest(_user)) / PRECISION_FACTOR;
    }

    function _calculateUserAccumulatedInterest(address _user) internal view returns (uint256 linearInterest) {
        uint256 timeElapsed = block.timestamp - s_userLastUpdatedTimestamp[_user];
        linearInterest = PRECISION_FACTOR + (s_userInterestRates[_user] * timeElapsed); // Principal isn't added here, just the interests.

        // adding  WAD rather multiplying it, i need to understand the issues with it. smells fishy.
    }
    

    function _mintAccruedInterest(address _user) internal {
        // find their current balance of rebase tokens that have been minted to the user -> principal, this should be their initial rebase token representing their deposit.
        // calculate their current balance including any interest -> balanceOf, this should be their total balance of RBT + interests calculated in RBT
        // calculate the number of tokens that need to be minted to the user ->
        // mint the interest to the user.
        // set users last updatedTimestamp.
        uint256 previousPrincipleBalance = super.balanceOf(_user);
        uint256 currentBalance = balanceOf(_user);
        uint256 theDifference = currentBalance - previousPrincipleBalance;

        s_userLastUpdatedTimestamp[_user] = block.timestamp; 
        _mint(_user, theDifference);
    }

       function setInterestRate(uint256 _newInterestRate) external onlyOwner {
        if (_newInterestRate > s_interestRate) {// protocol's idea is that interest would only be allowed to decrease, by what factor, or just randomly assigned.
            // it should revert if we are trying to increase.
            revert RBT_InterestRateCanOnlyDecrease(s_interestRate, _newInterestRate);
        }
        s_interestRate = _newInterestRate;

        emit IncreaseInterestRate(_newInterestRate);
    }


    function getMintAndBurnRole() public pure returns (bytes32) {
        return MINT_AND_BURN_ROLE;
    }
    
    function getGlobalInterestRate() external view returns (uint256) {
        return s_interestRate;
    }
    
    function getUserInterestRate(address user) external view returns (uint256) { 
        return s_userInterestRates[user];
    }

}
