import { ethers } from 'ethers';

// Addresses the app has always used. They are used when the matching
// REACT_APP_* variable is not set at build time.
export const DEFAULT_PRESALE_ADDRESS = '0xdD03C635cda87b1e8B4016142262C5e9B351CdEc';
export const DEFAULT_TOKEN_ADDRESS = '0x54dB210F56Afa0dB6c249115d28A7Dfa133f7351';

const readAddress = (value, fallback, name) => {
  const address = value && value.trim() ? value.trim() : fallback;
  if (!ethers.utils.isAddress(address)) {
    throw new Error(`${name} is not a valid address: ${address}`);
  }
  return ethers.utils.getAddress(address);
};

const readChainId = (value) => {
  if (!value || !value.trim()) return null;
  const chainId = Number(value.trim());
  if (!Number.isInteger(chainId) || chainId <= 0) {
    throw new Error(`REACT_APP_CHAIN_ID is not a positive integer: ${value}`);
  }
  return chainId;
};

// The variables this app reads. react-scripts substitutes them at build
// time, so their values are public in the built JavaScript.
const buildTimeEnv = () => ({
  REACT_APP_PRESALE_CONTRACT_ADDRESS: process.env.REACT_APP_PRESALE_CONTRACT_ADDRESS,
  REACT_APP_PLACEHOLDER_TOKEN_ADDRESS: process.env.REACT_APP_PLACEHOLDER_TOKEN_ADDRESS,
  REACT_APP_CHAIN_ID: process.env.REACT_APP_CHAIN_ID
});

export const loadConfig = (env = buildTimeEnv()) => ({
  presaleAddress: readAddress(
    env.REACT_APP_PRESALE_CONTRACT_ADDRESS,
    DEFAULT_PRESALE_ADDRESS,
    'REACT_APP_PRESALE_CONTRACT_ADDRESS'
  ),
  tokenAddress: readAddress(
    env.REACT_APP_PLACEHOLDER_TOKEN_ADDRESS,
    DEFAULT_TOKEN_ADDRESS,
    'REACT_APP_PLACEHOLDER_TOKEN_ADDRESS'
  ),
  // Optional. When set, the app refuses to connect on any other chain.
  chainId: readChainId(env.REACT_APP_CHAIN_ID)
});

// Returns true when no chain is configured or the connected chain matches it.
export const isExpectedChain = (connectedChainId, expectedChainId) =>
  expectedChainId === null || Number(connectedChainId) === expectedChainId;
