// SPDX-License-Identifier: MIT
pragma solidity ^0.8.13;

import {Test} from "forge-std/Test.sol";
import {RebaseToken} from "../src/RebaseToken.sol";
import {RebaseTokenPool} from "../src/RebaseTokenPool.sol";
import {Vault} from "../src/Vault.sol";

import {IRebaseToken} from "../src/Interfaces/IRT.sol";
import {CCIPLocalSimulatorFork} from "../lib/chainlink-local/src/ccip/CCIPLocalSimulatorFork.sol";
import {Register} from "../lib/chainlink-local/src/ccip/Register.sol";
import {IERC20} from "../src/RebaseTokenPool.sol";
import {RegistryModuleOwnerCustom} from
    "../lib/ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/RegistryModuleOwnerCustom.sol";
import {TokenAdminRegistry} from "../lib/ccip/contracts/src/v0.8/ccip/tokenAdminRegistry/TokenAdminRegistry.sol";
import {TokenPool} from "../lib/ccip/contracts/src/v0.8/ccip/pools/TokenPool.sol";
import {Client} from "../lib/ccip/contracts/src/v0.8/ccip/libraries/Client.sol";
import {IRouterClient} from "../lib/ccip/contracts/src/v0.8/ccip/interfaces/IRouterClient.sol";
import {RateLimiter} from "../lib/ccip/contracts/src/v0.8/ccip/libraries/RateLimiter.sol";

