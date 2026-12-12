# ERC-20 Token Presale DApp (front end)

A React single-page app for an ERC-20 token presale. It connects to a browser wallet, reads presale state from a deployed presale contract, lets users buy tokens with ETH and claim vested tokens, and gives the contract owner an admin view for the presale and token contracts.

This repository contains the **front end and the contract ABIs only**. The Solidity source of the presale and token contracts is not part of this repository. See [docs/CONTRACT_INTERFACE.md](docs/CONTRACT_INTERFACE.md) for the contract functions as described by the ABIs.

## Features

What the UI does, as implemented in `src/`:

**Everyone**
- Connect an injected browser wallet (`window.ethereum`, e.g. MetaMask). No other wallet connectors are included.
- If `REACT_APP_CHAIN_ID` is set, refuse to connect when the wallet is on a different chain.
- The connected account is compared with the presale contract's `owner()`. The owner sees the admin view; every other account sees the user view.

**User view** (`src/components/UserInterface.jsx`)
- Shows token price, total tokens for sale, tokens sold, remaining tokens, min/max contribution and the vesting settings (TGE percentage, number of intervals, interval duration). Refreshed every 15 seconds.
- Private/public mode: if the contract requires a whitelist and the account is not whitelisted, a "Not Whitelisted" message is shown instead of the purchase form.
- Buy tokens with ETH, with an estimated token amount (ETH amount / token price). Before sending, the app checks the whitelist (when required), the min/max contribution and the wallet's ETH balance.
- Shows the account's vesting position (total, claimed, claimable now, remaining, next claim time, vesting end) and a button to claim vested tokens when something is claimable. Refreshed every second.

**Admin view** (`src/components/AdminInterface.jsx` and `src/components/admin/`)
- Token Management: shows name, symbol, total supply, cap, owner and decimals; mint, burn, pause, unpause, transfer ownership (with a confirmation prompt), approve an allowance, check a balance.
- Presale Management: shows the presale state; add one address at a time to the whitelist; update the vesting configuration; update the token price; switch between whitelist-required (private) and open (public) mode; pause/resume the presale.
- User Data: look up one address (whitelist status, contribution, vesting and claim status), or list every address that appears in `TokensPurchased` events.

## Tech stack

