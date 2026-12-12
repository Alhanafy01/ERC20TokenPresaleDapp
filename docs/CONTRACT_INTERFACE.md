# Contract interface

This file describes the contracts as seen from `src/abis/Presale.json` and `src/abis/PlaceholderToken.json`. The Solidity source is not in this repository, so behaviour can only be inferred from function names, signatures and how the front end uses them.

Legend for the "Basis" column:
- **ABI**: stated directly by the ABI (name, inputs, outputs, mutability).
- **UI**: the front end calls it and the description follows from how the result is used.
- **Inference**: a reading of the name/signature that the repository cannot confirm.

## Presale contract

The ABI's `internalType` for the vesting struct is `struct SimplePresale.VestingConfig`, so the source contract is named `SimplePresale`.

### Constructor

| Signature | Description | Basis |
|-----------|-------------|-------|
| `constructor(address tokenAddress, uint256 _tokenPrice, uint256 _totalTokensForSale, uint256 _minContribution, uint256 _maxContribution, uint256 _tgePercentage, uint256 _numberOfIntervals, uint256 _intervalDuration, address initialOwner)` | Sets the sold token, price, sale size, contribution limits, vesting schedule and owner at deployment. | ABI, Inference |

### State-changing functions

| Function | Mutability | Description | Used by UI | Basis |
|----------|-----------|-------------|-----------|-------|
| `buyTokens()` | payable | Buys tokens with the ETH sent as `msg.value`. | User view, purchase | UI |
| `claimVestedTokens()` | nonpayable | Claims the caller's currently vested tokens. | User view, claim | UI |
| `addToWhitelist(address[] _addresses)` | nonpayable | Adds addresses to the whitelist (UI sends one address). | Presale Management | UI |
| `removeFromWhitelist(address[] _addresses)` | nonpayable | Removes addresses from the whitelist. | No | Inference |
| `setWhitelistRequired(bool _required)` | nonpayable | Switches between whitelist-only (private) and open (public) sale. | Presale Management | UI |
| `setPaused(bool _paused)` | nonpayable | Pauses or resumes the presale. | Presale Management | UI |
| `updatePrice(uint256 _newPrice)` | nonpayable | Sets the token price; the UI sends the value as wei per token (`parseEther`). | Presale Management | UI |
| `updateVestingConfig(uint256 _tgePercentage, uint256 _numberOfIntervals, uint256 _intervalDuration)` | nonpayable | Sets the share released at TGE, the number of release intervals and their length in seconds (the UI labels the duration in seconds). | Presale Management | UI |
| `withdrawETH()` | nonpayable | Withdraws the ETH collected by the presale, presumably to the owner. | No | Inference |
| `transferOwnership(address newOwner)` | nonpayable | Transfers contract ownership (Ownable). | No | ABI, Inference |
| `renounceOwnership()` | nonpayable | Removes the owner (Ownable). | No | ABI, Inference |

Which functions are owner-only cannot be confirmed from the ABI. The `OwnableUnauthorizedAccount` error suggests that admin functions use an Ownable modifier (inference).

### View functions

| Function | Returns | Description | Used by UI | Basis |
|----------|---------|-------------|-----------|-------|
| `owner()` | `address` | Contract owner; the UI shows the admin view to this account. | App | UI |
| `token()` | `address` | Address of the token being sold. | No | Inference |
| `tokenPrice()` | `uint256` | Current token price, displayed by the UI as ETH via `formatEther`. | User view | UI |
| `totalTokensForSale()` | `uint256` | Total tokens allocated to the sale. | User view | UI |
| `soldTokens()` | `uint256` | Tokens sold so far. | User view | UI |
| `minContribution()` | `uint256` | Minimum ETH per purchase (or per user; not confirmable). | User view | UI, Inference |
| `maxContribution()` | `uint256` | Maximum ETH per purchase (or per user; not confirmable). | User view | UI, Inference |
| `paused()` | `bool` | Whether the presale is paused. | No (UI reads `isPaused` from `getDetailedPresaleInfo`) | Inference |
| `whitelistRequired()` | `bool` | Whether only whitelisted addresses may buy. | User view | UI |
| `whitelist(address)` | `bool` | Public whitelist mapping. | No | Inference |
| `isWhitelisted(address _user)` | `bool` | Whether an address is whitelisted. | User view, User Data | UI |
| `contributions(address)` | `uint256` | ETH contributed by an address, displayed as ETH. | User Data | UI |
| `userVestings(address)` | `totalAmount, claimedAmount, startTime, lastClaimTime` | Raw vesting record of an address; the UI uses `totalAmount`. | User view, User Data | UI |
| `vestingConfig()` | `tgePercentage, numberOfIntervals, intervalDuration` | Current vesting schedule. | User view | UI |
| `calculateClaimableAmount(address _user)` | `uint256` | Tokens the user could claim now. | No | Inference |
| `canParticipate(address _user, uint256 _amount)` | `bool canBuy, string reason` | Whether a purchase of `_amount` would be accepted, with a reason. | No | Inference |
| `getDetailedPresaleInfo()` | `price, sold, remaining, min, max, tokenAddress, isPaused, isWhitelistRequired, currentVesting` | Presale state in one call. | Presale Management | UI |
| `getDetailedVestingInfo(address _user)` | `totalAmount, claimedAmount, claimableNow, nextClaimTime, remainingAmount, vestingEndTime` | Vesting position of a user; times are Unix seconds (the UI multiplies by 1000). | User view, User Data | UI |
| `getUserClaimStatus(address _user)` | `bool canClaim, uint256 claimableAmount, uint256 nextClaimIn, string message` | Claim readiness with a message; `nextClaimIn` shown as seconds. | User Data | UI |
| `getPresaleStats()` | `totalParticipants, totalRaised, percentageSold, remainingTokens, isActive, currentPrice` | Aggregate sale statistics. | No | Inference |
| `getWhitelistStatus()` | `bool required, uint256 totalWhitelisted` | Whitelist mode and number of whitelisted addresses. | No | Inference |

