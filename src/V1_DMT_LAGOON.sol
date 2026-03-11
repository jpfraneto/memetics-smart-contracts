// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * ╔═══════════════════════════════════════════════════════════════════════════════════════════════╗
 * ║                                                                                               ║
 * ║                              JUNGLE BAY ISLAND — DMT LAGOON V1                                ║
 * ║                                                                                               ║
 * ║                                   "Built for staying power."                                  ║
 * ║                                                                                               ║
 * ╚═══════════════════════════════════════════════════════════════════════════════════════════════╝
 *
 * @title DMTLagoonV1
 * @author Jungle Bay Island
 * @notice Permissionless bungalow system with onchain messaging and Heat mechanics
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *                                           OVERVIEW
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *
 * V1 evolves the Lagoon into a permissionless social layer where:
 *
 * - Anyone can create a Bungalow representing a token/collection on any chain
 * - Users write messages (<280 chars) on Bungalow walls by burning JBM tokens
 * - Heat (0-100°) accumulates from burning, creating, and contributing
 * - All communication is onchain, optionally relayed via NET protocol
 *
 * User Roles:
 * - Visitor: Default state, can browse
 * - Artist: Can contribute to bungalows (auto-assigned on first contribution)
 * - Bungalow Maintainer: Creator of a bungalow (auto-assigned on creation)
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *                                        HEAT MECHANICS
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 *
 *      ┌────────────────┬───────────────────────────────────────────────────────────────┐
 *      │   Heat Level   │   Description                                                 │
 *      ├────────────────┼───────────────────────────────────────────────────────────────┤
 *      │ 0–20°          │ Tourist — Minimal engagement                                  │
 *      │ 21–35°         │ Enjoyoor — Starting to contribute                             │
 *      │ 36–69°         │ Bricked Up — Regular contributor                              │
 *      │ 70–85°         │ Home Team — Significant presence                              │
 *      │ 86–100°        │ Memetic Sorcerer — Maximum heat, cultural pillar              │
 *      └────────────────┴───────────────────────────────────────────────────────────────┘
 *
 * Heat is calculated from:
 * - JBM burned when posting messages (primary contributor)
 * - Bungalows created and maintained
 * - Diversity of bungalows contributed to
 * - Recency of activity
 *
 * ═══════════════════════════════════════════════════════════════════════════════════════════════
 */

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @notice Interface for NET Protocol messaging
 * @dev NET contract at 0x00000000B24D62781dB359b07880a105cD0b64e6 on Base
 */
interface INet {
    function sendMessage(string calldata text, string calldata topic, bytes calldata data) external;
    function sendMessageViaApp(address sender, string calldata text, string calldata topic, bytes calldata data) external;
}

/**
 * @notice Interface for burnable ERC20 tokens
 */
interface IERC20Burnable is IERC20 {
    function burn(uint256 amount) external;
    function burnFrom(address account, uint256 amount) external;
}

