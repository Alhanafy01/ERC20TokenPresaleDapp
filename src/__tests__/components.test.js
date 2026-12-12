import React from 'react';
import { render, screen } from '@testing-library/react';
import { ethers } from 'ethers';
import App from '../App';
import UserInterface from '../components/UserInterface';

const { parseEther } = ethers.utils;
const { BigNumber } = ethers;

// In-memory stand-in for the presale contract: returns fixed on-chain
// values so the component's own rendering logic can be exercised.
const presaleReturning = ({ whitelistRequired, whitelisted }) => {
  const views = {
    isWhitelisted: async () => whitelisted,
    tokenPrice: async () => parseEther('0.001'),
    userVestings: async () => ({ totalAmount: BigNumber.from(0) }),
    minContribution: async () => parseEther('0.01'),
    maxContribution: async () => parseEther('1'),
    totalTokensForSale: async () => parseEther('1000000'),
    soldTokens: async () => parseEther('250000'),
    vestingConfig: async () => ({
      tgePercentage: BigNumber.from(20),
      numberOfIntervals: BigNumber.from(4),
      intervalDuration: BigNumber.from(2592000)
    }),
    getDetailedVestingInfo: async () => ({
      totalAmount: BigNumber.from(0),
      claimedAmount: BigNumber.from(0),
      claimableNow: BigNumber.from(0),
      nextClaimTime: BigNumber.from(0),
      remainingAmount: BigNumber.from(0),
      vestingEndTime: BigNumber.from(0)
    })
  };
  return {
    address: '0x0000000000000000000000000000000000000001',
    whitelistRequired: async () => whitelistRequired,
    callStatic: views
  };
};

const ACCOUNT = '0x00000000000000000000000000000000000000aa';

const renderUser = (state) =>
  render(
    <UserInterface
      contracts={{ presale: presaleReturning(state), token: null }}
      account={ACCOUNT}
      setLoading={() => {}}
    />
  );

beforeEach(() => {
  jest.spyOn(console, 'log').mockImplementation(() => {});
});

afterEach(() => {
  jest.restoreAllMocks();
});

describe('App without a wallet', () => {
  it('shows only the connect button and no user or admin panel', () => {
    delete window.ethereum;
    render(<App />);
    expect(screen.getByRole('button', { name: 'Connect Wallet' })).toBeTruthy();
    expect(screen.queryByText('Presale Information')).toBeNull();
    expect(screen.queryByText('Token Management')).toBeNull();
  });
});

describe('UserInterface', () => {
  it('shows presale figures formatted from wei in a public presale', async () => {
    renderUser({ whitelistRequired: false, whitelisted: false });
    expect(await screen.findByText('750000.0')).toBeTruthy(); // remaining = total - sold
    expect(screen.getByText('0.001 ETH')).toBeTruthy();
    expect(screen.getByText('20%')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Purchase Tokens' })).toBeTruthy();
  });

  it('shows the purchase form to a whitelisted user in a private presale', async () => {
    renderUser({ whitelistRequired: true, whitelisted: true });
    expect(await screen.findByText('750000.0')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Purchase Tokens' })).toBeTruthy();
  });

  it('blocks a non-whitelisted user in a private presale', async () => {
    renderUser({ whitelistRequired: true, whitelisted: false });
    expect(await screen.findByText('Not Whitelisted')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Purchase Tokens' })).toBeNull();
  });
});
