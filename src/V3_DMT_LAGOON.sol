// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * ╔═══════════════════════════════════════════════════════════════════════════════════════════════╗
 * ║                                                                                               ║
 * ║                                    JUNGLE BAY ISLAND V3                                      ║
 * ║                                                                                               ║
 * ║                                   "Built for staying power."                                  ║
 * ║                                                                                               ║
 * ╚═══════════════════════════════════════════════════════════════════════════════════════════════╝
 *
 * @title JungleBayIslandV3
 * @author Jungle Bay Island
 * @notice Permissionless bungalow registry with Heat mechanics and Net Protocol integration
 * @dev Messages are stored via NET Protocol using topic format: {chain}:{address}
 *      This contract acts as an "app" in Net Protocol, enabling multi-dimensional indexing
 */

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

interface IERC20Burnable is IERC20 {
    function burn(uint256 amount) external;
}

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

contract JungleBayIslandV3 is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                        CONSTANTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    uint256 public constant MAX_NAME_LENGTH = 64;
    uint256 public constant MAX_CHAIN_LENGTH = 32;
    uint256 public constant MAX_HEAT = 100;
    
    /// @notice Net Protocol contract address (same on all EVM chains)
    address public constant NET = 0x00000000B24D62781dB359b07880a105cD0b64e6;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                         STRUCTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    struct Bungalow {
        uint256 id;
        address creator;
        string chain;
        string tokenAddress;
        string imageURI;
        string name;
        uint256 createdAt;
        bool active;
    }

    struct BungalowInput {
        string chain;
        string tokenAddress;
        string imageURI;
        string name;
    }

    struct UserStats {
        uint256 totalJbmBurned;
        uint256 bungalowsCreated;
        uint256 lastActivityTimestamp;
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                     STATE VARIABLES
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    IERC20Burnable public immutable jbmToken;
    uint256 public jbmCostPerBungalow;
    uint256 public bungalowCount;
    uint256 public totalJbmBurned;

    mapping(uint256 => Bungalow) public bungalows;
    mapping(address => UserStats) public userStats;
    mapping(address => uint256[]) public userBungalows;
    mapping(bytes32 => uint256) public bungalowByChainToken;

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                         EVENTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    event BungalowCreated(
        uint256 indexed bungalowId,
        address indexed creator,
        string chain,
        string tokenAddress,
        string name,
        string topic,
        uint256 timestamp
    );

    event BungalowUpdated(uint256 indexed bungalowId, string imageURI);
    event BungalowStatusChanged(uint256 indexed bungalowId, bool active);
    event JbmCostUpdated(uint256 newCost);
    event MessageSentToNet(address indexed sender, string topic, string text);

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                         ERRORS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    error EmptyString();
    error NameTooLong();
    error ChainTooLong();
    error BungalowNotFound();
    error BungalowAlreadyExists();
    error InsufficientJbmBalance();
    error InsufficientJbmAllowance();
    error ZeroAddress();
    error NotBungalowCreator();
    error BungalowNotActive();

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                       CONSTRUCTOR
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    constructor(
        address _owner,
        address _jbmToken,
        uint256 _jbmCostPerBungalow
    ) Ownable(_owner) {
        if (_jbmToken == address(0)) revert ZeroAddress();
        jbmToken = IERC20Burnable(_jbmToken);
        jbmCostPerBungalow = _jbmCostPerBungalow;
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                   BUNGALOW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function createBungalow(
        string calldata chain,
        string calldata tokenAddress,
        string calldata imageURI,
        string calldata name
    ) external nonReentrant returns (uint256) {
        return _createBungalow(msg.sender, chain, tokenAddress, imageURI, name, true);
    }

    function batchCreateBungalows(
        BungalowInput[] calldata inputs
    ) external nonReentrant returns (uint256[] memory bungalowIds) {
        uint256 length = inputs.length;
        bungalowIds = new uint256[](length);

        for (uint256 i = 0; i < length; i++) {
            bungalowIds[i] = _createBungalow(
                msg.sender,
                inputs[i].chain,
                inputs[i].tokenAddress,
                inputs[i].imageURI,
                inputs[i].name,
                true
            );
        }
    }

    function ownerBatchCreateBungalows(
        BungalowInput[] calldata inputs
    ) external onlyOwner nonReentrant returns (uint256[] memory bungalowIds) {
        uint256 length = inputs.length;
        bungalowIds = new uint256[](length);

        for (uint256 i = 0; i < length; i++) {
            bungalowIds[i] = _createBungalow(
                msg.sender,
                inputs[i].chain,
                inputs[i].tokenAddress,
                inputs[i].imageURI,
                inputs[i].name,
                false
            );
        }
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                 NET PROTOCOL FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Send a message to a bungalow's chat via Net Protocol
     * @param bungalowId The ID of the bungalow to send a message to
     * @param text The message text content
     * @param data Optional binary data payload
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

        INet(NET).sendMessageViaApp(
            msg.sender,
            text,
            topic,
            data
        );

        // Update user activity for Heat calculation
        userStats[msg.sender].lastActivityTimestamp = block.timestamp;

        emit MessageSentToNet(msg.sender, topic, text);
    }

    /**
     * @notice Send a message to a bungalow using chain and token address directly
     * @param chain The chain identifier (e.g., "base", "ethereum")
     * @param tokenAddress The token contract address as a string
     * @param text The message text content
     * @param data Optional binary data payload
     */
    function sendMessageByTopic(
        string calldata chain,
        string calldata tokenAddress,
        string calldata text,
        bytes calldata data
    ) external nonReentrant {
        if (bytes(text).length == 0) revert EmptyString();

        // Check if bungalow exists and is active
        bytes32 key = keccak256(abi.encodePacked(chain, tokenAddress));
        uint256 bungalowId = bungalowByChainToken[key];
        if (bungalowId == 0) revert BungalowNotFound();
        if (!bungalows[bungalowId].active) revert BungalowNotActive();

        string memory topic = string(abi.encodePacked(chain, ":", tokenAddress));

        INet(NET).sendMessageViaApp(
            msg.sender,
            text,
            topic,
            data
        );

        // Update user activity for Heat calculation
        userStats[msg.sender].lastActivityTimestamp = block.timestamp;

        emit MessageSentToNet(msg.sender, topic, text);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                NET PROTOCOL VIEW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    /**
     * @notice Get the total message count for a bungalow
     * @param bungalowId The bungalow ID
     * @return count The total number of messages
     */
    function getMessageCount(uint256 bungalowId) external view returns (uint256 count) {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();

        string memory topic = string(abi.encodePacked(b.chain, ":", b.tokenAddress));
        return INet(NET).getTotalMessagesForAppTopicCount(address(this), topic);
    }

    /**
     * @notice Get a single message from a bungalow by index
     * @param bungalowId The bungalow ID
     * @param idx The message index within this bungalow's topic
     * @return message The message struct from Net Protocol
     */
    function getMessage(uint256 bungalowId, uint256 idx) external view returns (INet.Message memory) {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();

        string memory topic = string(abi.encodePacked(b.chain, ":", b.tokenAddress));
        return INet(NET).getMessageForAppTopic(idx, address(this), topic);
    }

    /**
     * @notice Get a range of messages from a bungalow
     * @param bungalowId The bungalow ID
     * @param startIdx Starting index (inclusive)
     * @param endIdx Ending index (exclusive)
     * @return messages Array of messages
     */
    function getMessages(
        uint256 bungalowId,
        uint256 startIdx,
        uint256 endIdx
    ) external view returns (INet.Message[] memory) {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();

        string memory topic = string(abi.encodePacked(b.chain, ":", b.tokenAddress));
        return INet(NET).getMessagesInRangeForAppTopic(startIdx, endIdx, address(this), topic);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    BUNGALOW VIEW FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function getTopic(uint256 bungalowId) public view returns (string memory) {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();
        return string(abi.encodePacked(b.chain, ":", b.tokenAddress));
    }

    function getTopicFromChainToken(
        string calldata chain,
        string calldata tokenAddress
    ) external pure returns (string memory) {
        return string(abi.encodePacked(chain, ":", tokenAddress));
    }

    function getHeat(address user) public view returns (uint256 heat) {
        UserStats memory stats = userStats[user];
        if (stats.lastActivityTimestamp == 0) return 0;

        uint256 burnPoints = _calculateBurnPoints(stats.totalJbmBurned);
        uint256 bungalowPoints = _min(stats.bungalowsCreated * 6, 30);
        uint256 recencyPoints = _calculateRecencyPoints(stats.lastActivityTimestamp);

        heat = _min(burnPoints + bungalowPoints + recencyPoints, MAX_HEAT);
    }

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

    function getUserBungalows(address user) external view returns (uint256[] memory) {
        return userBungalows[user];
    }

    function getUserStats(address user) external view returns (UserStats memory) {
        return userStats[user];
    }

    function getBungalows(uint256[] calldata ids) external view returns (Bungalow[] memory) {
        uint256 length = ids.length;
        Bungalow[] memory result = new Bungalow[](length);
        for (uint256 i = 0; i < length; i++) {
            result[i] = bungalows[ids[i]];
        }
        return result;
    }

    function getBungalowRange(uint256 startId, uint256 endId) external view returns (Bungalow[] memory) {
        if (startId > endId || startId == 0) return new Bungalow[](0);
        if (endId > bungalowCount) endId = bungalowCount;

        uint256 length = endId - startId + 1;
        Bungalow[] memory result = new Bungalow[](length);

        for (uint256 i = 0; i < length; i++) {
            result[i] = bungalows[startId + i];
        }
        return result;
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                      ADMIN FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function setJbmCost(uint256 _cost) external onlyOwner {
        jbmCostPerBungalow = _cost;
        emit JbmCostUpdated(_cost);
    }

    function setBungalowStatus(uint256 bungalowId, bool active) external onlyOwner {
        if (bungalows[bungalowId].id == 0) revert BungalowNotFound();
        bungalows[bungalowId].active = active;
        emit BungalowStatusChanged(bungalowId, active);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    MAINTAINER FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function updateBungalowImage(uint256 bungalowId, string calldata newImageURI) external {
        Bungalow storage b = bungalows[bungalowId];
        if (b.id == 0) revert BungalowNotFound();
        if (b.creator != msg.sender) revert NotBungalowCreator();
        if (bytes(newImageURI).length == 0) revert EmptyString();

        b.imageURI = newImageURI;
        emit BungalowUpdated(bungalowId, newImageURI);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                     INTERNAL FUNCTIONS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function _createBungalow(
        address creator,
        string calldata chain,
        string calldata tokenAddress,
        string calldata imageURI,
        string calldata name,
        bool shouldBurnJbm
    ) internal returns (uint256 bungalowId) {
        if (bytes(chain).length == 0) revert EmptyString();
        if (bytes(tokenAddress).length == 0) revert EmptyString();
        if (bytes(imageURI).length == 0) revert EmptyString();
        if (bytes(name).length == 0) revert EmptyString();
        if (bytes(chain).length > MAX_CHAIN_LENGTH) revert ChainTooLong();
        if (bytes(name).length > MAX_NAME_LENGTH) revert NameTooLong();

        bytes32 chainTokenKey = keccak256(abi.encodePacked(chain, tokenAddress));
        if (bungalowByChainToken[chainTokenKey] != 0) revert BungalowAlreadyExists();

        if (shouldBurnJbm && jbmCostPerBungalow > 0) {
            _burnJbm(creator, jbmCostPerBungalow);
        }

        bungalowCount++;
        bungalowId = bungalowCount;

        bungalows[bungalowId] = Bungalow({
            id: bungalowId,
            creator: creator,
            chain: chain,
            tokenAddress: tokenAddress,
            imageURI: imageURI,
            name: name,
            createdAt: block.timestamp,
            active: true
        });

        bungalowByChainToken[chainTokenKey] = bungalowId;

        UserStats storage stats = userStats[creator];
        if (shouldBurnJbm && jbmCostPerBungalow > 0) {
            stats.totalJbmBurned += jbmCostPerBungalow;
            totalJbmBurned += jbmCostPerBungalow;
        }
        stats.bungalowsCreated++;
        stats.lastActivityTimestamp = block.timestamp;

        userBungalows[creator].push(bungalowId);

        string memory topic = string(abi.encodePacked(chain, ":", tokenAddress));

        emit BungalowCreated(
            bungalowId,
            creator,
            chain,
            tokenAddress,
            name,
            topic,
            block.timestamp
        );
    }

    function _burnJbm(address from, uint256 amount) internal {
        uint256 balance = jbmToken.balanceOf(from);
        if (balance < amount) revert InsufficientJbmBalance();

        uint256 allowance = jbmToken.allowance(from, address(this));
        if (allowance < amount) revert InsufficientJbmAllowance();

        IERC20(address(jbmToken)).safeTransferFrom(from, address(this), amount);
        jbmToken.burn(amount);
    }

    function _calculateBurnPoints(uint256 totalBurned) internal pure returns (uint256) {
        if (totalBurned == 0) return 0;

        uint256 scaled = totalBurned / 1e18;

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
}
