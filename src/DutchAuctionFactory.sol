```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {DutchAuction} from "./DutchAuction.sol";

/// @title DutchAuctionFactory
/// @notice Deploy and index Dutch auctions. Each auction is its own contract.
contract DutchAuctionFactory {
    // ── State ──────────────────────────────────────────────────────────────

    address[] public allAuctions;

    /// @dev seller → list of their auctions
    mapping(address => address[]) private _sellerAuctions;

    // ── Events ─────────────────────────────────────────────────────────────

    event AuctionCreated(
        address indexed auction,
        address indexed seller,
        bytes32 indexed item,
        uint256 startPrice,
        uint256 reservePrice,
        uint256 startTime,
        uint256 duration
    );

    // ── Deploy ─────────────────────────────────────────────────────────────

    /// @notice Deploy a new Dutch auction starting now.
    /// @param item     Arbitrary label for the item (interpret off-chain).
    /// @param startPrice   Opening ask in wei.
    /// @param reservePrice Floor price in wei.
    /// @param duration     Decay window in seconds.
    function create(
        bytes32 item,
        uint256 startPrice,
        uint256 reservePrice,
        uint256 duration
    ) external returns (address auction) {
        return _deploy(item, startPrice, reservePrice, block.timestamp, duration);
    }

    /// @notice Deploy a new Dutch auction with a scheduled start time.
    function createScheduled(
        bytes32 item,
        uint256 startPrice,
        uint256 reservePrice,
        uint256 startTime,
        uint256 duration
    ) external returns (address auction) {
        return _deploy(item, startPrice, reservePrice, startTime, duration);
    }

    // ── Internal ───────────────────────────────────────────────────────────

    function _deploy(
        bytes32 item,
        uint256 startPrice,
        uint256 reservePrice,
        uint256 startTime,
        uint256 duration
    ) internal returns (address) {
        DutchAuction auction = new DutchAuction(
            payable(msg.sender),
            item,
            startPrice,
            reservePrice,
            startTime,
            duration
        );

        address addr = address(auction);
        allAuctions.push(addr);
        _sellerAuctions[msg.sender].push(addr);

        emit AuctionCreated(addr, msg.sender, item, startPrice, reservePrice, startTime, duration);

        return addr;
    }

    // ── View ───────────────────────────────────────────────────────────────

    function totalAuctions() external view returns (uint256) {
        return allAuctions.length;
    }

    function auctionsBySeller(address seller) external view returns (address[] memory) {
        return _sellerAuctions[seller];
    }

    /// @notice Paginated auction list. Useful for frontends without subgraph.
    function auctions(uint256 offset, uint256 limit) external view returns (address[] memory page) {
        uint256 total = allAuctions.length;
        if (offset >= total) return new address[](0);

        uint256 end = offset + limit;
        if (end > total) end = total;

        page = new address[](end - offset);
        for (uint256 i = offset; i < end; i++) {
            page[i - offset] = allAuctions[i];
        }
    }
}
```