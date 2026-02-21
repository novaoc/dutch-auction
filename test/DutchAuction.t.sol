```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {DutchAuction} from "../src/DutchAuction.sol";
import {DutchAuctionFactory} from "../src/DutchAuctionFactory.sol";

contract DutchAuctionTest is Test {
    DutchAuctionFactory factory;

    address seller = makeAddr("seller");
    address bidder = makeAddr("bidder");

    uint256 START  = 1 ether;
    uint256 FLOOR  = 0.1 ether;
    uint256 WINDOW = 3600; // 1 hour

    function setUp() public {
        factory = new DutchAuctionFactory();
        vm.deal(bidder, 10 ether);
    }

    // ── Price decay ────────────────────────────────────────────────────────

    function test_StartPriceAtT0() public {
        DutchAuction a = _auction();
        assertEq(a.currentPrice(), START);
    }

    function test_PriceDecaysLinearly() public {
        DutchAuction a = _auction();

        skip(WINDOW / 2); // halfway through
        uint256 expected = START - (START - FLOOR) / 2;
        assertEq(a.currentPrice(), expected);
    }

    function test_PriceFloorsAtReserve() public {
        DutchAuction a = _auction();
        skip(WINDOW + 1);
        assertEq(a.currentPrice(), FLOOR);
    }

    function test_PriceExactlyAtDuration() public {
        DutchAuction a = _auction();
        skip(WINDOW);
        assertEq(a.currentPrice(), FLOOR);
    }

    function testFuzz_PriceNeverBelowReserve(uint256 elapsed) public {
        elapsed = bound(elapsed, 0, 365 days);
        DutchAuction a = _auction();
        skip(elapsed);
        assertGe(a.currentPrice(), FLOOR);
    }

    function testFuzz_PriceNeverAboveStart(uint256 elapsed) public {
        elapsed = bound(elapsed, 0, 365 days);
        DutchAuction a = _auction();
        skip(elapsed);
        assertLe(a.currentPrice(), START);
    }

    // ── Bid ────────────────────────────────────────────────────────────────

    function test_BidAtStartPrice() public {
        DutchAuction a = _auction();
        uint256 sellerBefore = seller.balance;

        vm.prank(bidder);
        a.bid{value: START}();

        assertEq(a.settled(), true);
        assertEq(a.buyer(), bidder);
        assertEq(a.settledPrice(), START);
        assertEq(seller.balance, sellerBefore + START);
    }

    function test_BidRefundsExcess() public {
        DutchAuction a = _auction();
        uint256 bidderBefore = bidder.balance;

        vm.prank(bidder);
        a.bid{value: 2 ether}(); // overpay by 1 ETH

        // bidder paid only the ask (START), got 1 ETH back
        assertEq(bidder.balance, bidderBefore - START);
    }

    function test_BidAtHalfway() public {
        DutchAuction a = _auction();
        skip(WINDOW / 2);

        uint256 ask = a.currentPrice();
        vm.prank(bidder);
        a.bid{value: ask}();

        assertEq(a.settledPrice(), ask);
    }

    function test_BidTooLowReverts() public {
        DutchAuction a = _auction();
        vm.prank(bidder);
        vm.expectRevert();
        a.bid{value: FLOOR - 1}();
    }

    function test_DoubleBidReverts() public {
        DutchAuction a = _auction();

        vm.prank(bidder);
        a.bid{value: START}();

        vm.prank(bidder);
        vm.expectRevert();
        a.bid{value: START}();
    }

    function test_BidBeforeStartReverts() public {
        // scheduled in the future
        DutchAuction a = new DutchAuction(
            payable(seller),
            bytes32("item"),
            START,
            FLOOR,
            block.timestamp + 100,
            WINDOW
        );

        vm.prank(bidder);
        vm.expectRevert();
        a.bid{value: START}();
    }

    // ── Reclaim ────────────────────────────────────────────────────────────

    function test_SellerReclaimsAfterExpiry() public {
        DutchAuction a = _auction();
        skip(WINDOW + 1);

        vm.prank(seller);
        a.reclaim();

        assertEq(a.settled(), true);
    }

    function test_ReclaimBeforeExpiryReverts() public {
        DutchAuction a = _auction();
        skip(WINDOW / 2);

        vm.prank(seller);
        vm.expectRevert();
        a.reclaim();
    }

    function test_NonSellerReclaimReverts() public {
        DutchAuction a = _auction();
        skip(WINDOW + 1);

        vm.prank(bidder);
        vm.expectRevert();
        a.reclaim();
    }

    // ── Factory ────────────────────────────────────────────────────────────

    function test_FactoryCreate() public {
        vm.prank(seller);
        address addr = factory.create(bytes32("item"), START, FLOOR, WINDOW);

        assertEq(factory.totalAuctions(), 1);
        assertEq(factory.allAuctions(0), addr);
        assertEq(factory.auctionsBySeller(seller)[0], addr);
    }

    function test_FactoryPagination() public {
        vm.startPrank(seller);
        for (uint256 i; i < 5; i++) {
            factory.create(bytes32(i), START, FLOOR, WINDOW);
        }
        vm.stopPrank();

        address[] memory page = factory.auctions(1, 3);
        assertEq(page.length, 3);
    }

    function test_FactoryOffsetPastEnd() public {
        vm.prank(seller);
        factory.create(bytes32("item"), START, FLOOR, WINDOW);

        address[] memory page = factory.auctions(99, 10);
        assertEq(page.length, 0);
    }

    // ── View helpers ───────────────────────────────────────────────────────

    function test_TimeRemaining() public {
        DutchAuction a = _auction();
        assertEq(a.timeRemaining(), WINDOW);

        skip(WINDOW / 4);
        assertEq(a.timeRemaining(), WINDOW - WINDOW / 4);

        skip(WINDOW);
        assertEq(a.timeRemaining(), 0);
    }

    function test_IsActive() public {
        DutchAuction a = _auction();
        assertTrue(a.isActive());

        vm.prank(bidder);
        a.bid{value: START}();
        assertFalse(a.isActive());
    }

    // ── Helpers ────────────────────────────────────────────────────────────

    function _auction() internal returns (DutchAuction) {
        vm.prank(seller);
        address addr = factory.create(bytes32("item"), START, FLOOR, WINDOW);
        return DutchAuction(addr);
    }
}
```