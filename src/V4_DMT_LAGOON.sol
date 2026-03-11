// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * ╔═══════════════════════════════════════════════════════════════════════════════════════════════╗
 * ║                                                                                               ║
 * ║                                    JUNGLE BAY ISLAND V4                                       ║
 * ║                                                                                               ║
 * ║                    "Protocol-level infrastructure for the appcoin ecosystem."                 ║
 * ║                                                                                               ║
 * ║                                   Built for humans and agents.                                ║
 * ║                                                                                               ║
 * ╚═══════════════════════════════════════════════════════════════════════════════════════════════╝
 *
 * @title JungleBayIslandV4
 * @author Jungle Bay Island
 * @notice Permissionless bungalow registry with ownership verification, dual-token payments,
 *         12 prime spot auctions, and AI-assisted content updates via Bayla signatures.
 * 
 * @dev Key changes from V3:
 *      - Ownership verification via Clanker token admin() (for Base tokens on same chain)
 *      - Dual payment: 50% JBM + 50% native token → DMT Lagoon treasury
 *      - Burn/Hodl toggle for payment tokens (default: hodl for emergent island economics)
 *      - IPFS hash for full HTML/React content instead of just imageURI
 *      - 12 Prime Spots weekly auction with automatic refunds for outbid users
 *      - Bayla signature system for AI-assisted content updates
 *      - Cross-chain payment support via Daimo Pay (handled off-chain, verified on-chain)
 *      - Heat mechanics preserved from V3
 */

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

/**
 * @dev Interface for Clanker tokens to verify ownership
 *      Works for tokens deployed via Clanker factory on Base
 */
interface IClankerToken {
    function admin() external view returns (address);
    function originalAdmin() external view returns (address);
}

/**
 * @dev Interface for burnable tokens
 */
interface IERC20Burnable is IERC20 {
    function burn(uint256 amount) external;
}

/**
 * @dev Interface for Net Protocol messaging
 */
interface INet {
    struct Message {
        address app;
        address sender;
        uint256 timestamp;
        bytes data;
        string text;
        string topic;
    }

    function sendMessageViaApp(
        address sender,
        string calldata text,
        string calldata topic,
        bytes calldata data
    ) external;

    function getMessage(uint256 idx) external view returns (Message memory);
    function getMessageForAppTopic(uint256 idx, address app, string calldata topic) external view returns (Message memory);
    function getMessagesInRangeForAppTopic(uint256 startIdx, uint256 endIdx, address app, string calldata topic) external view returns (Message[] memory);
    function getTotalMessagesForAppTopicCount(address app, string calldata topic) external view returns (uint256);
}

