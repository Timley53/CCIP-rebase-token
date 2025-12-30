// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Test, console} from "forge-std/Test.sol";
import {Vault} from "../../src/Vault.sol";
import {IRebaseToken} from "../../src/Interfaces/IRT.sol";
import {RebaseToken} from "../../src/RebaseToken.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";

contract RTTest is Test {
    RebaseToken private rebaseToken;
    Vault private vault;
    uint256 amountToDash = 20 ether;

    // accounts
    address private user1 = makeAddr("owner");
    address private user2 = makeAddr("user");

    // gammmmerrrrrrr purrrrr
    address oldUserBob = makeAddr("bob");
    address newUserBobButJim = makeAddr("jim");

    function setUp() public {
        vm.deal(user2, 20 ether);
        vm.startPrank(user1);
        rebaseToken = new RebaseToken();
        vault = new Vault(IRebaseToken(address(rebaseToken)));
        // vm.prank(user1);
        rebaseToken.grantMintAndBurnRole(address(vault));
        vm.stopPrank();
    }

    // because even though user deposits, into the vault, the vault doesn't automatically grow the eth that amounts to user's interest. so we have to deal the vault some Token
    function addRewardToVault(uint256 rewardAmount) public {
        vm.deal(user2, (rewardAmount + 10 ether));
        vm.prank(user2);
        (bool success,) = payable(address(vault)).call{value: rewardAmount}("");
    }

    function testDepositIsLinear(uint256 amount) public {
        // deposit
        vm.assume(amount > 0);
        
        amount = bound(amount, 1e5, type(uint96).max);
        vm.startPrank(user1);
        vm.deal(user1, amount);
        vault.deposit{value: amount}();

        // check first balance after deposit
        uint256 startBalance = rebaseToken.balanceOf(user1);
        // console.log("startbalance", amount);
        assertEq(startBalance, amount);

        vm.warp(block.timestamp + 1 hours);

        // check mid balance after deposit and 1 hour accrument of interest
        uint256 midBalance = rebaseToken.balanceOf(user1);
        // console.log("midBalance", amount);
        assert(midBalance > startBalance); // should slightly be since some times has passed.

        vm.warp(block.timestamp + 1 hours);

        // check balance again after 1hour warp
        uint256 endBalance = rebaseToken.balanceOf(user1);
        // console.log("endBalance", amount);
        assert(endBalance > midBalance);

        assertApproxEqAbs(endBalance - midBalance, midBalance - startBalance, 1); // they change at same rate, interest grown over same principal balance within a constant time interval should be the same.

        vm.stopPrank();
    }

    function testReedemStraightAway(uint256 amount) public {
        amount = bound(amount, 1e5, type(uint96).max);
        // 1. deposit
        vm.startPrank(user1);
        vm.deal(user1, amount);
        vault.deposit{value: amount}();
        assertEq(rebaseToken.balanceOf(user1), amount); // no accrued interest since we just deposit.
        //
        vault.redeem(type(uint256).max);
        assertEq(rebaseToken.balanceOf(user1), 0);
        assertEq(address(user1).balance, amount);
        vm.stopPrank();
    }

    function testReedemAfterTimeSomeTime(uint256 depositAmount, uint256 time) public {
        time = bound(time, 1000, type(uint96).max);
        depositAmount = bound(depositAmount, 1e5, type(uint96).max);

        vm.deal(user1, depositAmount);

        vm.prank(user1);
        // user deposit
        vault.deposit{value: depositAmount}();
        // check user balance of token
        // uint256 initialBalance = rebaseToken.balanceOf(user1);
        //warp time
        vm.warp(block.timestamp + time);
        uint256 accruedBalance = rebaseToken.balanceOf(user1);

        // since vault paying user's back happens in this function, we are to give value money here
        // kind gesture from our friend user2 for giving us his money for free. bless yah buddy!
        addRewardToVault(accruedBalance - depositAmount);
        vm.prank(user1);
        vault.redeem(type(uint256).max);

        // assert If redeemed amount is greater than deposit amount
        uint256 newBalance = address(user1).balance;

        assert(depositAmount < newBalance);

        vm.stopPrank();
    }

    function testTransfer(uint256 amount, uint256 amountToSend) public {
        amount = bound(amount, 1e5 + 1e5, type(uint96).max);
        amountToSend = bound(amountToSend, 1e5, amount - 1e5);

        // deposit
        vm.deal(user1, amount);
        vm.prank(user1);
        vault.deposit{value: amount}();

        address user3 = makeAddr("user3");
        uint256 userBalance = rebaseToken.balanceOf(user1);
        uint256 user2balance = rebaseToken.balanceOf(user3);

        assertEq(userBalance, amount);
        assertEq(user2balance, 0);

        // owner reduces the interest rate
        vm.prank(user1);
        rebaseToken.setInterestRate(4e10);

        // transfer
        vm.prank(user1);
        rebaseToken.transfer(user2, amountToSend);
        uint256 userBalanceAfterTransfer = rebaseToken.balanceOf(user1);
        uint256 user2BalanceAfterTransfer = rebaseToken.balanceOf(user2);
        assertEq(userBalanceAfterTransfer, userBalance - amountToSend);// should be zero but if not it means something was intentionally left behind.
   
        assertEq(user2BalanceAfterTransfer, amountToSend);   

        // check the user interest rate
        assertEq(rebaseToken.getUserInterestRate(user2), 5e10);
    }

    function testCannotSetInerestRateIfNotOwner() public {
        vm.prank(user2);
        vm.expectPartialRevert(bytes4(Ownable.OwnableUnauthorizedAccount.selector));
        rebaseToken.setInterestRate(5e10);
    }

    function testCannotCallMintAndBurn() public {
        uint256 userinterestRate = rebaseToken.getUserInterestRate(user2);
        vm.startPrank(user2);
        vm.expectRevert(
            abi.encodeWithSelector(
                IAccessControl.AccessControlUnauthorizedAccount.selector, user2, rebaseToken.getMintAndBurnRole()
            )
        );
        rebaseToken.mint(user1, 1e8, userinterestRate);
        vm.stopPrank();
    }

    function testGetPrincipalBalanceAmount(uint256 amount) public {
        amount = bound(amount, 1e5, type(uint96).max);
        vm.deal(user1, amount);
        vm.prank(user1);
        vault.deposit{value: amount}();
        //check principal balance of
        uint256 pBalanceInitial = rebaseToken.principalBalanceOf(user1);

        vm.warp(block.timestamp + 1 hours);
        uint256 pBalanceInitial1h = rebaseToken.principalBalanceOf(user1);
        assertEq(pBalanceInitial, pBalanceInitial1h);
    }

    function testGetRebaseTokenAddress() public {
        assertEq(vault.getRebaseTokenAddress(), address(rebaseToken));
    }

    function testRateCanOnlyDecrease(uint256 amount) public {
        uint256 initialInterestRate = rebaseToken.getGlobalInterestRate();
        amount = bound(amount, initialInterestRate + 1e5, type(uint256).max);
        vm.prank(user1);
        vm.expectPartialRevert(bytes4(RebaseToken.RBT_InterestRateCanOnlyDecrease.selector));
        rebaseToken.setInterestRate(amount);
    }

    function testGamingTheSystem() public {
            // lets dash them both some money
            vm.deal(oldUserBob, amountToDash);
            vm.deal(newUserBobButJim, amountToDash);

        //  first user deposit tiny amount to capture old interest rates
            //old deposit into vault and mint token with old interest rates
            vm.prank(oldUserBob);
            vault.deposit{value: 0.5 ether}();
            
            // check interest rate of user at the time
            uint256 oldBobsInitialInterestRate = rebaseToken.getUserInterestRate(oldUserBob);
            uint256 oldBobsInitialprincipalBalanceOf = rebaseToken.principalBalanceOf(oldUserBob);
            console.logUint(oldBobsInitialInterestRate);
            console.logUint(oldBobsInitialprincipalBalanceOf);

            // lets do some time travelling shit.
            vm.warp(block.timestamp + 256 days);
            vm.prank(user1);
            rebaseToken.setInterestRate(3e10);

        // then deposit later in life, then transfers it to old account.
            // deposit into new user account
                vm.prank(newUserBobButJim);
                vault.deposit{value: 10 ether }();
            // check interest rate of new user

            // transfer token to old user
                vm.prank(newUserBobButJim);
                rebaseToken.transfer(oldUserBob, type(uint256).max);
           uint256 globalInterestRateAtTheTime = rebaseToken.getGlobalInterestRate();
        // check old user interest rates, principal balance
             uint256 oldBobsNewnterestRate = rebaseToken.getUserInterestRate(oldUserBob);
            uint256 newBobsNewPrincipalBalanceOf = rebaseToken.principalBalanceOf(oldUserBob);
            console.logUint(oldBobsNewnterestRate);
            console.logUint(newBobsNewPrincipalBalanceOf);
            

    }
}


// 0x0000000000000000000000005b38da6a701c568545dcfcb03fcb875f56beddc40000000000000000000000000000000000000000000000000000000001c9c380 transfer signature