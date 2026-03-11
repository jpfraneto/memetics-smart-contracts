// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * ╔═══════════════════════════════════════════════════════════════════════════════════════════════╗
 * ║                                                                                               ║
 * ║                                    JUNGLE BAY ISLAND V2                                       ║
 * ║                                                                                               ║
 * ║                                   "Built for staying power."                                  ║
 * ║                                                                                               ║
 * ╚═══════════════════════════════════════════════════════════════════════════════════════════════╝
 *
 * @title JungleBayIslandV2
 * @author Jungle Bay Island
 * @notice Permissionless bungalow registry with Heat mechanics
 * @dev Messages are stored via NET Protocol using topic format: {chain}:{address}
 */

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

interface IERC20Burnable is IERC20 {
    function burn(uint256 amount) external;
}

contract JungleBayIslandV2 is ReentrancyGuard, Ownable {
    using SafeERC20 for IERC20;

    uint256 public constant MAX_NAME_LENGTH = 64;
    uint256 public constant MAX_CHAIN_LENGTH = 32;
    uint256 public constant MAX_HEAT = 100;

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

    IERC20Burnable public immutable jbmToken;
    uint256 public jbmCostPerBungalow;
    uint256 public bungalowCount;
    uint256 public totalJbmBurned;

    mapping(uint256 => Bungalow) public bungalows;
    mapping(address => UserStats) public userStats;
    mapping(address => uint256[]) public userBungalows;
    mapping(bytes32 => uint256) public bungalowByChainToken;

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

    error EmptyString();
    error NameTooLong();
    error ChainTooLong();
    error BungalowNotFound();
    error BungalowAlreadyExists();
    error InsufficientJbmBalance();
    error InsufficientJbmAllowance();
    error ZeroAddress();
    error NotBungalowCreator();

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
    //                                      CORE FUNCTIONS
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
    //                                       VIEW FUNCTIONS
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