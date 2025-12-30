# Cross-chain token

1. A protocol that allows users to deposit into a vault and in return, receive
2. Rebase token -> balanceOf functions shows user's balance but, not in the usal address to amount manner, i believe it is somewhat calculated.

- Balance of tokens increase linearly with time
- mint tokens to our users every time they perform an action (minting, burning transferring, or .... bridging).

3. Interest rate

- Individually set an interest rate or each based on some global interest rate of the protocol at the time the user deposits into the vault.
- This global interest rate can only descrease to incentivise/reward early adopters.
- it increases early adoptions

Here is my summary of the interest rates, it seems to be to control the adoption rates of users. since its meant to decrease, it lets early adopters know that they'd be the ones to get the best deals because after them interest rates goes down. Also an early adopter can quickly deposit large sum so the large interest rate can be more beneficial.

Here is my question? Is interest rate based solely on time of deposit or it is set at time of deposit for each users and they have snapshots of interest rates as at the time. Even if global interest rates reduces they still have same interest rate they began with when depositing new funds.

my believe is, it should be time of deposit based. each deposit gets the interest rates as at the time of deposit

ok so user's interest rate is set at the time of deposit, but when they deposit again, they get the current interest rate as well, but here is my question, does it override the previous ones. or it is only set for the new deposit. so each deposit gets its own interest rates.

On the matters of decimal places.

question? i need to know how she calculates the interests itself. does she seperates the user's deposit
it seems she seperates the principal balance(initial token minted for the actual deposit), from the interests, but let see how it goes

She is trying to use the initial balance ERC20 balance and the balanceOf function we created to find accrued interests, here is something interesting, the balanceOf is actual reading the super too. so we figured it out. She calculates the interests by times elapsed seperately. then in the BalanceOf she uses the principal times interest accrued with time to get current balance
Interest accrued with time -> measured from last time we did an action that mutates the principal up until this moment.
Principal the actual balance in ERC20 token.

One thing is constant in all this. regardless of user's action, interest will always accrue as long as they have balance. what changes is the time difference, and interest rates.

Now here is a question i have. which behaviour is prefered from a user, minting willy-nilly so they mint accrued interests and add it to principal which increases yeild against next time. but time factor and interest rates reduces.
Or letting user keep principal stale but time factor and old interest rates increases yeild?

---

Total supply doesn't include the alredy minted token alongside.

When we transfer the minted tokens to a receipient, we let the reciepient inherit our interest rate, since the interest rate is tied to the time of mint of that token, so it should follow. but this should only be allowed if the reciepient doesn't yet have any interest rate i.e they are new to the protocol. reciepient could also be an alredy existing user's wallet just trying to seperate accountings.

receiever always inherit sender's interest rate if reciepient's balanceOf is 0.

If not receiver recieves token and the interest rates arent touch so far at least.

another question, how is the rebaseToken value calculated against the deposited assets?

It seems the vaults rewards depositors. The surrounding factors are lending,or other actions but not fully clear yet.

I think the rebase token is for the cross chain router to call. For assets that needs to be locked or relased.

I need to understand more of what our Pool does and how it fits best into the game.

####### sepoliaFork = vm.createSelectFork("sepolia-eth");
arbSepoliaFork = vm.createFork("arb-sepolia");
findout what this does

=======Rereading the entire codebase to understand its whole story======

The interest rate is extrememly tiny, to make it that tiny, is it under the assumption that the time calculation will be minute as well, because if not, it deters participants.
0.00000005% growth per day is extremely small. so when is it calculated by.
Do rebase token not work wwith total supply?

Why do we mint?

what happens when we mint a new user their accrued intersts, when both balances are 0,does it revert or shows 0.

> > > > > > > Since the single point of interest change at \_mintAccruedInterets, why not set the user's interest rate inside that function, It will disrupt the transfer function's approach. since we transfer interest rates there too, but if we move the interest transfer upwards, we should be able to bypass the mintAccrue issue since balance if 0, so no balance to calculate interest with while running that internal function.Actually no, I must comeback to this after finishing the work. The transfer logic carries a big flaw and the idea i suggested also carries a flaw, so unless the design approach of the business logic is stated, we can't say for sure what works, but listing out all the possible paths this could lead to could be fun, not really a waste of time, just have to pick a time in this week to come play with it, maybe friday evening.===============????????????

The idea behind minting, minting occurs when a user deposits, to let the new deposit be calculated with the global interest rates as of their time of deposits, we must mint the accured interest of the previous deposit up until the time of new deposit.

