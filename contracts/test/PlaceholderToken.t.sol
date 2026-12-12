// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ERC20Capped} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Capped.sol";
import {PlaceholderToken} from "../src/PlaceholderToken.sol";

contract PlaceholderTokenTest is Test {
    PlaceholderToken internal token;

    address internal owner = makeAddr("owner");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    uint256 internal constant CAP = 1_000_000e18;
    uint256 internal constant INITIAL_SUPPLY = 100_000e18;

    function setUp() public {
        token = new PlaceholderToken("Placeholder", "PLH", CAP, INITIAL_SUPPLY, owner);
    }

    function test_Constructor() public view {
        assertEq(token.name(), "Placeholder");
        assertEq(token.symbol(), "PLH");
        assertEq(token.decimals(), 18);
        assertEq(token.cap(), CAP);
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
        assertEq(token.balanceOf(owner), INITIAL_SUPPLY);
        assertEq(token.owner(), owner);
    }

    function test_RevertWhen_CapIsZero() public {
        vm.expectRevert(abi.encodeWithSelector(ERC20Capped.ERC20InvalidCap.selector, 0));
        new PlaceholderToken("Placeholder", "PLH", 0, 0, owner);
    }

    function test_RevertWhen_InitialSupplyAboveCap() public {
        vm.expectRevert(abi.encodeWithSelector(ERC20Capped.ERC20ExceededCap.selector, CAP + 1, CAP));
        new PlaceholderToken("Placeholder", "PLH", CAP, CAP + 1, owner);
    }

    function test_OwnerCanMint() public {
        vm.prank(owner);
        token.mint(alice, 50e18);
        assertEq(token.balanceOf(alice), 50e18);
    }

    function test_RevertWhen_MintAboveCap() public {
        uint256 tooMuch = CAP - INITIAL_SUPPLY + 1;
        vm.expectRevert(abi.encodeWithSelector(ERC20Capped.ERC20ExceededCap.selector, CAP + 1, CAP));
        vm.prank(owner);
        token.mint(alice, tooMuch);
    }

    function test_HolderCanBurnOwnTokens() public {
        vm.prank(owner);
        token.burn(10e18);
        assertEq(token.balanceOf(owner), INITIAL_SUPPLY - 10e18);
        assertEq(token.totalSupply(), INITIAL_SUPPLY - 10e18);
    }

    function test_TransferAndTransferFrom() public {
        vm.prank(owner);
        assertTrue(token.transfer(alice, 100e18));

        vm.prank(alice);
        assertTrue(token.approve(bob, 40e18));
        assertEq(token.allowance(alice, bob), 40e18);

        vm.prank(bob);
        assertTrue(token.transferFrom(alice, bob, 40e18));
        assertEq(token.balanceOf(alice), 60e18);
        assertEq(token.balanceOf(bob), 40e18);
        assertEq(token.allowance(alice, bob), 0);
    }

    function test_PauseBlocksTransfersMintsAndBurns() public {
        vm.prank(owner);
        token.pause();

        vm.prank(owner);
        vm.expectRevert("Token is paused");
        token.transfer(alice, 1e18);

        vm.prank(owner);
        vm.expectRevert("Token is paused");
        token.mint(alice, 1e18);

        vm.prank(owner);
        vm.expectRevert("Token is paused");
        token.burn(1e18);

        // Approvals do not move balances, so they still work.
        vm.prank(owner);
        token.approve(alice, 1e18);

        vm.prank(owner);
        token.unpause();
        vm.prank(owner);
        token.transfer(alice, 1e18);
        assertEq(token.balanceOf(alice), 1e18);
    }

    function test_RevertWhen_NonOwnerCallsOwnerFunctions() public {
        bytes memory notOwner = abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice);

        vm.startPrank(alice);
        vm.expectRevert(notOwner);
        token.mint(alice, 1);
        vm.expectRevert(notOwner);
        token.pause();
        vm.expectRevert(notOwner);
        token.unpause();
        vm.expectRevert(notOwner);
        token.transferOwnership(alice);
        vm.expectRevert(notOwner);
        token.renounceOwnership();
        vm.stopPrank();
    }

    function test_TransferOwnership() public {
        vm.prank(owner);
        token.transferOwnership(alice);
        assertEq(token.owner(), alice);

        vm.prank(alice);
        token.mint(bob, 1e18);
        assertEq(token.balanceOf(bob), 1e18);
    }
}
