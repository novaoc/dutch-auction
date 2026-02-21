```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title DutchAuction
/// @notice Linear price decay auction. No token dependency — settles in ETH.
///         Seller describes the item off-chain; this contract handles pricing and payment.
contract DutchAuction {
    // ── State ──────────────────────────────────────────────────────────────

    address payable public immutable seller;

    /// @dev Arbitrary label for what's being sold. Interpretation is off-chain.
    bytes32 public immutable item;

    uint256 public immutable startPrice;
    uint256 public immutable reservePrice;
    uint256 public immutable startTime;

    /// @dev How long (seconds) the decay runs before flooring at reservePrice.
    uint256 public immutable duration;

    address public buyer;
    uint256 public settledPrice;
    bool    public settled;

    // ── Events ─────────────────────────────────────────────────────────────

    event Settled(address indexed buyer, uint256 price, uint256 timestamp);
    event Reclaimed(uint256 timestamp);

    // ── Errors ─────────────────────────────────────────────────────────────

    error AuctionAlreadySettled();
    error BidTooLow(uint256 required, uint256 sent);
    error NotStarted();
    error NotSeller();
    error AuctionNotExpired();
    error RefundFailed();
    error PaymentFailed();
    error InvalidParams();

    // ── Constructor ────────────────────────────────────────────────────────

    constructor(
        address payable _seller,
        bytes32 _item,
        uint256 _startPrice,
        uint256 _reservePrice,
        uint256 _startTime,
        uint256 _duration
    ) {
        // reserve must be below start; both must be nonzero; duration must exist
        if (
            _reservePrice == 0 ||
            _startPrice <= _reservePrice ||
            _duration == 0 ||
            _seller == address(0)
        ) revert InvalidParams();

        seller       = _seller;
        item         = _item;
        startPrice   = _startPrice;
        reservePrice = _reservePrice;
        startTime    = _startTime;
        duration     = _duration;
    }

    // ── Core ───────────────────────────────────────────────────────────────

    /// @notice Returns the current ask price. Floors at reservePrice after duration.
    function currentPrice() public view returns (uint256) {
        if (block.timestamp < startTime) return startPrice;

        uint256 elapsed = block.timestamp - startTime;

        // past the decay window — hold at floor
        if (elapsed >= duration) return reservePrice;

        // linear interpolation between start and reserve
        uint256 decay = (startPrice - reservePrice) * elapsed / duration;
        return startPrice - decay;
    }

    /// @notice Bid at or above the current price. Excess ETH is refunded.
    function bid() external payable {
        if (block.timestamp < startTime) revert NotStarted();
        if (settled) revert AuctionAlreadySettled();

        uint256 ask = currentPrice();
        if (msg.value < ask) revert BidTooLow(ask, msg.value);

        settled      = true;
        buyer        = msg.sender;
        settledPrice = ask;

        emit Settled(msg.sender, ask, block.timestamp);

        // pay seller
        (bool ok,) = seller.call{value: ask}("");
        if (!ok) revert PaymentFailed();

        // refund excess to bidder
        uint256 excess = msg.value - ask;
        if (excess > 0) {
            (bool refunded,) = msg.sender.call{value: excess}("");
            if (!refunded) revert RefundFailed();
        }
    }

    /// @notice Seller can reclaim the auction listing after duration + no bid.
    ///         No ETH is held here, so this is purely a state signal for indexers.
    function reclaim() external {
        if (msg.sender != seller) revert NotSeller();
        if (settled) revert AuctionAlreadySettled();
        if (block.timestamp < startTime + duration) revert AuctionNotExpired();

        settled = true; // mark done so factory/indexers can clean up
        emit Reclaimed(block.timestamp);
    }

    // ── View helpers ───────────────────────────────────────────────────────

    /// @notice Seconds remaining in the decay window. 0 if at floor or not started.
    function timeRemaining() external view returns (uint256) {
        if (block.timestamp < startTime) return duration;
        uint256 elapsed = block.timestamp - startTime;
        return elapsed >= duration ? 0 : duration - elapsed;
    }

    /// @notice True if the auction has started and not yet settled.
    function isActive() external view returns (bool) {
        return block.timestamp >= startTime && !settled;
    }
}
```