contract JungleBayIslandV4 is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;
    using ECDSA for bytes32;
    using MessageHashUtils for bytes32;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                        CONSTANTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    uint256 public constant MAX_NAME_LENGTH = 64;
    uint256 public constant MAX_CHAIN_LENGTH = 32;
    uint256 public constant MAX_HEAT = 100;
    uint256 public constant PRIME_SPOTS_COUNT = 12;
    uint256 public constant AUCTION_DURATION = 7 days;
    
    /// @notice Net Protocol contract address (same on all EVM chains)
    address public constant NET = 0x00000000B24D62781dB359b07880a105cD0b64e6;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                         STRUCTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    struct Bungalow {
        uint256 id;
        address owner;              // The verified owner (token admin or fee recipient)
        string chain;               // Chain identifier (e.g., "base", "ethereum", "solana")
        string tokenAddress;        // Token contract address as string (works cross-chain)
        string ipfsHash;            // IPFS hash pointing to HTML code
        string name;
        uint256 createdAt;
        uint256 lastUpdated;
        bool active;
        uint256 jbmPaid;            // Amount of JBM paid for this bungalow
        uint256 nativeTokenPaid;    // Amount of native token paid
    }

    struct PrimeSpot {
        uint256 bungalowId;         // 0 if empty
        address bidder;             // Current highest bidder
        uint256 bidAmount;          // In JBM tokens
        uint256 auctionStart;       // When current auction period started
    }

    struct UserStats {
        uint256 totalJbmSpent;      // Changed from burned - now tracks spent
        uint256 bungalowsCreated;
        uint256 lastActivityTimestamp;
    }

    struct BungalowInput {
        string chain;
        string tokenAddress;
        string ipfsHash;
        string name;
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                     STATE VARIABLES
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /// @notice The JBM token used for payments
    IERC20 public immutable jbmToken;
    
    /// @notice Treasury address (DMT Lagoon) - receives all payments when not burning
    address public treasury;
    
    /// @notice Bayla's signing address for content update authorization
    address public baylaSigner;
    
    /// @notice Toggle: true = burn tokens, false = send to treasury (default: false/hodl)
    bool public burnMode;
    
    /// @notice Nonces for Bayla signatures to prevent replay
    mapping(uint256 => uint256) public bungalowNonces;

    uint256 public bungalowCount;
    uint256 public totalJbmCollected;

    mapping(uint256 => Bungalow) public bungalows;
    mapping(address => UserStats) public userStats;
    mapping(address => uint256[]) public userBungalows;
    mapping(bytes32 => uint256) public bungalowByChainToken;
    
    /// @notice The 12 prime spots on the main island
    mapping(uint8 => PrimeSpot) public primeSpots;
    
    /// @notice Pending refunds for outbid users
    mapping(address => uint256) public pendingRefunds;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                         EVENTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    event BungalowCreated(
        uint256 indexed bungalowId,
        address indexed owner,
        string chain,
        string tokenAddress,
        string name,
        string topic,
        uint256 jbmPaid,
        uint256 nativeTokenPaid,
        uint256 timestamp
    );

    event BungalowContentUpdated(
        uint256 indexed bungalowId,
        string oldIpfsHash,
        string newIpfsHash,
        uint256 timestamp
    );

    event BungalowOwnershipTransferred(
        uint256 indexed bungalowId,
        address indexed previousOwner,
        address indexed newOwner
    );

    event BungalowStatusChanged(uint256 indexed bungalowId, bool active);
    
    event PrimeSpotBid(
        uint8 indexed spotId,
        uint256 indexed bungalowId,
        address indexed bidder,
        uint256 bidAmount,
        uint256 auctionEnds
    );

    event PrimeSpotWon(
        uint8 indexed spotId,
        uint256 indexed bungalowId,
        address indexed winner,
        uint256 winningBid
    );

    event RefundClaimed(address indexed user, uint256 amount);
    event BurnModeToggled(bool burnMode);
    event TreasuryUpdated(address indexed newTreasury);
    event BaylaSignerUpdated(address indexed newSigner);
    event MessageSentToNet(address indexed sender, string topic, string text);

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                         ERRORS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    error EmptyString();
    error NameTooLong();
    error ChainTooLong();
    error BungalowNotFound();
    error BungalowAlreadyExists();
    error InsufficientBalance();
    error InsufficientAllowance();
    error ZeroAddress();
    error NotBungalowOwner();
    error BungalowNotActive();
    error InvalidSignature();
    error SignatureExpired();
    error InvalidNonce();
    error InvalidSpotId();
    error BidTooLow();
    error NoBungalowForBid();
    error NoRefundAvailable();
    error NotTokenAdmin();
    error AuctionStillActive();

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                       CONSTRUCTOR
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    constructor(
        address _owner,
        address _jbmToken,
        address _treasury,
        address _baylaSigner
    ) Ownable(_owner) {
        if (_jbmToken == address(0)) revert ZeroAddress();
        if (_treasury == address(0)) revert ZeroAddress();
        if (_baylaSigner == address(0)) revert ZeroAddress();
        
        jbmToken = IERC20(_jbmToken);
        treasury = _treasury;
        baylaSigner = _baylaSigner;
        burnMode = false; // Default: hodl tokens in treasury for emergent island economics
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                   BUNGALOW CREATION
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Create a bungalow for a token you own (same-chain verification)
     * @dev For Base Clanker tokens, verifies msg.sender is the token's admin()
     * @param tokenAddress The token contract address on this chain
     * @param ipfsHash IPFS hash pointing to the bungalow HTML/React content
     * @param name Display name for the bungalow
     * @param jbmAmount Amount of JBM to pay (should be ~50% of total cost)
     * @param nativeTokenAmount Amount of native token to pay (should be ~50% of total cost)
     */
    function createBungalowSameChain(
        address tokenAddress,
        string calldata ipfsHash,
        string calldata name,
        uint256 jbmAmount,
        uint256 nativeTokenAmount
    ) external nonReentrant returns (uint256) {
        // Verify ownership via Clanker admin()
        address tokenAdmin = IClankerToken(tokenAddress).admin();
        if (msg.sender != tokenAdmin) revert NotTokenAdmin();
        
        // Get chain identifier
        string memory chain = _getChainName();
        string memory tokenAddrStr = _addressToString(tokenAddress);
        
        return _createBungalow(
            msg.sender,
            chain,
            tokenAddrStr,
            ipfsHash,
            name,
            jbmAmount,
            nativeTokenAmount,
            tokenAddress
        );
    }

    /**
     * @notice Create a bungalow for a cross-chain token (signature-based verification)
     * @dev Payment handled via Daimo Pay off-chain, this records the bungalow on-chain
     *      Bayla verifies ownership off-chain and provides signature
     * @param chain Chain identifier (e.g., "solana", "ethereum")
     * @param tokenAddress Token address as string
     * @param ipfsHash IPFS hash pointing to the bungalow content
     * @param name Display name for the bungalow
     * @param jbmAmount Amount of JBM being paid
     * @param nativeTokenAmount Amount of native token being paid (in USD value for cross-chain)
     * @param signature Bayla's signature authorizing this creation
     * @param deadline Signature expiration timestamp
     */
    function createBungalowCrossChain(
        string calldata chain,
        string calldata tokenAddress,
        string calldata ipfsHash,
        string calldata name,
        uint256 jbmAmount,
        uint256 nativeTokenAmount,
        bytes calldata signature,
        uint256 deadline
    ) external nonReentrant returns (uint256) {
        if (block.timestamp > deadline) revert SignatureExpired();
        
        // Verify Bayla's signature
        bytes32 messageHash = keccak256(abi.encodePacked(
            msg.sender,
            chain,
            tokenAddress,
            ipfsHash,
            name,
            jbmAmount,
            nativeTokenAmount,
            deadline,
            block.chainid
        ));
        
        bytes32 ethSignedHash = messageHash.toEthSignedMessageHash();
        address recoveredSigner = ethSignedHash.recover(signature);
        
        if (recoveredSigner != baylaSigner) revert InvalidSignature();
        
        return _createBungalow(
            msg.sender,
            chain,
            tokenAddress,
            ipfsHash,
            name,
            jbmAmount,
            nativeTokenAmount,
            address(0) // No same-chain token transfer for cross-chain
        );
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                   BUNGALOW CONTENT UPDATES
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Update bungalow content using Bayla's signature
     * @dev Only the bungalow owner can update, and must have Bayla's authorization
     *      This is the ONLY way to update content - through conversation with Bayla
     * @param bungalowId The bungalow to update
     * @param newIpfsHash New IPFS hash for the content
     * @param signature Bayla's signature authorizing this update
     * @param deadline Signature expiration timestamp
     */
    function updateBungalowContent(
        uint256 bungalowId,
        string calldata newIpfsHash,
        bytes calldata signature,
        uint256 deadline
    ) external nonReentrant {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();
        if (msg.sender != b.owner) revert NotBungalowOwner();
        if (block.timestamp > deadline) revert SignatureExpired();
        if (bytes(newIpfsHash).length == 0) revert EmptyString();
        
        uint256 currentNonce = bungalowNonces[bungalowId];
        
        // Verify Bayla's signature
        bytes32 messageHash = keccak256(abi.encodePacked(
            bungalowId,
            msg.sender,
            newIpfsHash,
            currentNonce,
            deadline,
            block.chainid
        ));
        
        bytes32 ethSignedHash = messageHash.toEthSignedMessageHash();
        address recoveredSigner = ethSignedHash.recover(signature);
        
        if (recoveredSigner != baylaSigner) revert InvalidSignature();
        
        // Increment nonce to prevent replay
        bungalowNonces[bungalowId] = currentNonce + 1;
        
        string memory oldIpfsHash = b.ipfsHash;
        b.ipfsHash = newIpfsHash;
        b.lastUpdated = block.timestamp;
        
        emit BungalowContentUpdated(bungalowId, oldIpfsHash, newIpfsHash, block.timestamp);
    }

    /**
     * @notice Transfer bungalow ownership to a new address
     * @dev Useful when token admin changes or for selling bungalows
     */
    function transferBungalowOwnership(uint256 bungalowId, address newOwner) external {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();
        if (msg.sender != b.owner) revert NotBungalowOwner();
        if (newOwner == address(0)) revert ZeroAddress();
        
        address previousOwner = b.owner;
        b.owner = newOwner;
        
        emit BungalowOwnershipTransferred(bungalowId, previousOwner, newOwner);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                   PRIME SPOTS AUCTION
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Bid for one of the 12 prime spots on the main island
     * @dev Weekly auction - highest bidder gets the spot for a week
     *      Outbid users get automatic refunds
     * @param spotId Which prime spot (0-11)
     * @param bungalowId Your bungalow to place in the spot
     * @param bidAmount Amount of JBM to bid
     */
    function bidForPrimeSpot(
        uint8 spotId,
        uint256 bungalowId,
        uint256 bidAmount
    ) external nonReentrant {
        if (spotId >= PRIME_SPOTS_COUNT) revert InvalidSpotId();
        
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();
        if (b.owner != msg.sender) revert NotBungalowOwner();
        if (!b.active) revert BungalowNotActive();
        
        PrimeSpot storage spot = primeSpots[spotId];
        
        // Check if auction period has ended - start new period
        if (block.timestamp > spot.auctionStart + AUCTION_DURATION) {
            // Previous winner keeps the spot, start new auction
            if (spot.bungalowId != 0) {
                emit PrimeSpotWon(spotId, spot.bungalowId, spot.bidder, spot.bidAmount);
            }
            spot.auctionStart = block.timestamp;
            spot.bidAmount = 0;
            spot.bidder = address(0);
            spot.bungalowId = 0;
        }
        
        // Must bid higher than current
        if (bidAmount <= spot.bidAmount) revert BidTooLow();
        
        // Refund previous bidder
        if (spot.bidder != address(0) && spot.bidAmount > 0) {
            pendingRefunds[spot.bidder] += spot.bidAmount;
        }
        
        // Transfer new bid
        if (jbmToken.balanceOf(msg.sender) < bidAmount) revert InsufficientBalance();
        if (jbmToken.allowance(msg.sender, address(this)) < bidAmount) revert InsufficientAllowance();
        
        jbmToken.safeTransferFrom(msg.sender, address(this), bidAmount);
        
        // Update spot
        spot.bungalowId = bungalowId;
        spot.bidder = msg.sender;
        spot.bidAmount = bidAmount;
        
        emit PrimeSpotBid(
            spotId,
            bungalowId,
            msg.sender,
            bidAmount,
            spot.auctionStart + AUCTION_DURATION
        );
    }

    /**
     * @notice Claim your refund from being outbid
     */
    function claimRefund() external nonReentrant {
        uint256 refundAmount = pendingRefunds[msg.sender];
        if (refundAmount == 0) revert NoRefundAvailable();
        
        pendingRefunds[msg.sender] = 0;
        jbmToken.safeTransfer(msg.sender, refundAmount);
        
        emit RefundClaimed(msg.sender, refundAmount);
    }

    /**
     * @notice Finalize an auction and send winning bid to treasury
     * @dev Can be called by anyone after auction ends
     */
    function finalizeAuction(uint8 spotId) external nonReentrant {
        if (spotId >= PRIME_SPOTS_COUNT) revert InvalidSpotId();
        
        PrimeSpot storage spot = primeSpots[spotId];
        if (block.timestamp <= spot.auctionStart + AUCTION_DURATION) revert AuctionStillActive();
        
        if (spot.bidAmount > 0) {
            // Send winning bid to treasury or burn
            _handlePayment(address(jbmToken), spot.bidAmount);
            
            emit PrimeSpotWon(spotId, spot.bungalowId, spot.bidder, spot.bidAmount);
        }
        
        // Reset for new auction
        spot.auctionStart = block.timestamp;
        spot.bidAmount = 0;
        // Keep bungalowId and bidder - winner keeps the spot until outbid
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                 NET PROTOCOL FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Send a message to a bungalow's chat via Net Protocol
     */
    function sendMessage(
        uint256 bungalowId,
        string calldata text,
        bytes calldata data
    ) external nonReentrant {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();
        if (!b.active) revert BungalowNotActive();
        if (bytes(text).length == 0) revert EmptyString();

        string memory topic = string(abi.encodePacked(b.chain, ":", b.tokenAddress));

        INet(NET).sendMessageViaApp(msg.sender, text, topic, data);

        userStats[msg.sender].lastActivityTimestamp = block.timestamp;

        emit MessageSentToNet(msg.sender, topic, text);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    VIEW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function getBungalow(uint256 bungalowId) external view returns (Bungalow memory) {
        return bungalows[bungalowId];
    }

    function getBungalowByChainToken(
        string calldata chain,
        string calldata tokenAddress
    ) external view returns (uint256) {
        bytes32 key = keccak256(abi.encodePacked(chain, tokenAddress));
        return bungalowByChainToken[key];
    }

    function getPrimeSpot(uint8 spotId) external view returns (PrimeSpot memory) {
        return primeSpots[spotId];
    }

    function getAllPrimeSpots() external view returns (PrimeSpot[12] memory spots) {
        for (uint8 i = 0; i < 12; i++) {
            spots[i] = primeSpots[i];
        }
    }

    function getHeat(address user) public view returns (uint256 heat) {
        UserStats memory stats = userStats[user];
        if (stats.lastActivityTimestamp == 0) return 0;

        uint256 spendPoints = _calculateSpendPoints(stats.totalJbmSpent);
        uint256 bungalowPoints = _min(stats.bungalowsCreated * 6, 30);
        uint256 recencyPoints = _calculateRecencyPoints(stats.lastActivityTimestamp);

        heat = _min(spendPoints + bungalowPoints + recencyPoints, MAX_HEAT);
    }

    function getUserBungalows(address user) external view returns (uint256[] memory) {
        return userBungalows[user];
    }

    function getUserStats(address user) external view returns (UserStats memory) {
        return userStats[user];
    }

    function getTopic(uint256 bungalowId) public view returns (string memory) {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();
        return string(abi.encodePacked(b.chain, ":", b.tokenAddress));
    }

    function getBungalowNonce(uint256 bungalowId) external view returns (uint256) {
        return bungalowNonces[bungalowId];
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                      ADMIN FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function setBurnMode(bool _burnMode) external onlyOwner {
        burnMode = _burnMode;
        emit BurnModeToggled(_burnMode);
    }

    function setTreasury(address _treasury) external onlyOwner {
        if (_treasury == address(0)) revert ZeroAddress();
        treasury = _treasury;
        emit TreasuryUpdated(_treasury);
    }

    function setBaylaSigner(address _baylaSigner) external onlyOwner {
        if (_baylaSigner == address(0)) revert ZeroAddress();
        baylaSigner = _baylaSigner;
        emit BaylaSignerUpdated(_baylaSigner);
    }

    function setBungalowStatus(uint256 bungalowId, bool active) external onlyOwner {
        if (bungalows[bungalowId].id == 0) revert BungalowNotFound();
        bungalows[bungalowId].active = active;
        emit BungalowStatusChanged(bungalowId, active);
    }

    /// @notice Emergency withdrawal of stuck tokens
    function emergencyWithdraw(address token, uint256 amount) external onlyOwner {
        IERC20(token).safeTransfer(treasury, amount);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                     INTERNAL FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function _createBungalow(
        address owner,
        string memory chain,
        string memory tokenAddress,
        string calldata ipfsHash,
        string calldata name,
        uint256 jbmAmount,
        uint256 nativeTokenAmount,
        address nativeToken // address(0) for cross-chain
    ) internal returns (uint256 bungalowId) {
        if (bytes(chain).length == 0) revert EmptyString();
        if (bytes(tokenAddress).length == 0) revert EmptyString();
        if (bytes(ipfsHash).length == 0) revert EmptyString();
        if (bytes(name).length == 0) revert EmptyString();
        if (bytes(chain).length > MAX_CHAIN_LENGTH) revert ChainTooLong();
        if (bytes(name).length > MAX_NAME_LENGTH) revert NameTooLong();

        bytes32 chainTokenKey = keccak256(abi.encodePacked(chain, tokenAddress));
        if (bungalowByChainToken[chainTokenKey] != 0) revert BungalowAlreadyExists();

        // Handle JBM payment
        if (jbmAmount > 0) {
            if (jbmToken.balanceOf(msg.sender) < jbmAmount) revert InsufficientBalance();
            if (jbmToken.allowance(msg.sender, address(this)) < jbmAmount) revert InsufficientAllowance();
            
            jbmToken.safeTransferFrom(msg.sender, address(this), jbmAmount);
            _handlePayment(address(jbmToken), jbmAmount);
        }

        // Handle native token payment (only for same-chain)
        if (nativeToken != address(0) && nativeTokenAmount > 0) {
            IERC20 native = IERC20(nativeToken);
            if (native.balanceOf(msg.sender) < nativeTokenAmount) revert InsufficientBalance();
            if (native.allowance(msg.sender, address(this)) < nativeTokenAmount) revert InsufficientAllowance();
            
            native.safeTransferFrom(msg.sender, address(this), nativeTokenAmount);
            _handlePayment(nativeToken, nativeTokenAmount);
        }

        bungalowCount++;
        bungalowId = bungalowCount;

        bungalows[bungalowId] = Bungalow({
            id: bungalowId,
            owner: owner,
            chain: chain,
            tokenAddress: tokenAddress,
            ipfsHash: ipfsHash,
            name: name,
            createdAt: block.timestamp,
            lastUpdated: block.timestamp,
            active: true,
            jbmPaid: jbmAmount,
            nativeTokenPaid: nativeTokenAmount
        });

        bungalowByChainToken[chainTokenKey] = bungalowId;

        UserStats storage stats = userStats[owner];
        stats.totalJbmSpent += jbmAmount;
        stats.bungalowsCreated++;
        stats.lastActivityTimestamp = block.timestamp;
        
        totalJbmCollected += jbmAmount;

        userBungalows[owner].push(bungalowId);

        string memory topic = string(abi.encodePacked(chain, ":", tokenAddress));

        emit BungalowCreated(
            bungalowId,
            owner,
            chain,
            tokenAddress,
            name,
            topic,
            jbmAmount,
            nativeTokenAmount,
            block.timestamp
        );
    }

    function _handlePayment(address token, uint256 amount) internal {
        if (burnMode) {
            // Try to burn - if token doesn't support burn, send to treasury
            try IERC20Burnable(token).burn(amount) {
                // Successfully burned
            } catch {
                // Token doesn't support burn, send to treasury
                IERC20(token).safeTransfer(treasury, amount);
            }
        } else {
            // Hodl mode - send to treasury for emergent island economics
            IERC20(token).safeTransfer(treasury, amount);
        }
    }

    function _calculateSpendPoints(uint256 totalSpent) internal pure returns (uint256) {
        if (totalSpent == 0) return 0;

        uint256 scaled = totalSpent / 1e18;

        if (scaled >= 5000) return 50;
        if (scaled >= 2000) return 40 + ((scaled - 2000) * 10) / 3000;
        if (scaled >= 500) return 25 + ((scaled - 500) * 15) / 1500;
        if (scaled >= 100) return 10 + ((scaled - 100) * 15) / 400;
        return (scaled * 10) / 100;
    }

    function _calculateRecencyPoints(uint256 lastActivity) internal view returns (uint256) {
        if (lastActivity == 0) return 0;

        uint256 elapsed = block.timestamp - lastActivity;

        if (elapsed <= 7 days) return 20;
        if (elapsed <= 30 days) return 15;
        if (elapsed <= 90 days) return 10;
        if (elapsed <= 180 days) return 5;
        return 0;
    }

    function _min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }

    function _getChainName() internal view returns (string memory) {
        uint256 chainId = block.chainid;
        if (chainId == 8453) return "base";
        if (chainId == 84532) return "base-sepolia";
        if (chainId == 1) return "ethereum";
        if (chainId == 11155111) return "sepolia";
        if (chainId == 10) return "optimism";
        if (chainId == 42161) return "arbitrum";
        // Add more as needed
        return "unknown";
    }

    function _addressToString(address addr) internal pure returns (string memory) {
        bytes memory alphabet = "0123456789abcdef";
        bytes memory str = new bytes(42);
        str[0] = "0";
        str[1] = "x";
        for (uint256 i = 0; i < 20; i++) {
            str[2 + i * 2] = alphabet[uint8(uint160(addr) >> (8 * (19 - i)) >> 4) & 0xf];
            str[3 + i * 2] = alphabet[uint8(uint160(addr) >> (8 * (19 - i))) & 0xf];
        }
        return string(str);
    }
}