contract CrossChainTest is Test {
    address owner = makeAddr("owner");
    address user = makeAddr("user");
    uint256 sepoliaFork;
    uint256 arbSepoliaFork;
    uint256 SEND_VALUE = 1e5;

   string sepolia_eth = "https://eth-sepolia.g.alchemy.com/v2/CjCV68yIaWnwE5Epjmwb_";
    string arb_sepolia = "https://arb-sepolia.g.alchemy.com/v2/CjCV68yIaWnwE5Epjmwb_";

    CCIPLocalSimulatorFork ccipSimulatorFork;

    // this two shows us deploying token on both sides of the chains.
    RebaseToken sepoliaToken;
    RebaseToken arbSepoliaToken;
    Vault vault;

    RebaseTokenPool sepoliaPool;
    RebaseTokenPool arbSepoliaPool;

    Register.NetworkDetails sepoliaNetworkDetails;
    Register.NetworkDetails arbSepoliaNetworkDetails;

    function setUp() public {
        sepoliaFork = vm.createSelectFork(sepolia_eth); // source chain
        arbSepoliaFork = vm.createFork(arb_sepolia); // destination chain

        ccipSimulatorFork = new CCIPLocalSimulatorFork(); // since we can't fork the Decentralized Oracle network itself. This gives us power to control how it would have routed messages and handle cthings. we get to control how things go.
        vm.makePersistent(address(ccipSimulatorFork));

        sepoliaNetworkDetails = ccipSimulatorFork.getNetworkDetails(block.chainid); // gets the network details of whatever network this is on.
        vm.startPrank(owner);
        sepoliaToken = new RebaseToken();
        vault = new Vault(IRebaseToken(address(sepoliaToken)));
        sepoliaPool = new RebaseTokenPool(
            IERC20(address(sepoliaToken)),
            new address[](0),
            sepoliaNetworkDetails.rmnProxyAddress,
            sepoliaNetworkDetails.routerAddress
        );
        sepoliaToken.grantMintAndBurnRole(address(vault));
        sepoliaToken.grantMintAndBurnRole(address(sepoliaPool));
        RegistryModuleOwnerCustom(sepoliaNetworkDetails.registryModuleOwnerCustomAddress).registerAdminViaOwner(
            address(sepoliaToken)
        );
        TokenAdminRegistry(sepoliaNetworkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(sepoliaToken));
        TokenAdminRegistry(sepoliaNetworkDetails.tokenAdminRegistryAddress).setPool(
            address(sepoliaToken), address(sepoliaPool)
        );

        vm.stopPrank();

        // =================Arbitrum sepolia======================
        vm.selectFork(arbSepoliaFork); // we are now currently in arbsepolia fork
        vm.startPrank(owner);
        arbSepoliaNetworkDetails = ccipSimulatorFork.getNetworkDetails(block.chainid);
        arbSepoliaToken = new RebaseToken();
        arbSepoliaPool = new RebaseTokenPool(
            IERC20(address(arbSepoliaToken)),
            new address[](0),
            arbSepoliaNetworkDetails.rmnProxyAddress,
            arbSepoliaNetworkDetails.routerAddress
        );
        arbSepoliaToken.grantMintAndBurnRole(address(arbSepoliaPool));
        RegistryModuleOwnerCustom(arbSepoliaNetworkDetails.registryModuleOwnerCustomAddress).registerAdminViaOwner(
            address(arbSepoliaToken)
        );
        TokenAdminRegistry(arbSepoliaNetworkDetails.tokenAdminRegistryAddress).acceptAdminRole(address(arbSepoliaToken));
        TokenAdminRegistry(arbSepoliaNetworkDetails.tokenAdminRegistryAddress).setPool(
            address(arbSepoliaToken), address(arbSepoliaPool)
        );
        vm.stopPrank();

        configureTokenPool(
            sepoliaFork,
            address(sepoliaPool),
            arbSepoliaNetworkDetails.chainSelector,
            address(arbSepoliaPool),
            address(arbSepoliaToken)
        );
        configureTokenPool(
            arbSepoliaFork,
            address(arbSepoliaPool),
            sepoliaNetworkDetails.chainSelector,
            address(sepoliaPool),
            address(sepoliaToken)
        );
    }

    function configureTokenPool(
        uint256 fork,
        address localPool,
        uint64 remoteChainSelector,
        address remotePool,
        address remoteTokenAddress
    ) public {
        vm.selectFork(fork);
        vm.prank(owner);
        bytes memory remotePoolAddresses = abi.encode(remotePool);//new bytes(1); // a bytes array that takes in an encoded version of the remotePool.
        // remotePoolAddresses[0] =  //  we encode the pool address of the remote Pool, then assign it to the first index.
        TokenPool.ChainUpdate[] memory chainsToAdd = new TokenPool.ChainUpdate[](1); // an array of struct, each struct is the details of the chain.
        chainsToAdd[0] = TokenPool.ChainUpdate({
            remoteChainSelector: remoteChainSelector,
            allowed: true,
            remotePoolAddress: remotePoolAddresses,
            remoteTokenAddress: abi.encode(remoteTokenAddress),
            outboundRateLimiterConfig: RateLimiter.Config({isEnabled: false, capacity: 0, rate: 0}),
            inboundRateLimiterConfig: RateLimiter.Config({isEnabled: false, capacity: 0, rate: 0})
        });
        TokenPool(localPool).applyChainUpdates(chainsToAdd);
    }

    function bridgeTokens(
        uint256 amountToBridge,
        uint256 localFork,
        uint256 remoteFork,
        Register.NetworkDetails memory localNetworkDetails,
        Register.NetworkDetails memory remoteNetworkDetails,
        RebaseToken localToken,
        RebaseToken remoteToken
    ) public {
        vm.selectFork(localFork);
        vm.startPrank(user);
        Client.EVMTokenAmount[] memory tokenAmount = new Client.EVMTokenAmount[](1); // does this often take more than one token transfers at a time.
        tokenAmount[0] = Client.EVMTokenAmount({token: address(localToken), amount: amountToBridge}); // this struct holds the token and the amount we intent to bridge

        Client.EVM2AnyMessage memory message = Client.EVM2AnyMessage({
            receiver: abi.encode(user),
            data: "",
            tokenAmounts: tokenAmount,
            feeToken: localNetworkDetails.linkAddress,
            extraArgs: Client._argsToBytes(Client.EVMExtraArgsV1({gasLimit: 500_000}))
        }); // any message we intend to send alongside the token. From an EVM source chain to a non EVM compatible chain.

        uint256 fee =
            IRouterClient(localNetworkDetails.routerAddress).getFee(remoteNetworkDetails.chainSelector, message); // gets the fee it will cost to send the message accross chain based on destination chain, and probably message quantity too,This function calls the router, the router then calls the onRamp, the onRamp then returns the fee fee amount it will cost, using link token as fee. if we did not provide a fee
            vm.stopPrank();
        ccipSimulatorFork.requestLinkFromFaucet(user, fee); // we get link faucet for fee payment
        vm.prank(user);
        IERC20(localNetworkDetails.linkAddress).approve(localNetworkDetails.routerAddress, fee); // did we approve router to spend our link as fee? Yes keh deh keh dear mi. We basically gave the fee to router for performing the action. pay for service ko sofe.
        vm.prank(user);
        IERC20(address(localToken)).approve(localNetworkDetails.routerAddress, amountToBridge); // we approve router on our rebaseToken to spend i.e being able to transfer amount we intend to bridge || since we are currently pranking user is msg.sender
        uint256 localBalanceBefore = localToken.balanceOf(user);
        vm.prank(user); // record balance before we bridge
        IRouterClient(localNetworkDetails.routerAddress).ccipSend(remoteNetworkDetails.chainSelector, message); // we send message accross, inside it is our token amount to bridge as well.
        uint256 localBalanceAfter = localToken.balanceOf(user);
        assertEq(localBalanceAfter, localBalanceBefore - amountToBridge);
        uint256 localUserInterestRate = localToken.getUserInterestRate(user);


    
        vm.selectFork(remoteFork);
          vm.warp((block.timestamp + 900)); // it takes a few minutes before message sends across chain. We simulate that.
        uint256 remoteBalanceBefore = remoteToken.balanceOf(user); // user balance before message delivers.

            vm.selectFork(localFork);
             ccipSimulatorFork.switchChainAndRouteMessage(remoteFork); // switches the fork/chain for use. so now its acting like the DON has passed the message across.
    //  is the ccip token message instant????

         
            vm.selectFork(remoteFork);
        uint256 remoteBalanceAfter = remoteToken.balanceOf(user);
        assertEq(remoteBalanceAfter, remoteBalanceBefore + amountToBridge); // this is what led to an overflow, the money hasnt gotten in yet.
        uint256 remoteUserInterestRate = remoteToken.getUserInterestRate(user);
        assertEq(remoteUserInterestRate, localUserInterestRate); // go over the code again it seems some things are out of order.
    }

    function testBridgeAllTokens() public {
        vm.selectFork(sepoliaFork);
        vm.deal(user, SEND_VALUE);
        vm.prank(user);
        Vault(payable(address(vault))).deposit{value: SEND_VALUE}();
        assertEq(sepoliaToken.balanceOf(user), SEND_VALUE); // checking if user's balance is same as what we deposited
        bridgeTokens(
            SEND_VALUE,
            sepoliaFork,
            arbSepoliaFork,
            sepoliaNetworkDetails,
            arbSepoliaNetworkDetails,
            sepoliaToken,
            arbSepoliaToken
        );

        vm.selectFork(arbSepoliaFork);
        vm.warp(block.timestamp + 20 minutes);
        bridgeTokens(
            arbSepoliaToken.balanceOf(user),
            arbSepoliaFork,
            sepoliaFork,
            arbSepoliaNetworkDetails,
            sepoliaNetworkDetails,
            arbSepoliaToken,
            sepoliaToken
        );
    }
}
