// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

// REFERENCE IMPLEMENTATION, NOT THE DEPLOYED SOURCE.
// Written to match the published ABI in src/abis/Presale.json.
// It is not the source of the presale deployed on Sepolia at
// 0xdD03C635cda87b1e8B4016142262C5e9B351CdEc, it has not been compared with
// that contract's bytecode beyond function selectors, and it is unaudited.
// The behaviour is inferred from the ABI and the front end; every assumption
// is listed in the "Reference contracts" section of the repository README.

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {PlaceholderToken} from "./PlaceholderToken.sol";

/// @title SimplePresale
/// @notice Sells a token for ETH at a fixed price. Bought tokens are not sent
/// at purchase time: they vest (a TGE share, then equal parts per interval)
/// and the buyer claims them with claimVestedTokens().
/// @dev The presale must hold enough tokens: the owner transfers (or mints)
/// tokens to this contract's address before selling.
contract SimplePresale is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    struct VestingConfig {
        uint256 tgePercentage; // share released at the first purchase, 0-100
        uint256 numberOfIntervals; // the rest is released in this many equal parts
        uint256 intervalDuration; // seconds between two releases
    }

    struct UserVesting {
        uint256 totalAmount; // tokens bought, in base units
        uint256 claimedAmount; // tokens already claimed
        uint256 startTime; // time of the first purchase; vesting starts here
        uint256 lastClaimTime; // time of the last claim, 0 if never claimed
    }

    PlaceholderToken public token;
    uint256 public tokenPrice; // wei per whole token (1e18 base units)
    uint256 public totalTokensForSale;
    uint256 public soldTokens;
    uint256 public minContribution; // minimum ETH per purchase
    uint256 public maxContribution; // maximum ETH per address, all purchases together
    bool public paused;
    bool public whitelistRequired;

    VestingConfig public vestingConfig;

    mapping(address => bool) public whitelist;
    mapping(address => uint256) public contributions;
    mapping(address => UserVesting) public userVestings;

    // Counters for the view functions. Not in the ABI as getters.
    uint256 private participantCount;
    uint256 private raisedTotal;
    uint256 private whitelistedCount;
    uint256 private claimedTotal;

    event TokensPurchased(address indexed buyer, uint256 amount, uint256 ethAmount);
    event TokensClaimed(address indexed beneficiary, uint256 amount);
    event PriceUpdated(uint256 newPrice);
    event VestingConfigUpdated(uint256 tgePercentage, uint256 numberOfIntervals, uint256 intervalDuration);
    event WhitelistRequirementUpdated(bool required);

    constructor(
        address tokenAddress,
        uint256 _tokenPrice,
        uint256 _totalTokensForSale,
        uint256 _minContribution,
        uint256 _maxContribution,
        uint256 _tgePercentage,
        uint256 _numberOfIntervals,
        uint256 _intervalDuration,
        address initialOwner
    ) Ownable(initialOwner) {
        require(tokenAddress != address(0), "Token is the zero address");
        require(_tokenPrice > 0, "Price must be greater than 0");
        require(_totalTokensForSale > 0, "Nothing to sell");
        require(_maxContribution > 0, "Max contribution must be greater than 0");
        require(_minContribution <= _maxContribution, "Min contribution above max");

        token = PlaceholderToken(tokenAddress);
        tokenPrice = _tokenPrice;
        totalTokensForSale = _totalTokensForSale;
        minContribution = _minContribution;
        maxContribution = _maxContribution;
        whitelistRequired = true;
        _setVestingConfig(_tgePercentage, _numberOfIntervals, _intervalDuration);
    }

    // ---------------------------------------------------------------------
    // Buying and claiming
    // ---------------------------------------------------------------------

    /// @notice Buys tokens with the ETH sent. The tokens are added to the
    /// caller's vesting position and are claimed later.
    function buyTokens() external payable nonReentrant {
        (bool canBuy, string memory reason) = canParticipate(msg.sender, msg.value);
        require(canBuy, reason);

        uint256 amount = _tokensForEth(msg.value);
        UserVesting storage vesting = userVestings[msg.sender];

        if (contributions[msg.sender] == 0) {
            participantCount += 1;
        }
        if (vesting.startTime == 0) {
            vesting.startTime = block.timestamp;
        }
        vesting.totalAmount += amount;
        contributions[msg.sender] += msg.value;
        soldTokens += amount;
        raisedTotal += msg.value;

        emit TokensPurchased(msg.sender, amount, msg.value);
    }

    /// @notice Sends the caller every token that has vested and is not yet claimed.
    function claimVestedTokens() external nonReentrant {
        uint256 amount = calculateClaimableAmount(msg.sender);
        require(amount > 0, "Nothing to claim");

        // Effects first, then the token transfer.
        UserVesting storage vesting = userVestings[msg.sender];
        vesting.claimedAmount += amount;
        vesting.lastClaimTime = block.timestamp;
        claimedTotal += amount;

        IERC20(address(token)).safeTransfer(msg.sender, amount);
        emit TokensClaimed(msg.sender, amount);
    }

    // ---------------------------------------------------------------------
    // Owner functions
    // ---------------------------------------------------------------------

    function addToWhitelist(address[] calldata _addresses) external onlyOwner {
        for (uint256 i = 0; i < _addresses.length; i++) {
            address account = _addresses[i];
            require(account != address(0), "Zero address");
            if (!whitelist[account]) {
                whitelist[account] = true;
                whitelistedCount += 1;
            }
        }
    }

    function removeFromWhitelist(address[] calldata _addresses) external onlyOwner {
        for (uint256 i = 0; i < _addresses.length; i++) {
            address account = _addresses[i];
            if (whitelist[account]) {
                whitelist[account] = false;
                whitelistedCount -= 1;
            }
        }
    }

    function setWhitelistRequired(bool _required) external onlyOwner {
        whitelistRequired = _required;
        emit WhitelistRequirementUpdated(_required);
    }

    /// @notice Pausing stops purchases only. Claims stay open so buyers can
    /// always collect what has vested.
    function setPaused(bool _paused) external onlyOwner {
        paused = _paused;
    }

    /// @param _newPrice New price in wei per whole token.
    function updatePrice(uint256 _newPrice) external onlyOwner {
        require(_newPrice > 0, "Price must be greater than 0");
        tokenPrice = _newPrice;
        emit PriceUpdated(_newPrice);
    }

    /// @notice Changes the vesting schedule for everyone, including buyers
    /// who already bought. Tokens already claimed are never taken back.
    function updateVestingConfig(uint256 _tgePercentage, uint256 _numberOfIntervals, uint256 _intervalDuration)
        external
        onlyOwner
    {
        _setVestingConfig(_tgePercentage, _numberOfIntervals, _intervalDuration);
    }

    /// @notice Sends all ETH held by the presale to the owner.
    function withdrawETH() external onlyOwner nonReentrant {
        uint256 balance = address(this).balance;
        require(balance > 0, "No ETH to withdraw");
        (bool sent,) = payable(owner()).call{value: balance}("");
        require(sent, "ETH transfer failed");
    }

    // ---------------------------------------------------------------------
    // Views
    // ---------------------------------------------------------------------

    function isWhitelisted(address _user) external view returns (bool) {
        return whitelist[_user];
    }

    /// @notice Whether `_user` could buy now with `_amount` wei, and why not.
    /// buyTokens() runs the same checks.
    function canParticipate(address _user, uint256 _amount) public view returns (bool canBuy, string memory reason) {
        if (paused) return (false, "Presale is paused");
        if (whitelistRequired && !whitelist[_user]) return (false, "Address is not whitelisted");
        if (_amount < minContribution) return (false, "Below minimum contribution");
        if (contributions[_user] + _amount > maxContribution) return (false, "Above maximum contribution");

        uint256 amount = _tokensForEth(_amount);
        if (amount == 0) return (false, "Amount too small");
        if (soldTokens + amount > totalTokensForSale) return (false, "Not enough tokens left for sale");

        // The presale must hold every token it has sold and not yet paid out.
        uint256 owed = soldTokens - claimedTotal + amount;
        if (token.balanceOf(address(this)) < owed) return (false, "Presale does not hold enough tokens");

        return (true, "");
    }

    function calculateClaimableAmount(address _user) public view returns (uint256) {
        UserVesting storage vesting = userVestings[_user];
        uint256 vested = _vestedAmount(vesting.totalAmount, vesting.startTime);
        // After a schedule change, vested can be lower than what was claimed.
        if (vested <= vesting.claimedAmount) return 0;
        return vested - vesting.claimedAmount;
    }

    function getDetailedVestingInfo(address _user)
        external
        view
        returns (
            uint256 totalAmount,
            uint256 claimedAmount,
            uint256 claimableNow,
            uint256 nextClaimTime,
            uint256 remainingAmount,
            uint256 vestingEndTime
        )
    {
        UserVesting storage vesting = userVestings[_user];
        totalAmount = vesting.totalAmount;
        claimedAmount = vesting.claimedAmount;
        claimableNow = calculateClaimableAmount(_user);
        nextClaimTime = _nextReleaseTime(vesting.startTime);
        remainingAmount = totalAmount - claimedAmount;
        if (vesting.startTime > 0) {
            vestingEndTime = vesting.startTime + vestingConfig.numberOfIntervals * vestingConfig.intervalDuration;
        }
    }

    function getUserClaimStatus(address _user)
        external
        view
        returns (bool canClaim, uint256 claimableAmount, uint256 nextClaimIn, string memory message)
    {
        UserVesting storage vesting = userVestings[_user];
        claimableAmount = calculateClaimableAmount(_user);
        canClaim = claimableAmount > 0;

        uint256 nextRelease = _nextReleaseTime(vesting.startTime);
        if (nextRelease > block.timestamp) {
            nextClaimIn = nextRelease - block.timestamp;
        }

        if (vesting.totalAmount == 0) {
            message = "No tokens purchased";
        } else if (canClaim) {
            message = "Tokens available to claim";
        } else if (vesting.claimedAmount == vesting.totalAmount) {
            message = "All tokens claimed";
        } else {
            message = "Waiting for the next release";
        }
    }

    function getDetailedPresaleInfo()
        external
        view
        returns (
            uint256 price,
            uint256 sold,
            uint256 remaining,
            uint256 min,
            uint256 max,
            address tokenAddress,
            bool isPaused,
            bool isWhitelistRequired,
            VestingConfig memory currentVesting
        )
    {
        return (
            tokenPrice,
            soldTokens,
            totalTokensForSale - soldTokens,
            minContribution,
            maxContribution,
            address(token),
            paused,
            whitelistRequired,
            vestingConfig
        );
    }

    function getPresaleStats()
        external
        view
        returns (
            uint256 totalParticipants,
            uint256 totalRaised,
            uint256 percentageSold,
            uint256 remainingTokens,
            bool isActive,
            uint256 currentPrice
        )
    {
        totalParticipants = participantCount;
        totalRaised = raisedTotal; // all ETH received, withdrawals not subtracted
        remainingTokens = totalTokensForSale - soldTokens;
        percentageSold = (soldTokens * 100) / totalTokensForSale; // whole percent, rounded down
        isActive = !paused && remainingTokens > 0;
        currentPrice = tokenPrice;
    }

    function getWhitelistStatus() external view returns (bool required, uint256 totalWhitelisted) {
        return (whitelistRequired, whitelistedCount);
    }

    // ---------------------------------------------------------------------
    // Internal helpers
    // ---------------------------------------------------------------------

    function _setVestingConfig(uint256 _tgePercentage, uint256 _numberOfIntervals, uint256 _intervalDuration) internal {
        require(_tgePercentage <= 100, "TGE percentage above 100");
        require(_numberOfIntervals > 0, "Intervals must be greater than 0");
        require(_intervalDuration > 0, "Interval duration must be greater than 0");
        vestingConfig = VestingConfig({
            tgePercentage: _tgePercentage, numberOfIntervals: _numberOfIntervals, intervalDuration: _intervalDuration
        });
        emit VestingConfigUpdated(_tgePercentage, _numberOfIntervals, _intervalDuration);
    }

    // Token base units for `ethAmount` wei. tokenPrice is wei per 1e18 units.
    function _tokensForEth(uint256 ethAmount) internal view returns (uint256) {
        return (ethAmount * 1e18) / tokenPrice;
    }

    // Tokens vested out of `total` for a position that started at `startTime`:
    // the TGE share at once, then the rest in equal parts per full interval.
    function _vestedAmount(uint256 total, uint256 startTime) internal view returns (uint256) {
        if (startTime == 0 || total == 0) return 0;

        uint256 elapsedIntervals = (block.timestamp - startTime) / vestingConfig.intervalDuration;
        if (elapsedIntervals >= vestingConfig.numberOfIntervals) return total;

        uint256 tgeAmount = (total * vestingConfig.tgePercentage) / 100;
        return tgeAmount + ((total - tgeAmount) * elapsedIntervals) / vestingConfig.numberOfIntervals;
    }

    // Time of the next interval release, or 0 if not started or fully vested.
    function _nextReleaseTime(uint256 startTime) internal view returns (uint256) {
        if (startTime == 0) return 0;
        uint256 elapsedIntervals = (block.timestamp - startTime) / vestingConfig.intervalDuration;
        if (elapsedIntervals >= vestingConfig.numberOfIntervals) return 0;
        return startTime + (elapsedIntervals + 1) * vestingConfig.intervalDuration;
    }
}