The interest of previous becomes a part of the principal, it gets treated as a principal in next interest calculation. The interest rate changes after deposit, and the accrual begins from their

Burning, likely occurs when a user withdraws

Why not burn the principal directly?, what problem will that cause in terms of proportionality.

deposit -> mint( -> mintacrued interest, changeInterestRates, mint to user)

redeem -> burn

Why can't transfer happen on principal balanceOf instead? Interest\*time will only be calculated against balance seperately, so whatever user principal balances are, the interest accrued will reflect after multiplied against balance.

First test approach? If user creates an account and deposit tiny amount, then later deposit in another account and tranfers from that account to the old one. the interest rate doesn't change.

================Understanding CCIP============

Understand what TokenAdminRegistry and RegistryModuleOwnerCustom is.
who are the admins of the token

> > > > > > > > this line below is quiet interesting, it registers the owner of the token as the admin, it expects the token to use openzepplin's ownable parent contract, so it can call the owner function on it, then register's the owner as admin
> > > > > > > > RegistryModuleOwnerCustom(sepoliaNetworkDetails.registryModuleOwnerCustomAddress).registerAdminViaOwner(
> > > > > > > > address(sepoliaToken)
> > > > > > > > ); when calling this function the actual owner of the function must be the caller
> > > > > > > > i_tokenAdminRegistry.proposeAdministrator(token, admin); // this function is what actually begins the process of registering the token, it propose an administrator for a token, the admin is the token owner., the RegistryModuleOwnerCustom calls the tokenAdminRegitry, it is the only address allowed to call it for this function except the tokenAdminRegistry owner itself. the tokenAdminRegistry sets the Administrator to the pendingAdministrator, then when the admin(owner) calls the adminRegistry to accept the role, passing in the tokenAddress itself so tokenAdminRegistry can use it to find its struct in its mapping, then configure it.

WHat is the role of onRamp and Router, what is their sequence. and relationship with the pool.
who calls the pool, onRamp or router

when we call ccipSend on the router contract, the router's internal logic find the corresponding onRamp using the destinationChainSelector.This means per each chainSelector, their is an onRamp on the source chain with its own offRamp on the destination chain. this must be why there is two different lanes, on the destination chain, their will be an onRamp with its own offRamp on this side. Its a two lane relay way.
For better wording, each chainSelector, has an

sourceChainOnRamp ============> destinationChainOffRamp
destinationChainOffRamp <============ sourceChainOnRamp

coming from neutrality

it seems every single parties are independent of themselves, chain selectors are like chain IDs regardless of any activities. inside their struct they have their own details

The router contract is deployed on each chain, when a message gets to it as EVM2AnyMessage, it finds the onRamp for the destination chain, it has a mapping of all onRamps for other chains thats not his own. Each onRamp is particular to its own destination chain

userSendsMessagebyCallingrouter'sCCIPsend ==> router( -> checks for the destination chain's onRamp in its mapping -> checks for the token user intends to pay fee from, only takes LINK or the wrapped version of the native token like WETH, >>if no address is provided that means user intends to pay in native, so router checks the msg.value to check if it matches the feeAmaount, since the ccipsend function is payable the function call from user sends eth along. Then the router deposits the eth into the WETH contract, "routers own balance on WETH", the router then transfer the fee from itself to the onRamp contract, then router transfers the actual token from its caller(user) to the token's pool. it then forwards the message to the onRamp) ==> onRamp(forwardFromRouter gets called on the onRamp contract, the onRamp contract checks if the original sender of the contract is on the allow lists of the destination chain, reconstructs a new message struct with extraArguments, which includes the messageID, sequenceNumber and nonce, the oRamp contract calls the lock or burn function on sourcePool, ) => TokenPool()

sanity check==========
when the message gets Forwarded to OnRamp, the onRamp checks if the original sender of the message is a member of the allowedSendersList in the destinationChanConfig.
first question, how is the allowedSenderslist set? It is set by a contract that the onRamp must recognize, meaning an admin-style caller.
applyAllowListUpdates() == this function call sets allow list of a destination chain,
This config style is per destination bassed, not by token pool. meaning, each destinationchain has lists of allowed message senders, now what i noticed is, it is not mapped to which token they are allowed to send message from. Now who exactly is the admin that calls the onRamp, and how is the update passed.

The message.Id, is hashed only after the entirety of the internal.Message struct has been constructed, it is a hash of the newMessage struct and a keccak256 hash of encoded parameters which are, (Internal.EVM_2_ANY_MESSAGE_HASH, i_chainSelector, destChainSelector, address(this))
