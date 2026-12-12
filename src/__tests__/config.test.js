import {
  loadConfig,
  isExpectedChain,
  DEFAULT_PRESALE_ADDRESS,
  DEFAULT_TOKEN_ADDRESS
} from '../config';

describe('loadConfig', () => {
  it('falls back to the built-in addresses when no variables are set', () => {
    expect(loadConfig({})).toEqual({
      presaleAddress: DEFAULT_PRESALE_ADDRESS,
      tokenAddress: DEFAULT_TOKEN_ADDRESS,
      chainId: null
    });
  });

  it('reads addresses and chain id from REACT_APP_* variables', () => {
    const config = loadConfig({
      REACT_APP_PRESALE_CONTRACT_ADDRESS: ' 0x9639ea29d719beef831bb19535ec757983e06468 ',
      REACT_APP_PLACEHOLDER_TOKEN_ADDRESS: '0x58f54fbf530ef932d9eacdc5fc1facc78d505390',
      REACT_APP_CHAIN_ID: '11155111'
    });
    // Addresses are trimmed and returned in checksum form.
    expect(config.presaleAddress).toBe('0x9639Ea29d719Beef831Bb19535eC757983E06468');
    expect(config.tokenAddress).toBe('0x58F54fBf530ef932d9eaCDC5fc1FACC78D505390');
    expect(config.chainId).toBe(11155111);
  });

  it('rejects an invalid contract address', () => {
    expect(() => loadConfig({ REACT_APP_PRESALE_CONTRACT_ADDRESS: '0x1234' }))
      .toThrow(/REACT_APP_PRESALE_CONTRACT_ADDRESS/);
  });

  it('rejects a chain id that is not a positive integer', () => {
    expect(() => loadConfig({ REACT_APP_CHAIN_ID: 'sepolia' })).toThrow(/REACT_APP_CHAIN_ID/);
    expect(() => loadConfig({ REACT_APP_CHAIN_ID: '-1' })).toThrow(/REACT_APP_CHAIN_ID/);
  });
});

describe('isExpectedChain', () => {
  it('accepts any chain when no chain is configured', () => {
    expect(isExpectedChain(1, null)).toBe(true);
  });

  it('compares the connected chain with the configured one', () => {
    expect(isExpectedChain(11155111, 11155111)).toBe(true);
    expect(isExpectedChain(1, 11155111)).toBe(false);
  });
});
