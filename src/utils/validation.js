import { ethers } from 'ethers';

const parseEthOrNull = (value) => {
  try {
    return ethers.utils.parseEther(String(value).trim());
  } catch (error) {
    return null;
  }
};

// Checks an ETH amount typed by the user against the presale limits
// (all values are decimal ETH strings). Returns an error message or null.
// A max of '0' is treated as "no maximum".
export const validateContribution = (amount, minContribution, maxContribution) => {
  if (amount === undefined || amount === null || String(amount).trim() === '') {
    return 'Enter an ETH amount';
  }
  const value = parseEthOrNull(amount);
  if (value === null) {
    return 'Enter a valid ETH amount (max 18 decimals)';
  }
  if (value.lte(0)) {
    return 'Amount must be greater than 0';
  }
  const min = parseEthOrNull(minContribution);
  if (min !== null && value.lt(min)) {
    return `Amount is below the minimum contribution of ${minContribution} ETH`;
  }
  const max = parseEthOrNull(maxContribution);
  if (max !== null && max.gt(0) && value.gt(max)) {
    return `Amount is above the maximum contribution of ${maxContribution} ETH`;
  }
  return null;
};

const isNonNegativeInteger = (value) => /^\d+$/.test(String(value).trim());

// Checks the three vesting inputs of the admin form. Returns an error
// message or null.
export const validateVestingConfig = (tgePercentage, numberOfIntervals, intervalDuration) => {
  if (![tgePercentage, numberOfIntervals, intervalDuration].every(isNonNegativeInteger)) {
    return 'All vesting fields must be whole numbers';
  }
  if (Number(tgePercentage) > 100) {
    return 'TGE percentage cannot be more than 100';
  }
  return null;
};
