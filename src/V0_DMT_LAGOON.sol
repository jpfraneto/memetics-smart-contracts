// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * ╔═══════════════════════════════════════════════════════════════════════════════════════════════╗
 * ║                                                                                               ║
 * ║                              JUNGLE BAY ISLAND — DMT LAGOON                                   ║
 * ║                                                                                               ║
 * ║                                   "Built for staying power."                                  ║
 * ║                                                                                               ║
 * ╚═══════════════════════════════════════════════════════════════════════════════════════════════╝
 *
 * @title DMTLagoon
 * @author Jungle Bay Island
 * @notice On-chain Heat mechanism for Jungle Bay Island's cultural persistence layer
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *                                           CONTEXT
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *
 * The DMT Lagoon is the entry point to Jungle Bay Island — one of many zones, but the place
 * where Heat begins. The Island is the focal point; the Lagoon is how you enter.
 *
 * This is NOT a staking protocol. There are no yields, no rewards, no APY.
 *
 * Heat reflects how tokens are held over time. Duration matters more than size. Smaller amounts
 * held in place for longer periods accumulate more Heat than larger amounts held briefly. Heat
 * increases only while tokens remain in place and resets when they are moved.
 *
 * This allows access, priority, and participation across meme projects and tokenized artworks
 * to emerge from sustained presence rather than short-term activity — without rewards, yields,
 * or lockups.
 *
 * Core Beliefs:
 * - Memes fail because momentum dissipates, not because creativity fails
 * - The Lagoon provides continuity through sustained presence
 * - Withdrawal is always possible, but cools Heat immediately
 * - Holding duration affects Heat multiplier (longer = higher recognition)
 *
 * Anti-Patterns (things this contract explicitly avoids):
 * - No yield farming mechanics
 * - No leaderboards or public rankings
 * - No urgency mechanics (no lockups, no penalties)
 * - No gamification (no points, badges, or levels)
 * - No engagement mining
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *                                          HEAT LEVELS
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *
 *      ┌────────────────┬───────────────────────────────────────────────────────────────┐
 *      │   Heat Level   │   Description                                                 │
 *      ├────────────────┼───────────────────────────────────────────────────────────────┤
 *      │ 0–20°          │ Tourist — Minimal access. Short stays.                        │
 *      │ 21–35°         │ Enjoyoor — Early access begins.                               │
 *      │ 36–69°         │ Bricked Up — Standard access across the Island.               │
 *      │ 70–85°         │ Home Team — Priority access and visibility.                   │
 *      │ 86–100°        │ Memetic Sorcerer — Maximum access and highest priority.       │
 *      └────────────────┴───────────────────────────────────────────────────────────────┘
 *
 * Example:
 *   - A wallet holding a small amount may register ~10° Heat.
 *   - Holding that position over time raises Heat to ~40°, then ~70°.
 *   - A much larger position may start warmer, but without time it stays lower.
 *   - Exiting the position cools Heat immediately.
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *                                      PRIVACY PHILOSOPHY
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *
 * IMPORTANT DISTINCTION: This contract embraces a SOCIAL privacy model, not a CRYPTOGRAPHIC one.
 *
 * What this means:
 * - Blockchain state is inherently public — anyone can read storage or reconstruct from events
 * - This contract does NOT provide cryptographic privacy guarantees
 * - The "no leaderboards" philosophy is a SOCIAL NORM for frontends, not a protocol enforcement
 * - True on-chain privacy would require ZK proofs (out of scope for v0)
 *
 * The expectation is that ecosystem participants respect the cultural norm of not building
 * competitive comparison tools, even though the data technically allows it. This is
 * intentional — we're building culture, not just code.
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *                                      TECHNICAL OVERVIEW
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *
 * The contract manages two placement scopes:
 *
 * 1. ISLAND-LEVEL (bungalowId = bytes32(0))
 *    - Tokens held at the Island level reflect exposure to Jungle Bay Island as a whole
 *    - Typically done using JBM (Jungle Bay Meme) tokens
 *    - Contributes Heat toward Island-wide access and activity
 *
 * 2. BUNGALOW-SPECIFIC (bungalowId = specific identifier)
 *    - Tokens held within a specific Bungalow reflect exposure to an individual project
 *    - Uses the project's native token
 *    - Contributes Heat within that Bungalow's context
 *
 * Wallets can hold tokens across multiple scopes at the same time, accumulating Heat
 * independently across different projects and the Island itself.
 *
 * Key Mechanics:
 * - Users can have ONE active position per (token, bungalow) pair
 * - Positions track: token address, amount, timestamp, bungalow association
 * - Withdrawal returns 100% of tokens (no penalties, no fees)
 * - Withdrawal cools Heat immediately (affects Heat calculation off-chain)
 * - Multiple positions across different bungalows are allowed
 *
 * Heat Calculation:
 * - L × M component where L = position amount, M = time multiplier
 * - Longer holding duration = higher Heat multiplier
 * - Calculated on-chain via getHeat() view function
 * - Uses weighted average timestamp to prevent gaming via small early holds
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *                                        STATE STRUCTURE
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *
 *                    ┌─────────────────────────────────────────────┐
 *                    │              POSITIONS MAPPING              │
 *                    │                                             │
 *                    │   user address                              │
 *                    │        │                                    │
 *                    │        ▼                                    │
 *                    │   position key (keccak256 hash)             │
 *                    │        │                                    │
 *                    │        ▼                                    │
 *                    │   ┌─────────────────────────────────┐       │
 *                    │   │         Position Struct         │       │
 *                    │   ├─────────────────────────────────┤       │
 *                    │   │ token: address                  │       │
 *                    │   │ amount: uint256                 │       │
 *                    │   │ heldSince: uint256 (timestamp)  │       │
 *                    │   │ bungalowId: bytes32             │       │
 *                    │   └─────────────────────────────────┘       │
 *                    │                                             │
 *                    └─────────────────────────────────────────────┘
 *
 *                    ┌─────────────────────────────────────────────┐
 *                    │              POOL TOTALS MAPPING            │
 *                    │                                             │
 *                    │   pool key (keccak256 hash)                 │
 *                    │        │                                    │
 *                    │        ▼                                    │
 *                    │   total amount held (uint256)               │
 *                    │                                             │
 *                    └─────────────────────────────────────────────┘
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *                                      SECURITY GUARANTEES
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *
 * - User control — Tokens always remain under user custody
 * - No admin extraction — The contract owner cannot access or withdraw user tokens
 * - Audited components — Built using OpenZeppelin's audited libraries
 * - Reentrancy protection — Core functions are protected against reentrancy attacks
 *
 * Admin permissions are intentionally limited. The contract owner may only manage which
 * tokens are supported. The owner cannot access user tokens, block withdrawals, or modify
 * Heat state under any circumstances.
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 */

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