contract DMTLagoonV1 is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                          CONSTANTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /// @notice Maximum message length (Twitter-style limit)
    uint256 public constant MAX_MESSAGE_LENGTH = 280;

    /// @notice Maximum bungalow name length
    uint256 public constant MAX_NAME_LENGTH = 64;

    /// @notice Maximum chain name length
    uint256 public constant MAX_CHAIN_LENGTH = 32;

    /// @notice Precision for heat calculations
    uint256 public constant HEAT_PRECISION = 1e18;

    /// @notice Maximum heat score (100 degrees)
    uint256 public constant MAX_HEAT = 100;

    /// @notice NET Protocol contract address on Base
    address public constant NET_PROTOCOL = 0x00000000B24D62781dB359b07880a105cD0b64e6;

    /// @notice NET topic for Jungle Bay messages
    string public constant NET_TOPIC = "junglebay";

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                           ENUMS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /// @notice User roles in the ecosystem
    enum UserRole {
        Visitor,            // Default, can browse
        Artist,             // Has contributed to bungalows
        BungalowMaintainer  // Has created at least one bungalow
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                           STRUCTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Represents a Bungalow - a representation of a token/collection from any chain
     * @param id Unique identifier
     * @param creator Address that created this bungalow
     * @param chainName Name of the blockchain (e.g., "solana", "ethereum", "base")
     * @param tokenAddress Address/identifier of the token on that chain
     * @param imageURI Core image URI (IPFS, HTTP, etc.)
     * @param name Human-readable name
     * @param createdAt Timestamp of creation
     * @param messageCount Total messages posted to this bungalow
     * @param active Whether the bungalow is active
     */
    struct Bungalow {
        uint256 id;
        address creator;
        string chainName;
        string tokenAddress;
        string imageURI;
        string name;
        uint256 createdAt;
        uint256 messageCount;
        bool active;
    }

    /**
     * @notice A message posted to a bungalow wall
     * @param id Unique message ID
     * @param bungalowId Which bungalow this was posted to
     * @param author Who wrote this message
     * @param content The message content (<280 chars)
     * @param timestamp When it was posted
     * @param jbmBurned How much JBM was burned to post this
     */
    struct Message {
        uint256 id;
        uint256 bungalowId;
        address author;
        string content;
        uint256 timestamp;
        uint256 jbmBurned;
    }

    /**
     * @notice Tracks a user's activity and contributions
     * @param totalJbmBurned Lifetime JBM burned by this user
     * @param bungalowsCreated Number of bungalows created
     * @param messagesWritten Total messages written
     * @param uniqueBungalowsContributed Number of unique bungalows contributed to
     * @param lastActivityTimestamp Last time user was active
     * @param role Current role in the ecosystem
     */
    struct UserStats {
        uint256 totalJbmBurned;
        uint256 bungalowsCreated;
        uint256 messagesWritten;
        uint256 uniqueBungalowsContributed;
        uint256 lastActivityTimestamp;
        UserRole role;
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                        STATE VARIABLES
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /// @notice JBM token address (burned for posting)
    IERC20Burnable public immutable jbmToken;

    /// @notice Amount of JBM required to post a message
    uint256 public jbmCostPerMessage;

    /// @notice Amount of JBM required to create a bungalow (optional, can be 0)
    uint256 public jbmCostPerBungalow;

    /// @notice Whether NET protocol integration is enabled
    bool public netEnabled;

    /// @notice Counter for bungalow IDs
    uint256 public bungalowCount;

    /// @notice Counter for message IDs
    uint256 public messageCount;

    /// @notice Total JBM burned across all users
    uint256 public totalJbmBurned;

    /// @notice Mapping from bungalow ID to Bungalow struct
    mapping(uint256 => Bungalow) public bungalows;

    /// @notice Mapping from message ID to Message struct
    mapping(uint256 => Message) public messages;

    /// @notice Mapping from user address to their stats
    mapping(address => UserStats) public userStats;

    /// @notice Mapping to check if user has contributed to a specific bungalow
    /// @dev user => bungalowId => hasContributed
    mapping(address => mapping(uint256 => bool)) public hasContributedTo;

    /// @notice Mapping to track bungalows created by a user
    /// @dev user => array of bungalow IDs
    mapping(address => uint256[]) public userBungalows;

    /// @notice Mapping to track messages on a bungalow
    /// @dev bungalowId => array of message IDs
    mapping(uint256 => uint256[]) public bungalowMessages;

    /// @notice Mapping to prevent duplicate bungalows for same chain+token
    /// @dev keccak256(chainName, tokenAddress) => bungalowId (0 if not exists)
    mapping(bytes32 => uint256) public bungalowByChainToken;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                           EVENTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    event BungalowCreated(
        uint256 indexed bungalowId,
        address indexed creator,
        string chainName,
        string tokenAddress,
        string name,
        uint256 timestamp
    );

    event MessagePosted(
        uint256 indexed messageId,
        uint256 indexed bungalowId,
        address indexed author,
        string content,
        uint256 jbmBurned,
        uint256 timestamp
    );

    event MessageRelayedToNet(
        uint256 indexed messageId,
        uint256 indexed bungalowId,
        address indexed author
    );

    event UserRoleUpdated(
        address indexed user,
        UserRole oldRole,
        UserRole newRole
    );

    event HeatUpdated(
        address indexed user,
        uint256 newHeat
    );

    event JbmCostUpdated(
        uint256 newMessageCost,
        uint256 newBungalowCost
    );

    event NetEnabledUpdated(bool enabled);

    event BungalowStatusUpdated(uint256 indexed bungalowId, bool active);

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                           ERRORS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    error MessageTooLong(uint256 length, uint256 max);
    error NameTooLong(uint256 length, uint256 max);
    error ChainNameTooLong(uint256 length, uint256 max);
    error EmptyString();
    error BungalowNotFound(uint256 bungalowId);
    error BungalowNotActive(uint256 bungalowId);
    error BungalowAlreadyExists(string chainName, string tokenAddress);
    error InsufficientJbmBalance(uint256 required, uint256 available);
    error InsufficientJbmAllowance(uint256 required, uint256 allowance);
    error ZeroAddress();
    error NotBungalowCreator(uint256 bungalowId, address caller);

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                         CONSTRUCTOR
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Initialize the DMT Lagoon V1 contract
     * @param _owner Contract owner address
     * @param _jbmToken JBM token address for burning
     * @param _jbmCostPerMessage Cost in JBM to post a message
     * @param _jbmCostPerBungalow Cost in JBM to create a bungalow (can be 0)
     */
    constructor(
        address _owner,
        address _jbmToken,
        uint256 _jbmCostPerMessage,
        uint256 _jbmCostPerBungalow
    ) Ownable(_owner) {
        if (_jbmToken == address(0)) revert ZeroAddress();

        jbmToken = IERC20Burnable(_jbmToken);
        jbmCostPerMessage = _jbmCostPerMessage;
        jbmCostPerBungalow = _jbmCostPerBungalow;
        netEnabled = true; // Enable NET protocol by default
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                      CORE FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Create a new bungalow representing a token/collection from any chain
     * @dev Permissionless - anyone can create a bungalow
     * @param chainName The blockchain name (e.g., "solana", "ethereum", "base", "bitcoin")
     * @param tokenAddress The token/collection address on that chain
     * @param imageURI Core image for the bungalow
     * @param name Human-readable name for the bungalow
     * @return bungalowId The ID of the newly created bungalow
     */
    function createBungalow(
        string calldata chainName,
        string calldata tokenAddress,
        string calldata imageURI,
        string calldata name
    ) external nonReentrant returns (uint256 bungalowId) {
        // Validate inputs
        if (bytes(chainName).length == 0) revert EmptyString();
        if (bytes(tokenAddress).length == 0) revert EmptyString();
        if (bytes(imageURI).length == 0) revert EmptyString();
        if (bytes(name).length == 0) revert EmptyString();

        if (bytes(chainName).length > MAX_CHAIN_LENGTH) {
            revert ChainNameTooLong(bytes(chainName).length, MAX_CHAIN_LENGTH);
        }
        if (bytes(name).length > MAX_NAME_LENGTH) {
            revert NameTooLong(bytes(name).length, MAX_NAME_LENGTH);
        }

        // Check for duplicate bungalow
        bytes32 chainTokenKey = keccak256(abi.encodePacked(chainName, tokenAddress));
        if (bungalowByChainToken[chainTokenKey] != 0) {
            revert BungalowAlreadyExists(chainName, tokenAddress);
        }

        // Handle JBM cost if any
        if (jbmCostPerBungalow > 0) {
            _burnJbm(msg.sender, jbmCostPerBungalow);
        }

        // Create bungalow
        bungalowCount++;
        bungalowId = bungalowCount;

        bungalows[bungalowId] = Bungalow({
            id: bungalowId,
            creator: msg.sender,
            chainName: chainName,
            tokenAddress: tokenAddress,
            imageURI: imageURI,
            name: name,
            createdAt: block.timestamp,
            messageCount: 0,
            active: true
        });

        // Register chain+token mapping
        bungalowByChainToken[chainTokenKey] = bungalowId;

        // Update user stats
        UserStats storage stats = userStats[msg.sender];
        stats.bungalowsCreated++;
        stats.lastActivityTimestamp = block.timestamp;

        // Upgrade role to BungalowMaintainer if not already
        if (stats.role != UserRole.BungalowMaintainer) {
            UserRole oldRole = stats.role;
            stats.role = UserRole.BungalowMaintainer;
            emit UserRoleUpdated(msg.sender, oldRole, UserRole.BungalowMaintainer);
        }

        // Track user's bungalows
        userBungalows[msg.sender].push(bungalowId);

        emit BungalowCreated(
            bungalowId,
            msg.sender,
            chainName,
            tokenAddress,
            name,
            block.timestamp
        );

        // Emit heat update
        emit HeatUpdated(msg.sender, getHeat(msg.sender));
    }

    /**
     * @notice Post a message to a bungalow wall
     * @dev Burns JBM tokens as cost for posting
     * @param bungalowId The bungalow to post to
     * @param content The message content (max 280 characters)
     * @return messageId The ID of the posted message
     */
    function postMessage(
        uint256 bungalowId,
        string calldata content
    ) external nonReentrant returns (uint256 messageId) {
        // Validate bungalow exists and is active
        Bungalow storage bungalow = bungalows[bungalowId];
        if (bungalow.id == 0) revert BungalowNotFound(bungalowId);
        if (!bungalow.active) revert BungalowNotActive(bungalowId);

        // Validate message
        if (bytes(content).length == 0) revert EmptyString();
        if (bytes(content).length > MAX_MESSAGE_LENGTH) {
            revert MessageTooLong(bytes(content).length, MAX_MESSAGE_LENGTH);
        }

        // Burn JBM
        uint256 burnAmount = jbmCostPerMessage;
        if (burnAmount > 0) {
            _burnJbm(msg.sender, burnAmount);
        }

        // Create message
        messageCount++;
        messageId = messageCount;

        messages[messageId] = Message({
            id: messageId,
            bungalowId: bungalowId,
            author: msg.sender,
            content: content,
            timestamp: block.timestamp,
            jbmBurned: burnAmount
        });

        // Update bungalow message count
        bungalow.messageCount++;
        bungalowMessages[bungalowId].push(messageId);

        // Update user stats
        UserStats storage stats = userStats[msg.sender];
        stats.totalJbmBurned += burnAmount;
        stats.messagesWritten++;
        stats.lastActivityTimestamp = block.timestamp;

        // Track unique bungalow contributions
        if (!hasContributedTo[msg.sender][bungalowId]) {
            hasContributedTo[msg.sender][bungalowId] = true;
            stats.uniqueBungalowsContributed++;
        }

        // Upgrade role to Artist if Visitor
        if (stats.role == UserRole.Visitor) {
            stats.role = UserRole.Artist;
            emit UserRoleUpdated(msg.sender, UserRole.Visitor, UserRole.Artist);
        }

        // Update global burn counter
        totalJbmBurned += burnAmount;

        emit MessagePosted(
            messageId,
            bungalowId,
            msg.sender,
            content,
            burnAmount,
            block.timestamp
        );

        // Relay to NET protocol if enabled
        if (netEnabled) {
            _relayToNet(messageId, bungalowId, content);
        }

        // Emit heat update
        emit HeatUpdated(msg.sender, getHeat(msg.sender));
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                       VIEW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Calculate a user's Heat score (0-100)
     * @dev Heat is calculated from multiple factors:
     *      - JBM burned (primary factor)
     *      - Bungalows created
     *      - Unique bungalows contributed to
     *      - Activity recency
     *
     * @param user The user address to calculate heat for
     * @return heat The heat score (0-100)
     */
    function getHeat(address user) public view returns (uint256 heat) {
        UserStats memory stats = userStats[user];

        // No activity = no heat
        if (stats.lastActivityTimestamp == 0) return 0;

        // Component 1: JBM Burned (up to 40 points)
        // Scale: 1000 JBM burned = 40 points (assuming 18 decimals)
        uint256 burnPoints = _calculateBurnPoints(stats.totalJbmBurned);

        // Component 2: Bungalows Created (up to 20 points)
        // Scale: 5 bungalows = 20 points
        uint256 bungalowPoints = _min(stats.bungalowsCreated * 4, 20);

        // Component 3: Unique Bungalows Contributed To (up to 25 points)
        // Scale: 10 unique bungalows = 25 points
        uint256 diversityPoints = _min((stats.uniqueBungalowsContributed * 25) / 10, 25);

        // Component 4: Activity Recency (up to 15 points)
        // Full points if active in last 7 days, decreasing after
        uint256 recencyPoints = _calculateRecencyPoints(stats.lastActivityTimestamp);

        // Sum all components (max 100)
        heat = _min(burnPoints + bungalowPoints + diversityPoints + recencyPoints, MAX_HEAT);
    }

    /**
     * @notice Get a user's role
     * @param user The user address
     * @return The user's current role
     */
    function getUserRole(address user) external view returns (UserRole) {
        return userStats[user].role;
    }

    /**
     * @notice Get full user stats
     * @param user The user address
     * @return The user's stats struct
     */
    function getUserStats(address user) external view returns (UserStats memory) {
        return userStats[user];
    }

    /**
     * @notice Get a bungalow by ID
     * @param bungalowId The bungalow ID
     * @return The bungalow struct
     */
    function getBungalow(uint256 bungalowId) external view returns (Bungalow memory) {
        return bungalows[bungalowId];
    }

    /**
     * @notice Get a message by ID
     * @param messageId The message ID
     * @return The message struct
     */
    function getMessage(uint256 messageId) external view returns (Message memory) {
        return messages[messageId];
    }

    /**
     * @notice Get all bungalows created by a user
     * @param user The user address
     * @return Array of bungalow IDs
     */
    function getUserBungalows(address user) external view returns (uint256[] memory) {
        return userBungalows[user];
    }

    /**
     * @notice Get messages for a bungalow with pagination
     * @param bungalowId The bungalow ID
     * @param offset Starting index
     * @param limit Maximum messages to return
     * @return messageIds Array of message IDs
     */
    function getBungalowMessages(
        uint256 bungalowId,
        uint256 offset,
        uint256 limit
    ) external view returns (uint256[] memory messageIds) {
        uint256[] storage allMessages = bungalowMessages[bungalowId];
        uint256 total = allMessages.length;

        if (offset >= total) {
            return new uint256[](0);
        }

        uint256 end = _min(offset + limit, total);
        uint256 resultLength = end - offset;
        messageIds = new uint256[](resultLength);

        for (uint256 i = 0; i < resultLength; i++) {
            messageIds[i] = allMessages[offset + i];
        }
    }

    /**
     * @notice Get bungalow ID by chain and token address
     * @param chainName The blockchain name
     * @param tokenAddress The token address
     * @return bungalowId (0 if not found)
     */
    function getBungalowByChainToken(
        string calldata chainName,
        string calldata tokenAddress
    ) external view returns (uint256) {
        bytes32 key = keccak256(abi.encodePacked(chainName, tokenAddress));
        return bungalowByChainToken[key];
    }

    /**
     * @notice Check if a user has contributed to a bungalow
     * @param user The user address
     * @param bungalowId The bungalow ID
     * @return True if user has contributed
     */
    function hasUserContributedTo(address user, uint256 bungalowId) external view returns (bool) {
        return hasContributedTo[user][bungalowId];
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                      ADMIN FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Update JBM costs for messaging and bungalow creation
     * @param _messageCost New cost per message
     * @param _bungalowCost New cost per bungalow
     */
    function setJbmCosts(uint256 _messageCost, uint256 _bungalowCost) external onlyOwner {
        jbmCostPerMessage = _messageCost;
        jbmCostPerBungalow = _bungalowCost;
        emit JbmCostUpdated(_messageCost, _bungalowCost);
    }

    /**
     * @notice Enable or disable NET protocol integration
     * @param enabled Whether NET should be enabled
     */
    function setNetEnabled(bool enabled) external onlyOwner {
        netEnabled = enabled;
        emit NetEnabledUpdated(enabled);
    }

    /**
     * @notice Deactivate a bungalow (emergency only)
     * @dev Only owner can deactivate. Creator can still post.
     * @param bungalowId The bungalow to deactivate
     */
    function setBungalowStatus(uint256 bungalowId, bool active) external onlyOwner {
        if (bungalows[bungalowId].id == 0) revert BungalowNotFound(bungalowId);
        bungalows[bungalowId].active = active;
        emit BungalowStatusUpdated(bungalowId, active);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    BUNGALOW MAINTAINER FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Update bungalow image (only creator)
     * @param bungalowId The bungalow ID
     * @param newImageURI The new image URI
     */
    function updateBungalowImage(uint256 bungalowId, string calldata newImageURI) external {
        Bungalow storage bungalow = bungalows[bungalowId];
        if (bungalow.id == 0) revert BungalowNotFound(bungalowId);
        if (bungalow.creator != msg.sender) revert NotBungalowCreator(bungalowId, msg.sender);
        if (bytes(newImageURI).length == 0) revert EmptyString();

        bungalow.imageURI = newImageURI;
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                     INTERNAL FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Internal function to burn JBM tokens
     * @param from Address to burn from
     * @param amount Amount to burn
     */
    function _burnJbm(address from, uint256 amount) internal {
        uint256 balance = jbmToken.balanceOf(from);
        if (balance < amount) {
            revert InsufficientJbmBalance(amount, balance);
        }

        uint256 allowance = jbmToken.allowance(from, address(this));
        if (allowance < amount) {
            revert InsufficientJbmAllowance(amount, allowance);
        }

        // Transfer to this contract then burn
        // This pattern works with standard ERC20Burnable
        // Using SafeERC20 for proper return value handling
        IERC20(address(jbmToken)).safeTransferFrom(from, address(this), amount);
        jbmToken.burn(amount);
    }

    /**
     * @notice Relay message to NET protocol
     * @param messageId The message ID
     * @param bungalowId The bungalow ID
     * @param content The message content
     */
    function _relayToNet(uint256 messageId, uint256 bungalowId, string memory content) internal {
        // Check if NET protocol contract exists (has code)
        // This prevents "call to non-contract address" errors
        uint256 codeSize;
        address netAddr = NET_PROTOCOL;
        assembly {
            codeSize := extcodesize(netAddr)
        }

        if (codeSize == 0) {
            // No contract at NET address - skip relay
            return;
        }

        // Try to send to NET protocol - don't revert if it fails
        try INet(NET_PROTOCOL).sendMessageViaApp(
            msg.sender,
            content,
            NET_TOPIC,
            abi.encode(messageId, bungalowId)
        ) {
            emit MessageRelayedToNet(messageId, bungalowId, msg.sender);
        } catch {
            // NET relay failed - message is still stored onchain
            // This could happen if NET contract changes or is unavailable
        }
    }

    /**
     * @notice Calculate burn points component of heat
     * @dev Logarithmic scaling to prevent whale dominance
     * @param totalBurned Total JBM burned by user
     * @return points Heat points from burning (0-40)
     */
    function _calculateBurnPoints(uint256 totalBurned) internal pure returns (uint256 points) {
        if (totalBurned == 0) return 0;

        // Scale: logarithmic to give diminishing returns
        // First 100 JBM (18 decimals) = 10 points
        // First 500 JBM = 20 points
        // First 1000 JBM = 30 points
        // 2000+ JBM = 40 points (max)

        uint256 scaled = totalBurned / 1e18; // Convert to whole tokens

        if (scaled >= 2000) return 40;
        if (scaled >= 1000) return 30 + ((scaled - 1000) * 10) / 1000;
        if (scaled >= 500) return 20 + ((scaled - 500) * 10) / 500;
        if (scaled >= 100) return 10 + ((scaled - 100) * 10) / 400;
        return (scaled * 10) / 100;
    }

    /**
     * @notice Calculate recency points component of heat
     * @param lastActivity Timestamp of last activity
     * @return points Heat points from recency (0-15)
     */
    function _calculateRecencyPoints(uint256 lastActivity) internal view returns (uint256 points) {
        if (lastActivity == 0) return 0;

        uint256 elapsed = block.timestamp - lastActivity;

        // Full 15 points if active in last 7 days
        if (elapsed <= 7 days) return 15;

        // 10 points if active in last 30 days
        if (elapsed <= 30 days) return 10;

        // 5 points if active in last 90 days
        if (elapsed <= 90 days) return 5;

        // 2 points if active in last 180 days
        if (elapsed <= 180 days) return 2;

        // 0 points if inactive for more than 180 days
        return 0;
    }

    /**
     * @notice Minimum of two values
     */
    function _min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }
}
