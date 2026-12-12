import { validateContribution, validateVestingConfig } from '../utils/validation';

describe('validateContribution', () => {
  it('accepts an amount inside the limits, including the bounds', () => {
    expect(validateContribution('0.5', '0.1', '1')).toBeNull();
    expect(validateContribution('0.1', '0.1', '1')).toBeNull();
    expect(validateContribution('1', '0.1', '1')).toBeNull();
  });

  it('rejects empty, malformed and non-positive amounts', () => {
    expect(validateContribution('', '0', '1')).toMatch(/Enter an ETH amount/);
    expect(validateContribution('abc', '0', '1')).toMatch(/valid ETH amount/);
    expect(validateContribution('0.0000000000000000001', '0', '1')).toMatch(/valid ETH amount/);
    expect(validateContribution('0', '0', '1')).toMatch(/greater than 0/);
  });

  it('rejects amounts outside the min and max contribution', () => {
    expect(validateContribution('0.05', '0.1', '1')).toMatch(/below the minimum/);
    expect(validateContribution('1.000000000000000001', '0.1', '1')).toMatch(/above the maximum/);
  });

  it('does not apply a maximum when the max contribution is 0', () => {
    expect(validateContribution('100', '0.1', '0')).toBeNull();
  });
});

describe('validateVestingConfig', () => {
  it('accepts whole numbers with TGE percentage up to 100', () => {
    expect(validateVestingConfig('20', '4', '2592000')).toBeNull();
    expect(validateVestingConfig('100', '0', '0')).toBeNull();
  });

  it('rejects empty, decimal or negative values', () => {
    expect(validateVestingConfig('', '4', '60')).toMatch(/whole numbers/);
    expect(validateVestingConfig('10.5', '4', '60')).toMatch(/whole numbers/);
    expect(validateVestingConfig('10', '-1', '60')).toMatch(/whole numbers/);
  });

  it('rejects a TGE percentage above 100', () => {
    expect(validateVestingConfig('101', '4', '60')).toMatch(/more than 100/);
  });
});