- React 18, built with Create React App (`react-scripts` 5)
- ethers.js v5 for all contract calls (through the wallet's provider)
- CSS modules for styling
- Jest and React Testing Library (via `react-scripts test`)
- `vercel.json` for static hosting of the `build/` folder on Vercel

`package.json` also lists `@mui/material`, `@emotion/*`, `web3`, `react-router-dom` and `dotenv`, but the source code does not import them.

## Contracts

The app uses these addresses unless overridden by environment variables (`src/config.js`):

| Contract | Address |
|----------|---------|
| Presale | `0xdD03C635cda87b1e8B4016142262C5e9B351CdEc` |
| ERC-20 token (ABI file `PlaceholderToken.json`) | `0x54dB210F56Afa0dB6c249115d28A7Dfa133f7351` |

Network: Sepolia testnet (chain id 11155111). Both addresses are deployed contracts on Sepolia, checked on Etherscan on 12 Dec 2026. Their source code is not verified on Etherscan. Their last on-chain activity was in February 2025. The function selectors in their bytecode match the ABIs in `src/abis` one to one (see [docs/CONTRACT_INTERFACE.md](docs/CONTRACT_INTERFACE.md#selector-check-against-the-deployed-bytecode-12-dec-2026)). They are testnet contracts with no real value; the app has no mainnet configuration.

The ABIs name the presale contract `SimplePresale` (from the `internalType` of its vesting struct).

## Setup

Requirements: Node.js and npm, and a browser with an injected wallet (e.g. MetaMask) for using the app.

```bash
git clone https://github.com/Alhanafy01/ERC20TokenPresaleDapp.git
cd ERC20TokenPresaleDapp
npm ci
cp .env.example .env   # optional, see below
npm start              # development server on http://localhost:3000
```

Other scripts:

```bash
npm run build                # production build into build/
npm test -- --watchAll=false # run the tests once
```

### Environment variables

All variables are optional and are read at build time. `react-scripts` puts `REACT_APP_*` values into the public JavaScript bundle, so do not put secrets in them.

| Variable | Used for | Default |
|----------|----------|---------|
| `REACT_APP_PRESALE_CONTRACT_ADDRESS` | Presale contract address | `0xdD03…CdEc` |
| `REACT_APP_PLACEHOLDER_TOKEN_ADDRESS` | Token contract address | `0x54dB…7351` |
| `REACT_APP_CHAIN_ID` | Chain id the wallet must be on; no check if empty | none |
| `REACT_APP_INFURA_API_URL` | Not read by the current code | none |

Invalid addresses or a non-numeric chain id make the app fail at startup with an error naming the variable.

## How it works

### Purchase flow

1. **Connect.** "Connect Wallet" calls `eth_requestAccounts`, checks the chain id if one is configured, creates ethers contract objects with the wallet's signer and calls `presale.owner()` to choose between the user and admin views.
2. **Read state.** The user view calls `whitelistRequired()`, `isWhitelisted(account)`, `tokenPrice()`, `userVestings(account)`, `minContribution()`, `maxContribution()`, `totalTokensForSale()`, `soldTokens()` and `vestingConfig()`, and `getDetailedVestingInfo(account)` for the vesting panel. Remaining tokens are computed in the UI as `totalTokensForSale - soldTokens`. Values are formatted with `formatEther`, i.e. assuming 18 decimals.
3. **Buy.** The user enters an ETH amount. After the client-side checks listed above, the app calls `buyTokens()` with that amount as `msg.value` and waits for the transaction to be mined. The token amount and any vesting are determined by the contract.
4. **Claim.** When `getDetailedVestingInfo(account).claimableNow` is greater than zero, the claim button calls `claimVestedTokens()`.

### Admin flow

1. The admin view is shown only when the connected account equals `presale.owner()`. The contracts themselves decide whether a call is allowed; the UI check only decides what is displayed.
2. **Presale Management** loads `getDetailedPresaleInfo()` and calls:
   - `addToWhitelist([address])`
   - `updateVestingConfig(tgePercentage, numberOfIntervals, intervalDuration)` (inputs must be whole numbers, TGE at most 100)
   - `updatePrice(parseEther(price))`
   - `setWhitelistRequired(bool)`
   - `setPaused(bool)`
3. **Token Management** loads `name()`, `symbol()`, `totalSupply()`, `cap()`, `owner()`, `decimals()` on the token contract and calls `mint(to, amount)`, `burn(amount)`, `pause()`, `unpause()`, `transferOwnership(newOwner)`, `approve(spender, amount)` and `balanceOf(address)`.
4. **User Data** calls `isWhitelisted`, `userVestings`, `contributions`, `getDetailedVestingInfo` and `getUserClaimStatus` for an address, and `queryFilter(TokensPurchased)` to list buyers.

## Tests

`npm test -- --watchAll=false` runs without a wallet or network:

- `src/__tests__/config.test.js`: environment variable loading, defaults, address/chain id validation, chain check.
- `src/__tests__/validation.test.js`: contribution amount checks and vesting form checks.
- `src/__tests__/components.test.js`: the app's disconnected state, and the user view's public / private (whitelisted and not whitelisted) states, rendered against an in-memory stand-in for the presale contract.

## Known limitations

- The Solidity source code is not in this repository, only the ABIs.
- Only injected wallets (`window.ethereum`) are supported. There is no read-only mode: nothing is shown until a wallet is connected.
- The admin view is chosen by the presale contract's owner. The Token Management tab is shown to that account even if it does not own the token contract.
- The token ABI has `pause()` and `unpause()` but no `paused()` getter, so the UI cannot show whether the token is paused.
- These ABI functions have no UI: `withdrawETH`, `removeFromWhitelist`, `getPresaleStats`, `getWhitelistStatus`, `canParticipate`, `calculateClaimableAmount`, and `renounceOwnership`/`transferOwnership` on the presale contract.
- The whitelist form adds one address per transaction, although the contract function accepts an array.
- "Fetch All Users" queries `TokensPurchased` logs from block 0, which some RPC providers reject for large block ranges.
- The vesting panel polls the contract every second.
- Amounts are formatted as 18-decimal values without reading the token's `decimals()` in the user view.
- Errors are shown with `alert()` and many values are logged to the browser console.
- `config-overrides.js` (webpack polyfills) is not used because the scripts call `react-scripts` directly, and `webpack.config.js` is empty.

## License

MIT, see [LICENSE](LICENSE).
