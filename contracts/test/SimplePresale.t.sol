// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {PlaceholderToken} from "../src/PlaceholderToken.sol";
import {SimplePresale} from "../src/SimplePresale.sol";

// Owner contract that tries to call withdrawETH again when it receives ETH,
// and records why the nested call failed.
contract ReenteringOwner {
    SimplePresale public presale;
    bytes public nestedError;

    function setPresale(SimplePresale _presale) external {
        presale = _presale;
    }

    function withdraw() external {
        presale.withdrawETH();
    }

    receive() external payable {
        try presale.withdrawETH() {}
        catch (bytes memory reason) {
            nestedError = reason;
        }
    }
}

contract SimplePresaleTest is Test {
    PlaceholderToken internal token;
    SimplePresale internal presale;

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant PRICE = 0.001 ether; // wei per whole token
    uint256 internal constant FOR_SALE = 100_000e18;
    uint256 internal constant MIN = 0.01 ether;
    uint256 internal constant MAX = 10 ether;
    uint256 internal constant TGE = 20; // percent
    uint256 internal constant INTERVALS = 4;
    uint256 internal constant DURATION = 30 days;

    event TokensPurchased(address indexed buyer, uint256 amount, uint256 ethAmount);
    event TokensClaimed(address indexed beneficiary, uint256 amount);
    event PriceUpdated(uint256 newPrice);
    event VestingConfigUpdated(uint256 tgePercentage, uint256 numberOfIntervals, uint256 intervalDuration);
    event WhitelistRequirementUpdated(bool required);

    function setUp() public {
        token = new PlaceholderToken("Placeholder", "PLH", 1_000_000e18, 0, owner);
        presale = new SimplePresale(address(token), PRICE, FOR_SALE, MIN, MAX, TGE, INTERVALS, DURATION, owner);

        // Fund the presale with exactly the tokens for sale.
        vm.prank(owner);
        token.mint(address(presale), FOR_SALE);

        vm.deal(alice, 100 ether);
        vm.deal(bob, 100 ether);
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    function _whitelist(address account) internal {
        address[] memory list = new address[](1);
        list[0] = account;
        vm.prank(owner);
        presale.addToWhitelist(list);
    }

    function _buy(address buyer, uint256 ethAmount) internal {
        vm.prank(buyer);
        presale.buyTokens{value: ethAmount}();
    }

    // ------------------------------------------------------------------
    // Deployment
    // ------------------------------------------------------------------

    function test_Constructor() public view {
        assertEq(address(presale.token()), address(token));
        assertEq(presale.tokenPrice(), PRICE);
        assertEq(presale.totalTokensForSale(), FOR_SALE);
        assertEq(presale.minContribution(), MIN);
        assertEq(presale.maxContribution(), MAX);
        assertEq(presale.owner(), owner);
        assertTrue(presale.whitelistRequired());
        assertFalse(presale.paused());

        (uint256 tge, uint256 intervals, uint256 duration) = presale.vestingConfig();
        assertEq(tge, TGE);
        assertEq(intervals, INTERVALS);
        assertEq(duration, DURATION);
    }

    function test_RevertWhen_ConstructorArgumentsInvalid() public {
        vm.expectRevert("Token is the zero address");
        new SimplePresale(address(0), PRICE, FOR_SALE, MIN, MAX, TGE, INTERVALS, DURATION, owner);

        vm.expectRevert("Price must be greater than 0");
        new SimplePresale(address(token), 0, FOR_SALE, MIN, MAX, TGE, INTERVALS, DURATION, owner);

        vm.expectRevert("Min contribution above max");
        new SimplePresale(address(token), PRICE, FOR_SALE, MAX + 1, MAX, TGE, INTERVALS, DURATION, owner);

        vm.expectRevert("TGE percentage above 100");
        new SimplePresale(address(token), PRICE, FOR_SALE, MIN, MAX, 101, INTERVALS, DURATION, owner);

        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableInvalidOwner.selector, address(0)));
        new SimplePresale(address(token), PRICE, FOR_SALE, MIN, MAX, TGE, INTERVALS, DURATION, address(0));
    }

    // ------------------------------------------------------------------
    // Whitelist and purchases
    // ------------------------------------------------------------------

    function test_WhitelistedUserCanBuy() public {
        _whitelist(alice);

        vm.expectEmit(true, false, false, true, address(presale));
        emit TokensPurchased(alice, 1000e18, 1 ether);
        _buy(alice, 1 ether);

        assertEq(presale.soldTokens(), 1000e18);
        assertEq(presale.contributions(alice), 1 ether);
        assertEq(address(presale).balance, 1 ether);

        (uint256 total, uint256 claimed, uint256 start, uint256 lastClaim) = presale.userVestings(alice);
        assertEq(total, 1000e18);
        assertEq(claimed, 0);
        assertEq(start, block.timestamp);
        assertEq(lastClaim, 0);

        // Tokens stay in the presale until they are claimed.
        assertEq(token.balanceOf(alice), 0);
    }

    function test_RevertWhen_NotWhitelisted() public {
        (bool canBuy, string memory reason) = presale.canParticipate(alice, 1 ether);
        assertFalse(canBuy);
        assertEq(reason, "Address is not whitelisted");

        vm.expectRevert("Address is not whitelisted");
        _buy(alice, 1 ether);
    }

    function test_PublicSaleAllowsAnyone() public {
        vm.expectEmit(false, false, false, true, address(presale));
        emit WhitelistRequirementUpdated(false);
        vm.prank(owner);
        presale.setWhitelistRequired(false);

        _buy(bob, 2 ether);
        assertEq(presale.soldTokens(), 2000e18);
    }

    function test_RemoveFromWhitelist() public {
        _whitelist(alice);
        _whitelist(alice); // adding twice counts once
        _whitelist(bob);
        (bool required, uint256 count) = presale.getWhitelistStatus();
        assertTrue(required);
        assertEq(count, 2);

        address[] memory list = new address[](1);
        list[0] = alice;
        vm.prank(owner);
        presale.removeFromWhitelist(list);

        assertFalse(presale.isWhitelisted(alice));
        assertTrue(presale.whitelist(bob));
        (, count) = presale.getWhitelistStatus();
        assertEq(count, 1);

        vm.expectRevert("Address is not whitelisted");
        _buy(alice, 1 ether);
    }

    function test_RevertWhen_WhitelistingZeroAddress() public {
        address[] memory list = new address[](1);
        vm.prank(owner);
        vm.expectRevert("Zero address");
        presale.addToWhitelist(list);
    }

    // ------------------------------------------------------------------
    // Limits
    // ------------------------------------------------------------------

    function test_RevertWhen_BelowMinContribution() public {
        _whitelist(alice);
        vm.expectRevert("Below minimum contribution");
        _buy(alice, MIN - 1);
    }

    function test_RevertWhen_MaxContributionExceededOverSeveralPurchases() public {
        _whitelist(alice);
        _buy(alice, 6 ether);
        vm.expectRevert("Above maximum contribution");
        _buy(alice, 5 ether);

        _buy(alice, 4 ether); // exactly up to the max is fine
        assertEq(presale.contributions(alice), MAX);
    }

    function test_RevertWhen_NotEnoughTokensLeftForSale() public {
        // 10 tokens for sale, 0.01 ETH buys 10 tokens.
        SimplePresale small = new SimplePresale(address(token), PRICE, 10e18, MIN, MAX, TGE, INTERVALS, DURATION, owner);
        vm.startPrank(owner);
        token.mint(address(small), 10e18);
        small.setWhitelistRequired(false);
        vm.stopPrank();

        vm.prank(alice);
        small.buyTokens{value: 0.01 ether}();
        assertEq(small.soldTokens(), 10e18);

        vm.prank(bob);
        vm.expectRevert("Not enough tokens left for sale");
        small.buyTokens{value: 0.01 ether}();
    }

    function test_RevertWhen_PresaleNotFunded() public {
        SimplePresale unfunded =
            new SimplePresale(address(token), PRICE, FOR_SALE, MIN, MAX, TGE, INTERVALS, DURATION, owner);
        vm.prank(owner);
        unfunded.setWhitelistRequired(false);

        vm.prank(alice);
        vm.expectRevert("Presale does not hold enough tokens");
        unfunded.buyTokens{value: 1 ether}();
    }

    function test_RevertWhen_EthSentDirectly() public {
        vm.prank(alice);
        (bool sent,) = address(presale).call{value: 1 ether}("");
        assertFalse(sent);
    }

    // ------------------------------------------------------------------
    // Price
    // ------------------------------------------------------------------

    function test_UpdatePrice() public {
        vm.expectEmit(false, false, false, true, address(presale));
        emit PriceUpdated(0.002 ether);
        vm.prank(owner);
        presale.updatePrice(0.002 ether);
        assertEq(presale.tokenPrice(), 0.002 ether);

        _whitelist(alice);
        _buy(alice, 1 ether);
        assertEq(presale.soldTokens(), 500e18);
    }

    function test_RevertWhen_PriceIsZero() public {
        vm.prank(owner);
        vm.expectRevert("Price must be greater than 0");
        presale.updatePrice(0);
    }

    // ------------------------------------------------------------------
    // Pause
    // ------------------------------------------------------------------

    function test_PauseStopsPurchasesButNotClaims() public {
        _whitelist(alice);
        _buy(alice, 1 ether);

        vm.prank(owner);
        presale.setPaused(true);
        assertTrue(presale.paused());

        vm.expectRevert("Presale is paused");
        _buy(alice, 1 ether);

        // The TGE share can still be claimed while the sale is paused.
        vm.prank(alice);
        presale.claimVestedTokens();
        assertEq(token.balanceOf(alice), 200e18);

        vm.prank(owner);
        presale.setPaused(false);
        _buy(alice, 1 ether);
        assertEq(presale.soldTokens(), 2000e18);
    }

    // ------------------------------------------------------------------
    // Vesting and claims
    // ------------------------------------------------------------------

    function test_VestingScheduleAndClaims() public {
        _whitelist(alice);
        uint256 start = block.timestamp;
        _buy(alice, 1 ether); // 1000 tokens: 200 at TGE, then 200 per 30 days

        (uint256 total, uint256 claimed, uint256 claimable, uint256 nextClaimTime, uint256 remaining, uint256 endTime) =
            presale.getDetailedVestingInfo(alice);
        assertEq(total, 1000e18);
        assertEq(claimed, 0);
        assertEq(claimable, 200e18);
        assertEq(nextClaimTime, start + DURATION);
        assertEq(remaining, 1000e18);
        assertEq(endTime, start + INTERVALS * DURATION);

        vm.expectEmit(true, false, false, true, address(presale));
        emit TokensClaimed(alice, 200e18);
        vm.prank(alice);
        presale.claimVestedTokens();
        assertEq(token.balanceOf(alice), 200e18);

        // Nothing more until the first interval has passed.
        vm.warp(start + DURATION - 1);
        assertEq(presale.calculateClaimableAmount(alice), 0);
        vm.prank(alice);
        vm.expectRevert("Nothing to claim");
        presale.claimVestedTokens();

        vm.warp(start + DURATION);
        assertEq(presale.calculateClaimableAmount(alice), 200e18);

        // Skip two intervals and claim both at once.
        vm.warp(start + 3 * DURATION);
        vm.prank(alice);
        presale.claimVestedTokens();
        assertEq(token.balanceOf(alice), 800e18);

        vm.warp(start + 4 * DURATION);
        vm.prank(alice);
        presale.claimVestedTokens();
        assertEq(token.balanceOf(alice), 1000e18);

        (, claimed, claimable, nextClaimTime, remaining,) = presale.getDetailedVestingInfo(alice);
        assertEq(claimed, 1000e18);
        assertEq(claimable, 0);
        assertEq(nextClaimTime, 0);
        assertEq(remaining, 0);

        (,,, uint256 lastClaim) = presale.userVestings(alice);
        assertEq(lastClaim, block.timestamp);
    }

    function test_UserClaimStatus() public {
        (bool canClaim, uint256 amount, uint256 nextIn, string memory message) = presale.getUserClaimStatus(alice);
        assertFalse(canClaim);
        assertEq(amount, 0);
        assertEq(nextIn, 0);
        assertEq(message, "No tokens purchased");

        _whitelist(alice);
        _buy(alice, 1 ether);
        (canClaim, amount, nextIn, message) = presale.getUserClaimStatus(alice);
        assertTrue(canClaim);
        assertEq(amount, 200e18);
        assertEq(nextIn, DURATION);
        assertEq(message, "Tokens available to claim");

        vm.prank(alice);
        presale.claimVestedTokens();
        vm.warp(block.timestamp + 10 days);
        (canClaim,, nextIn, message) = presale.getUserClaimStatus(alice);
        assertFalse(canClaim);
        assertEq(nextIn, DURATION - 10 days);
        assertEq(message, "Waiting for the next release");

        vm.warp(block.timestamp + INTERVALS * DURATION);
        vm.prank(alice);
        presale.claimVestedTokens();
        (,,, message) = presale.getUserClaimStatus(alice);
        assertEq(message, "All tokens claimed");
    }

    function test_UpdateVestingConfig() public {
        vm.expectEmit(false, false, false, true, address(presale));
        emit VestingConfigUpdated(50, 2, 7 days);
        vm.prank(owner);
        presale.updateVestingConfig(50, 2, 7 days);

        (uint256 tge, uint256 intervals, uint256 duration) = presale.vestingConfig();
        assertEq(tge, 50);
        assertEq(intervals, 2);
        assertEq(duration, 7 days);
    }

    function test_RevertWhen_VestingConfigInvalid() public {
        vm.startPrank(owner);
        vm.expectRevert("TGE percentage above 100");
        presale.updateVestingConfig(101, 2, 7 days);
        vm.expectRevert("Intervals must be greater than 0");
        presale.updateVestingConfig(10, 0, 7 days);
        vm.expectRevert("Interval duration must be greater than 0");
        presale.updateVestingConfig(10, 2, 0);
        vm.stopPrank();
    }

    function test_LowerScheduleAfterClaimDoesNotUnderflow() public {
        _whitelist(alice);
        _buy(alice, 1 ether);
        vm.prank(alice);
        presale.claimVestedTokens(); // 20% claimed

        vm.prank(owner);
        presale.updateVestingConfig(0, 4, DURATION);
        assertEq(presale.calculateClaimableAmount(alice), 0);

        vm.warp(block.timestamp + 2 * DURATION); // 50% vested now
        assertEq(presale.calculateClaimableAmount(alice), 300e18);
    }

    function test_SecondPurchaseKeepsOriginalStartTime() public {
        _whitelist(alice);
        uint256 start = block.timestamp;
        _buy(alice, 1 ether);

        vm.warp(start + DURATION);
        _buy(alice, 1 ether);

        (uint256 total,, uint256 startTime,) = presale.userVestings(alice);
        assertEq(total, 2000e18);
        assertEq(startTime, start);
        // 20% TGE + 1 of 4 intervals of the remaining 80% = 40% of 2000.
        assertEq(presale.calculateClaimableAmount(alice), 800e18);
    }

    // ------------------------------------------------------------------
    // Stats
    // ------------------------------------------------------------------

    function test_PresaleInfoAndStats() public {
        _whitelist(alice);
        _whitelist(bob);
        _buy(alice, 1 ether);
        _buy(alice, 1 ether);
        _buy(bob, 3 ether);

        (
            uint256 participants,
            uint256 raised,
            uint256 percentageSold,
            uint256 remainingTokens,
            bool isActive,
            uint256 currentPrice
        ) = presale.getPresaleStats();
        assertEq(participants, 2);
        assertEq(raised, 5 ether);
        assertEq(percentageSold, 5); // 5000 of 100000
        assertEq(remainingTokens, FOR_SALE - 5000e18);
        assertTrue(isActive);
        assertEq(currentPrice, PRICE);

        (
            uint256 price,
            uint256 sold,
            uint256 remaining,
            uint256 min,
            uint256 max,
            address tokenAddress,
            bool isPaused,
            bool isWhitelistRequired,
            SimplePresale.VestingConfig memory vesting
        ) = presale.getDetailedPresaleInfo();
        assertEq(price, PRICE);
        assertEq(sold, 5000e18);
        assertEq(remaining, FOR_SALE - 5000e18);
        assertEq(min, MIN);
        assertEq(max, MAX);
        assertEq(tokenAddress, address(token));
        assertFalse(isPaused);
        assertTrue(isWhitelistRequired);
        assertEq(vesting.tgePercentage, TGE);
        assertEq(vesting.numberOfIntervals, INTERVALS);
        assertEq(vesting.intervalDuration, DURATION);
    }

    // ------------------------------------------------------------------
    // Withdrawal
    // ------------------------------------------------------------------

    function test_WithdrawETHSendsBalanceToOwner() public {
        _whitelist(alice);
        _buy(alice, 3 ether);

        uint256 before = owner.balance;
        vm.prank(owner);
        presale.withdrawETH();
        assertEq(owner.balance, before + 3 ether);
        assertEq(address(presale).balance, 0);
    }

    function test_RevertWhen_NothingToWithdraw() public {
        vm.prank(owner);
        vm.expectRevert("No ETH to withdraw");
        presale.withdrawETH();
    }

    function test_WithdrawETHCannotBeReentered() public {
        ReenteringOwner attacker = new ReenteringOwner();
        attacker.setPresale(presale);
        vm.prank(owner);
        presale.transferOwnership(address(attacker));

        vm.prank(address(attacker));
        presale.setWhitelistRequired(false);
        _buy(alice, 1 ether);

        attacker.withdraw();

        // The nested call was stopped by the reentrancy guard, not by the
        // empty balance check.
        assertEq(attacker.nestedError(), abi.encodeWithSelector(ReentrancyGuard.ReentrancyGuardReentrantCall.selector));
        assertEq(address(attacker).balance, 1 ether);
        assertEq(address(presale).balance, 0);
    }

    // ------------------------------------------------------------------
    // Access control
    // ------------------------------------------------------------------

    function test_RevertWhen_NonOwnerCallsOwnerFunctions() public {
        bytes memory notOwner = abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice);
        address[] memory list = new address[](1);
        list[0] = alice;

        vm.startPrank(alice);
        vm.expectRevert(notOwner);
        presale.addToWhitelist(list);
        vm.expectRevert(notOwner);
        presale.removeFromWhitelist(list);
        vm.expectRevert(notOwner);
        presale.setWhitelistRequired(false);
        vm.expectRevert(notOwner);
        presale.setPaused(true);
        vm.expectRevert(notOwner);
        presale.updatePrice(1);
        vm.expectRevert(notOwner);
        presale.updateVestingConfig(10, 2, 1 days);
        vm.expectRevert(notOwner);
        presale.withdrawETH();
        vm.expectRevert(notOwner);
        presale.transferOwnership(alice);
        vm.expectRevert(notOwner);
        presale.renounceOwnership();
        vm.stopPrank();
    }

    // ------------------------------------------------------------------
    // Fuzz tests
    // ------------------------------------------------------------------

    function testFuzz_PurchaseAmount(uint256 ethAmount) public {
        ethAmount = bound(ethAmount, MIN, MAX);
        _whitelist(alice);
        _buy(alice, ethAmount);

        uint256 expectedTokens = (ethAmount * 1e18) / PRICE;
        assertEq(presale.soldTokens(), expectedTokens);
        assertEq(presale.contributions(alice), ethAmount);
        (uint256 total,,,) = presale.userVestings(alice);
        assertEq(total, expectedTokens);
        assertEq(address(presale).balance, ethAmount);
    }

    function testFuzz_PurchaseBelowMinimumReverts(uint256 ethAmount) public {
        ethAmount = bound(ethAmount, 0, MIN - 1);
        _whitelist(alice);
        vm.expectRevert("Below minimum contribution");
        _buy(alice, ethAmount);
    }

    function testFuzz_VestedAmountMatchesSchedule(uint256 ethAmount, uint256 elapsed) public {
        ethAmount = bound(ethAmount, MIN, MAX);
        elapsed = bound(elapsed, 0, 10 * DURATION);
        _whitelist(alice);
        uint256 start = block.timestamp;
        _buy(alice, ethAmount);
        (uint256 total,,,) = presale.userVestings(alice);

        vm.warp(start + elapsed);
        uint256 intervalsPassed = elapsed / DURATION;
        uint256 expected;
        if (intervalsPassed >= INTERVALS) {
            expected = total;
        } else {
            uint256 tgeAmount = (total * TGE) / 100;
            expected = tgeAmount + ((total - tgeAmount) * intervalsPassed) / INTERVALS;
        }
        assertEq(presale.calculateClaimableAmount(alice), expected);
        assertLe(expected, total);
    }

    function testFuzz_ClaimingAtRandomTimesPaysExactlyTheTotal(uint256 ethAmount, uint256[5] memory steps) public {
        ethAmount = bound(ethAmount, MIN, MAX);
        _whitelist(alice);
        _buy(alice, ethAmount);
        (uint256 total,,,) = presale.userVestings(alice);

        for (uint256 i = 0; i < steps.length; i++) {
            vm.warp(block.timestamp + bound(steps[i], 0, 2 * DURATION));
            uint256 claimable = presale.calculateClaimableAmount(alice);
            if (claimable > 0) {
                vm.prank(alice);
                presale.claimVestedTokens();
            }
            (, uint256 claimed,,) = presale.userVestings(alice);
            assertEq(token.balanceOf(alice), claimed);
            assertLe(claimed, total);
        }

        // After the full schedule everything can be claimed, and no more.
        vm.warp(block.timestamp + INTERVALS * DURATION);
        if (presale.calculateClaimableAmount(alice) > 0) {
            vm.prank(alice);
            presale.claimVestedTokens();
        }
        assertEq(token.balanceOf(alice), total);
        assertEq(presale.calculateClaimableAmount(alice), 0);
    }
}