### Events

| Event | Description | Used by UI | Basis |
|-------|-------------|-----------|-------|
| `TokensPurchased(address indexed buyer, uint256 amount, uint256 ethAmount)` | A purchase: buyer, token amount, ETH paid. | User Data lists buyers from it | UI |
| `TokensClaimed(address indexed beneficiary, uint256 amount)` | Vested tokens claimed. | No | Inference |
| `PriceUpdated(uint256 newPrice)` | Token price changed. | No | Inference |
| `VestingConfigUpdated(uint256 tgePercentage, uint256 numberOfIntervals, uint256 intervalDuration)` | Vesting schedule changed. | No | Inference |
| `WhitelistRequirementUpdated(bool required)` | Whitelist mode changed. | No | Inference |
| `OwnershipTransferred(address indexed previousOwner, address indexed newOwner)` | Ownership changed (Ownable). | No | ABI |

### Errors

`OwnableInvalidOwner(address owner)`, `OwnableUnauthorizedAccount(address account)`. These names match OpenZeppelin Contracts v5 `Ownable` (inference).

## Token contract (`PlaceholderToken.json`)

Constructor: `constructor(string name, string symbol, uint256 cap, uint256 initialSupply, address initialOwner)`.

| Function | Description | Used by UI | Basis |
|----------|-------------|-----------|-------|
| `name()`, `symbol()`, `decimals()`, `totalSupply()` | Standard ERC-20 metadata and supply. | Token Management | UI |
| `balanceOf(address account)` | Token balance. | Token Management | UI |
| `allowance(address owner, address spender)` | Approved amount. | No | ABI |
| `approve(address spender, uint256 value)` | Sets an allowance for `spender`. | Token Management | UI |
| `transfer(address recipient, uint256 amount)` | Transfers tokens. | No | ABI |
| `transferFrom(address sender, address recipient, uint256 amount)` | Transfers tokens using an allowance. | No | ABI |
| `cap()` | Maximum total supply. | Token Management | UI |
| `mint(address to, uint256 amount)` | Mints new tokens, up to the cap. | Token Management | UI, Inference |
| `burn(uint256 amount)` | Burns the caller's tokens. | Token Management | UI, Inference |
| `pause()`, `unpause()` | Pause and resume the token. There is no `paused()` getter and no `Paused`/`Unpaused` event in the ABI, so what is paused cannot be confirmed. | Token Management | UI, Inference |
| `owner()`, `transferOwnership(address)`, `renounceOwnership()` | Ownable functions. | `owner` and `transferOwnership` in Token Management | UI |

Events: `Transfer`, `Approval`, `OwnershipTransferred`.

Errors: the ERC-20 errors (`ERC20InsufficientBalance`, `ERC20InsufficientAllowance`, `ERC20InvalidSender`, `ERC20InvalidReceiver`, `ERC20InvalidApprover`, `ERC20InvalidSpender`), `ERC20ExceededCap`, `ERC20InvalidCap` and the Ownable errors. These names match OpenZeppelin Contracts v5 `ERC20`, `ERC20Capped` and `Ownable` (inference).

## Selector check against the deployed bytecode (12 Dec 2026)

Method: the function selectors were read from the runtime bytecode of the deployed contracts on Sepolia by looking for the `PUSH4 <selector> EQ` pattern of the Solidity function dispatcher, and compared with the 4-byte selectors computed from the ABI files with ethers v5. Because the extraction is pattern-based, it could in principle include a stray value or miss a selector; here both lists matched one to one.

| Contract | Address | Functions in ABI | Selectors found in bytecode | ABI functions missing from bytecode | Bytecode selectors not in ABI |
|----------|---------|------------------|-----------------------------|-------------------------------------|-------------------------------|
| Presale | `0xdD03C635cda87b1e8B4016142262C5e9B351CdEc` | 32 | 32 | 0 | 0 |
| Token | `0x54dB210F56Afa0dB6c249115d28A7Dfa133f7351` | 17 | 17 | 0 | 0 |

So the external functions of the deployed contracts are exactly the functions in `src/abis`. This check covers function selectors only. It says nothing about events, errors, return types or behaviour, and the contracts' source is not verified on Etherscan.