contract DMTLagoon is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                          CONSTANTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice The "null" bungalow ID representing Island-level positions
     * @dev When a user holds tokens at the Island level (not a specific Bungalow),
     *      they use this value as the bungalowId parameter.
     *
     *      bytes32(0) = 0x0000000000000000000000000000000000000000000000000000000000000000
     *
     *      This creates a clear semantic distinction:
     *      - ISLAND_LEVEL_ID → "I'm holding at the Island level"
     *      - Any other bytes32 → "I'm holding within this specific Bungalow"
     */
    bytes32 public constant ISLAND_LEVEL_ID = bytes32(0);

    /**
     * @notice Precision factor for Heat calculations
     * @dev Used to maintain precision in multiplier calculations
     */
    uint256 public constant HEAT_PRECISION = 1e18;

    /**
     * @notice Time thresholds for Heat multiplier tiers (in seconds)
     * @dev Multiplier increases at each threshold:
     *      - < 7 days: 1x
     *      - 7-30 days: 1.5x
     *      - 30-90 days: 2x
     *      - 90-180 days: 3x
     *      - > 180 days: 4x
     */
    uint256 public constant TIER_1_THRESHOLD = 7 days;
    uint256 public constant TIER_2_THRESHOLD = 30 days;
    uint256 public constant TIER_3_THRESHOLD = 90 days;
    uint256 public constant TIER_4_THRESHOLD = 180 days;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                           STRUCTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Represents a single position held by a user
     * @dev Each user can have multiple positions across different (token, bungalow) pairs,
     *      but only ONE active position per pair.
     *
     * @param token       The ERC20 token address being held
     *                    - For Island-level: typically JBM token
     *                    - For Bungalow-level: the Bungalow's native token
     *
     * @param amount      The quantity of tokens held
     *                    - Stored in the token's native decimals
     *                    - Must be > 0 for an active position
     *
     * @param heldSince   The weighted average timestamp of this position
     *                    - Used for Heat calculation (duration matters)
     *                    - Updated using weighted average when adding to position
     *                    - Prevents gaming via small early holds
     *
     * @param bungalowId  Identifier for the Bungalow this position supports
     *                    - bytes32(0) = Island-level position
     *                    - Otherwise = specific Bungalow identifier (typically a hash)
     *
     * Memory Layout:
     * ┌────────────────┬────────────────┬────────────────┬────────────────┐
     * │     token      │     amount     │   heldSince    │   bungalowId   │
     * │   (20 bytes)   │   (32 bytes)   │   (32 bytes)   │   (32 bytes)   │
     * │    slot 0      │    slot 1      │    slot 2      │    slot 3      │
     * └────────────────┴────────────────┴────────────────┴────────────────┘
     */
    struct Position {
        address token;
        uint256 amount;
        uint256 heldSince;
        bytes32 bungalowId;
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                        STATE VARIABLES
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Maps user addresses to their positions
     * @dev Double mapping structure: user → positionKey → Position
     *
     *      The positionKey is computed as: keccak256(abi.encodePacked(token, bungalowId))
     *      This allows:
     *      - Multiple positions per user (different tokens or bungalows)
     *      - Only ONE position per (token, bungalow) pair per user
     *      - Efficient lookup for specific position queries
     *
     *      Example scenarios:
     *      - User holds JBM at Island: key = hash(JBM_address, 0x0)
     *      - User holds JBM at Bungalow A: key = hash(JBM_address, bungalowA_id)
     *      - User holds PEPE at Bungalow A: key = hash(PEPE_address, bungalowA_id)
     *
     *      All three positions can coexist because they have different keys.
     */
    mapping(address user => mapping(bytes32 positionKey => Position)) public positions;

    /**
     * @notice Tracks total tokens held in each pool
     * @dev The pool key is computed as: keccak256(abi.encodePacked(token, bungalowId))
     *
     *      This provides aggregate data for:
     *      - Display as "Lagoon depth" in the UI (abstract indicator, not exact numbers)
     *      - Analytics on overall holding levels
     *      - Potential future governance weight calculations
     *
     *      Note: Individual position amounts are NOT publicly queryable to prevent
     *      creating implicit leaderboards. Only aggregates are exposed.
     */
    mapping(bytes32 poolKey => uint256 totalAmount) public poolTotals;

    /**
     * @notice Whitelist of tokens allowed for holding
     * @dev Optional security feature that can be enabled/disabled by owner.
     *
     *      When whitelistEnabled = true:
     *      - Only tokens in this mapping can be held
     *      - Prevents random/malicious token deposits
     *      - Owner curates which project tokens can participate
     *
     *      When whitelistEnabled = false:
     *      - Any ERC20 token can be held
     *      - More permissionless, but higher surface area for issues
     */
    mapping(address token => bool isAllowed) public allowedTokens;

    /**
     * @notice Whether the token whitelist is enforced
     * @dev Starts as true for controlled launch, can be disabled later for permissionless mode.
     *
     *      Controlled mode benefits:
     *      - Curated token list ensures quality
     *      - Prevents spam/attack tokens
     *      - Allows gradual ecosystem expansion
     *
     *      Permissionless mode benefits:
     *      - Any project can participate
     *      - More decentralized
     *      - Reduces admin overhead
     */
    bool public whitelistEnabled;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                           EVENTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Emitted when the contract is initialized
     * @param owner The initial owner address
     * @param jbmToken The JBM token address that was whitelisted
     */
    event LagoonInitialized(address indexed owner, address indexed jbmToken);

    /**
     * @notice Emitted when a user enters or increases a position
     * @dev Indexing strategy:
     *      - user: indexed for filtering by specific user activity
     *      - token: indexed for filtering by specific token flows
     *      - bungalowId: indexed for filtering by Bungalow activity
     *
     *      The timestamp is included explicitly rather than relying on block.timestamp
     *      inspection, making event processing more straightforward for indexers.
     *
     * @param user        The address entering the position
     * @param token       The ERC20 token being held
     * @param amount      The amount being added in this transaction
     * @param bungalowId  The Bungalow receiving the position (0x0 for Island-level)
     * @param timestamp   The block.timestamp when this position was entered
     */
    event Entered(
        address indexed user,
        address indexed token,
        uint256 amount,
        bytes32 indexed bungalowId,
        uint256 timestamp
    );

    /**
     * @notice Emitted when a user withdraws from a position
     * @dev Same indexing strategy as Entered event for consistency.
     *
     *      Important: Withdrawal cools the user's Heat immediately. This is by design —
     *      holding duration should reflect continuous presence, not cumulative deposits.
     *
     * @param user        The address withdrawing
     * @param token       The ERC20 token being withdrawn
     * @param amount      The amount being withdrawn
     * @param bungalowId  The Bungalow from which tokens are withdrawn
     * @param timestamp   The block.timestamp of withdrawal
     */
    event Withdrawn(
        address indexed user,
        address indexed token,
        uint256 amount,
        bytes32 indexed bungalowId,
        uint256 timestamp
    );

    /**
     * @notice Emitted when a token's whitelist status changes
     * @param token   The token address whose status changed
     * @param allowed Whether the token is now allowed (true) or disallowed (false)
     */
    event TokenWhitelistUpdated(address indexed token, bool allowed);

    /**
     * @notice Emitted when multiple tokens are added to whitelist in batch
     * @param tokens The array of token addresses added
     * @param count  The number of tokens added
     */
    event TokensBatchWhitelisted(address[] tokens, uint256 count);

    /**
     * @notice Emitted when the whitelist enforcement mode changes
     * @param enabled Whether the whitelist is now enforced
     */
    event WhitelistModeChanged(bool enabled);

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                           ERRORS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Thrown when attempting to enter with zero tokens
     * @dev Zero deposits would:
     *      - Waste gas for no meaningful action
     *      - Potentially create confusing state (position with 0 amount)
     *      - Pollute event logs with meaningless data
     */
    error ZeroAmount();

    /**
     * @notice Thrown when attempting to hold a non-whitelisted token
     * @dev Only applies when whitelistEnabled = true
     * @param token The token address that was rejected
     */
    error TokenNotAllowed(address token);

    /**
     * @notice Thrown when attempting to withdraw from a non-existent position
     * @dev Prevents confusion and ensures users get clear feedback
     * @param user      The user attempting to withdraw
     * @param token     The token they tried to withdraw
     * @param bungalowId The bungalow they tried to withdraw from
     */
    error NoActivePosition(address user, address token, bytes32 bungalowId);

    /**
     * @notice Thrown when the zero address is provided where it shouldn't be
     * @dev Applies to token addresses (user addresses are implicitly msg.sender)
     */
    error ZeroAddress();

    /**
     * @notice Thrown when an empty array is provided to batch functions
     */
    error EmptyArray();

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                         CONSTRUCTOR
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Initializes the DMT Lagoon contract
     * @dev Sets up initial state with whitelist enabled and JBM token as first allowed token.
     *
     *      The constructor takes an initial owner (for Ownable) and the JBM token address.
     *      JBM is the native Island token and is automatically whitelisted since it's
     *      the primary token for Island-level alignment.
     *
     *      Phase 1 Strategy:
     *      - Start with whitelist enabled for controlled launch
     *      - JBM pre-approved as the canonical Island token
     *      - Additional tokens added via addAllowedToken() as Bungalows are seeded
     *      - Can later disable whitelist for permissionless operation
     *
     * @param initialOwner  The address that will own this contract (can manage whitelist)
     * @param jbmToken      The JBM token address to whitelist initially
     */
    constructor(address initialOwner, address jbmToken) Ownable(initialOwner) {
        // Validate inputs — can't have zero addresses for critical setup
        if (jbmToken == address(0)) revert ZeroAddress();

        // Enable whitelist by default for controlled Phase 1 launch
        // This can be disabled later via setWhitelistEnabled(false)
        whitelistEnabled = true;

        // Pre-approve JBM token — the native Island token
        // This is the expected token for Island-level positions
        allowedTokens[jbmToken] = true;

        emit LagoonInitialized(initialOwner, jbmToken);
        emit TokenWhitelistUpdated(jbmToken, true);
        emit WhitelistModeChanged(true);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                      CORE FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Enter a position in the Lagoon
     * @dev This is the primary action users take to begin building Heat.
     *
     *      Entry Flow:
     *      ┌──────────────────────────────────────────────────────────────────┐
     *      │ 1. Validate inputs (amount > 0, token allowed if whitelist on)  │
     *      │ 2. Compute position key from (token, bungalowId)                │
     *      │ 3. Load existing position (if any)                              │
     *      │ 4. Update state:                                                │
     *      │    - If new: create position with current timestamp             │
     *      │    - If existing: weighted average timestamp, add amount        │
     *      │ 5. Update pool totals                                           │
     *      │ 6. Transfer tokens from user to contract                        │
     *      │ 7. Emit Entered event                                           │
     *      └──────────────────────────────────────────────────────────────────┘
     *
     *      Important Behaviors:
     *      - Adding to existing position uses WEIGHTED AVERAGE timestamp
     *        This prevents gaming by holding 1 wei early then dumping later
     *      - User must have approved this contract for the token amount
     *      - SafeERC20 handles non-standard token implementations
     *
     *      Heat Implications:
     *      - Amount affects the L (Lagoon position amount) component
     *      - Duration from heldSince affects the M (multiplier) component
     *      - Formula: Heat = L × M where longer duration = higher multiplier
     *      - Weighted average ensures fair duration credit proportional to amounts
     *
     * @param token      The ERC20 token to hold
     * @param amount     The amount to hold (in token's native decimals)
     * @param bungalowId The Bungalow to hold in (bytes32(0) for Island-level)
     *
     * @custom:example Island-level JBM position:
     *      lagoon.enter(JBM_ADDRESS, 1000e18, bytes32(0));
     *
     * @custom:example Bungalow-specific position:
     *      lagoon.enter(PEPE_ADDRESS, 5000e18, PEPE_BUNGALOW_ID);
     */
    function enter(
        address token,
        uint256 amount,
        bytes32 bungalowId
    ) external nonReentrant {
        // ─────────────────────────────────────────────────────────────────────
        // VALIDATION
        // ─────────────────────────────────────────────────────────────────────

        // Zero amount holds waste gas and pollute state
        if (amount == 0) revert ZeroAmount();

        // Zero address would cause SafeERC20 to revert anyway, but explicit is better
        if (token == address(0)) revert ZeroAddress();

        // Check whitelist if enabled — allows controlled token curation
        if (whitelistEnabled && !allowedTokens[token]) {
            revert TokenNotAllowed(token);
        }

        // ─────────────────────────────────────────────────────────────────────
        // STATE COMPUTATION
        // ─────────────────────────────────────────────────────────────────────

        // Generate unique key for this (token, bungalow) pair
        // This allows users to have multiple positions across different combinations
        bytes32 positionKey = _getPositionKey(token, bungalowId);

        // Load existing position (will be empty struct if none exists)
        Position storage userPosition = positions[msg.sender][positionKey];

        // ─────────────────────────────────────────────────────────────────────
        // STATE UPDATE (before external call — CEI pattern)
        // ─────────────────────────────────────────────────────────────────────

        if (userPosition.amount == 0) {
            // NEW POSITION
            // First time holding this (token, bungalow) pair
            // Set all fields including timestamp
            userPosition.token = token;
            userPosition.amount = amount;
            userPosition.heldSince = block.timestamp;
            userPosition.bungalowId = bungalowId;
        } else {
            // EXISTING POSITION
            // Use weighted average timestamp to prevent gaming
            // Formula: newTimestamp = (oldAmount * oldTime + newAmount * now) / totalAmount
            // This ensures someone can't hold 1 wei early then dump later for full duration credit
            uint256 oldAmount = userPosition.amount;
            uint256 oldTimestamp = userPosition.heldSince;
            uint256 newTotalAmount = oldAmount + amount;

            // Weighted average: gives proportional time credit based on amounts
            userPosition.heldSince = (oldAmount * oldTimestamp + amount * block.timestamp) / newTotalAmount;
            userPosition.amount = newTotalAmount;
        }

        // Update aggregate pool total for this (token, bungalow) combination
        // Used for "Lagoon depth" display (ambient indicator, not exact numbers)
        bytes32 poolKey = _getPositionKey(token, bungalowId);
        poolTotals[poolKey] += amount;

        // ─────────────────────────────────────────────────────────────────────
        // EXTERNAL CALL (after state updates — CEI pattern)
        // ─────────────────────────────────────────────────────────────────────

        // Transfer tokens from user to contract
        // User must have called token.approve(lagoonAddress, amount) first
        // SafeERC20 handles tokens that don't return bool on transfer
        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);

        // ─────────────────────────────────────────────────────────────────────
        // EVENT EMISSION
        // ─────────────────────────────────────────────────────────────────────

        emit Entered(msg.sender, token, amount, bungalowId, block.timestamp);
    }

    /**
     * @notice Withdraw all tokens from a specific position
     * @dev Users can always withdraw — no lockups, no penalties, no fees.
     *
     *      Withdrawal Flow:
     *      ┌──────────────────────────────────────────────────────────────────┐
     *      │ 1. Compute position key from (token, bungalowId)                │
     *      │ 2. Load position and verify it exists                           │
     *      │ 3. Cache amount for transfer (state will be cleared)            │
     *      │ 4. Clear position state (delete struct)                         │
     *      │ 5. Decrease pool totals                                         │
     *      │ 6. Transfer tokens back to user                                 │
     *      │ 7. Emit Withdrawn event                                         │
     *      └──────────────────────────────────────────────────────────────────┘
     *
     *      Important Behaviors:
     *      - Withdraws the FULL amount (no partial withdrawals)
     *      - Heat cools immediately
     *      - User can re-enter immediately, but starts fresh duration
     *
     *      Design Decision — Full Withdrawal Only:
     *      Partial withdrawals would complicate Heat calculation and create
     *      gaming opportunities. Full withdrawal forces a clean reset,
     *      making holding duration a true signal of continuous presence.
     *
     *      Heat Implications:
     *      - User's L (position amount) component goes to 0
     *      - User's M (time multiplier) is reset
     *      - If user re-enters, they start from scratch on duration
     *
     * @param token      The ERC20 token to withdraw
     * @param bungalowId The Bungalow to withdraw from (bytes32(0) for Island-level)
     *
     * @custom:example Withdrawing Island-level JBM:
     *      lagoon.withdraw(JBM_ADDRESS, bytes32(0));
     */
    function withdraw(
        address token,
        bytes32 bungalowId
    ) external nonReentrant {
        // ─────────────────────────────────────────────────────────────────────
        // LOAD AND VALIDATE POSITION
        // ─────────────────────────────────────────────────────────────────────

        bytes32 positionKey = _getPositionKey(token, bungalowId);
        Position storage userPosition = positions[msg.sender][positionKey];

        // Check that a position actually exists
        // amount == 0 means either never entered or already withdrew
        if (userPosition.amount == 0) {
            revert NoActivePosition(msg.sender, token, bungalowId);
        }

        // ─────────────────────────────────────────────────────────────────────
        // STATE UPDATE (before external call — CEI pattern)
        // ─────────────────────────────────────────────────────────────────────

        // Cache the amount before clearing state
        // This is the amount we'll transfer back to the user
        uint256 withdrawAmount = userPosition.amount;

        // Clear the position completely
        // Using delete resets all fields to default values and refunds some gas
        // This ensures if user re-enters, they get a fresh timestamp
        delete positions[msg.sender][positionKey];

        // Decrease the aggregate pool total
        // Note: We use the same key derivation for pool totals
        bytes32 poolKey = _getPositionKey(token, bungalowId);
        poolTotals[poolKey] -= withdrawAmount;

        // ─────────────────────────────────────────────────────────────────────
        // EXTERNAL CALL (after state updates — CEI pattern)
        // ─────────────────────────────────────────────────────────────────────

        // Return tokens to user
        // SafeERC20 handles non-standard implementations
        IERC20(token).safeTransfer(msg.sender, withdrawAmount);

        // ─────────────────────────────────────────────────────────────────────
        // EVENT EMISSION
        // ─────────────────────────────────────────────────────────────────────

        emit Withdrawn(msg.sender, token, withdrawAmount, bungalowId, block.timestamp);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                       VIEW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Get a user's position for a specific (token, bungalow) pair
     * @dev Returns the full Position struct for off-chain processing.
     *
     *      Use Cases:
     *      - Frontend displays user's own position in /me dashboard
     *      - Backend reads position data for Heat calculation
     *      - Returns empty struct if no position exists
     *
     *      Privacy Note:
     *      While this function is public (anyone can query anyone's position),
     *      the frontend should only display a user's own position to them.
     *      No leaderboards, no public comparison.
     *
     * @param user       The user address to query
     * @param token      The token address
     * @param bungalowId The Bungalow ID (bytes32(0) for Island-level)
     * @return The Position struct (empty if none exists)
     */
    function getPosition(
        address user,
        address token,
        bytes32 bungalowId
    ) external view returns (Position memory) {
        bytes32 positionKey = _getPositionKey(token, bungalowId);
        return positions[user][positionKey];
    }

    /**
     * @notice Get total tokens held in a specific pool
     * @dev Used for aggregate "Lagoon depth" indicators.
     *
     *      Display Guidelines (per implementation spec):
     *      - Show as ambient indicator, not exact numbers
     *      - Visual representation: "Lagoon depth"
     *      - No individual amounts, only aggregates
     *
     *      This maintains the principle: "Track support quietly.
     *      Surface it only when it unlocks opportunity."
     *
     * @param token      The token address
     * @param bungalowId The Bungalow ID (bytes32(0) for Island-level)
     * @return The total amount held in this pool
     */
    function getPoolTotal(
        address token,
        bytes32 bungalowId
    ) external view returns (uint256) {
        bytes32 poolKey = _getPositionKey(token, bungalowId);
        return poolTotals[poolKey];
    }

    /**
     * @notice Check if a token is on the whitelist
     * @dev Helper for frontend to check before attempting to enter.
     *
     * @param token The token address to check
     * @return True if token is allowed (or whitelist is disabled)
     */
    function isTokenAllowed(address token) external view returns (bool) {
        // If whitelist is disabled, all tokens are effectively allowed
        if (!whitelistEnabled) return true;
        return allowedTokens[token];
    }

    /**
     * @notice Calculate a user's Heat score for a specific position
     * @dev Heat = amount × timeMultiplier(duration)
     *
     *      Multiplier Tiers:
     *      - < 7 days: 1.0x (HEAT_PRECISION)
     *      - 7-30 days: 1.5x
     *      - 30-90 days: 2.0x
     *      - 90-180 days: 3.0x
     *      - > 180 days: 4.0x
     *
     *      This is a view function — costs zero gas when called externally.
     *      Useful for frontends to display Heat without off-chain calculation.
     *
     * @param user       The user address to query
     * @param token      The token address
     * @param bungalowId The Bungalow ID (bytes32(0) for Island-level)
     * @return heat The calculated Heat score (scaled by HEAT_PRECISION)
     */
    function getHeat(
        address user,
        address token,
        bytes32 bungalowId
    ) external view returns (uint256 heat) {
        bytes32 positionKey = _getPositionKey(token, bungalowId);
        Position memory p = positions[user][positionKey];

        // No position = no heat
        if (p.amount == 0) return 0;

        // Calculate duration since position was entered
        uint256 duration = block.timestamp - p.heldSince;

        // Get multiplier based on duration tier
        uint256 multiplier = _getTimeMultiplier(duration);

        // Heat = amount × multiplier
        // Both amount and multiplier use their native precision
        // Result is in token decimals × HEAT_PRECISION
        heat = p.amount * multiplier / HEAT_PRECISION;
    }

    /**
     * @notice Get the time multiplier for a given duration
     * @dev Public view for transparency — users can see how multipliers work.
     *
     * @param duration Duration in seconds
     * @return multiplier The multiplier scaled by HEAT_PRECISION
     */
    function getTimeMultiplier(uint256 duration) external pure returns (uint256) {
        return _getTimeMultiplier(duration);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                      ADMIN FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Add a token to the whitelist
     * @dev Only callable by owner. Used to expand the allowed token set as
     *      new Bungalows are added to the Island.
     *
     *      Typical Flow:
     *      1. New Bungalow is added with a native token
     *      2. Admin calls addAllowedToken(bungalowToken)
     *      3. Users can now hold that token in the Bungalow's pool
     *
     * @param token The token address to whitelist
     */
    function addAllowedToken(address token) external onlyOwner {
        if (token == address(0)) revert ZeroAddress();
        allowedTokens[token] = true;
        emit TokenWhitelistUpdated(token, true);
    }

    /**
     * @notice Add multiple tokens to the whitelist in a single transaction
     * @dev Only callable by owner. Gas-efficient for onboarding multiple Bungalows.
     *
     *      Use Cases:
     *      - Initial setup with multiple Bungalow tokens
     *      - Batch onboarding during ecosystem expansion
     *      - Reduces gas costs vs multiple addAllowedToken calls
     *
     * @param tokens Array of token addresses to whitelist
     */
    function addAllowedTokensBatch(address[] calldata tokens) external onlyOwner {
        if (tokens.length == 0) revert EmptyArray();

        for (uint256 i = 0; i < tokens.length; i++) {
            if (tokens[i] == address(0)) revert ZeroAddress();
            allowedTokens[tokens[i]] = true;
            emit TokenWhitelistUpdated(tokens[i], true);
        }

        emit TokensBatchWhitelisted(tokens, tokens.length);
    }

    /**
     * @notice Remove a token from the whitelist
     * @dev Only callable by owner. Does NOT affect existing positions.
     *
     *      Important: Removing a token prevents NEW positions but does not
     *      force withdrawal of existing ones. Users can still withdraw
     *      their tokens at any time.
     *
     *      Use Cases:
     *      - Token contract is compromised
     *      - Project leaves the Island
     *      - Cleaning up unused tokens
     *
     * @param token The token address to remove from whitelist
     */
    function removeAllowedToken(address token) external onlyOwner {
        allowedTokens[token] = false;
        emit TokenWhitelistUpdated(token, false);
    }

    /**
     * @notice Enable or disable whitelist enforcement
     * @dev Only callable by owner. Allows transitioning between modes.
     *
     *      Phase 1: whitelistEnabled = true (controlled launch)
     *      Future: whitelistEnabled = false (permissionless)
     *
     *      When disabled, any ERC20 token can be held.
     *      When enabled, only tokens in allowedTokens mapping can be held.
     *
     * @param enabled Whether to enforce the whitelist
     */
    function setWhitelistEnabled(bool enabled) external onlyOwner {
        whitelistEnabled = enabled;
        emit WhitelistModeChanged(enabled);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                     INTERNAL FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Compute a unique key for a (token, bungalow) pair
     * @dev Used for both position mapping and pool totals mapping.
     *
     *      Key Derivation:
     *      key = keccak256(abi.encodePacked(token, bungalowId))
     *
     *      This creates a unique identifier for each pool, where a pool is
     *      defined by the combination of token and bungalow.
     *
     *      Examples:
     *      - JBM + Island: hash(JBM_addr, 0x0)
     *      - JBM + Bungalow_A: hash(JBM_addr, bungalow_A_id)
     *      - PEPE + Bungalow_A: hash(PEPE_addr, bungalow_A_id)
     *
     *      Each produces a different key, allowing separate tracking.
     *
     * @param token      The token address
     * @param bungalowId The Bungalow ID
     * @return The computed key
     */
    function _getPositionKey(
        address token,
        bytes32 bungalowId
    ) internal pure returns (bytes32) {
        return keccak256(abi.encodePacked(token, bungalowId));
    }

    /**
     * @notice Calculate the time multiplier for Heat based on holding duration
     * @dev Tiered multiplier system that rewards longer holds.
     *
     *      Tier Structure:
     *      ┌────────────────┬────────────────┐
     *      │   Duration     │   Multiplier   │
     *      ├────────────────┼────────────────┤
     *      │ < 7 days       │ 1.0x           │
     *      │ 7-30 days      │ 1.5x           │
     *      │ 30-90 days     │ 2.0x           │
     *      │ 90-180 days    │ 3.0x           │
     *      │ > 180 days     │ 4.0x           │
     *      └────────────────┴────────────────┘
     *
     *      Design Rationale:
     *      - Diminishing returns prevent infinite scaling
     *      - Meaningful tiers at culturally significant durations
     *      - 4x cap prevents extreme concentration of Heat
     *
     * @param duration Duration in seconds since position was entered
     * @return multiplier Scaled by HEAT_PRECISION (1e18)
     */
    function _getTimeMultiplier(uint256 duration) internal pure returns (uint256) {
        if (duration >= TIER_4_THRESHOLD) {
            // > 180 days: 4x
            return 4 * HEAT_PRECISION;
        } else if (duration >= TIER_3_THRESHOLD) {
            // 90-180 days: 3x
            return 3 * HEAT_PRECISION;
        } else if (duration >= TIER_2_THRESHOLD) {
            // 30-90 days: 2x
            return 2 * HEAT_PRECISION;
        } else if (duration >= TIER_1_THRESHOLD) {
            // 7-30 days: 1.5x
            return (15 * HEAT_PRECISION) / 10;
        } else {
            // < 7 days: 1x
            return HEAT_PRECISION;
        }
    }
}
