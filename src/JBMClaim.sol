// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title JBMClaim
 * @notice Single-session claim contract for Jungle Bay Memes tokens
 * @dev Uses EIP-712 signatures for secure claiming
 *      Once the first claim is made, the claim window stays open for 30 minutes only
 *
 * Flow:
 * 1. Game session ends, backend calculates token distribution
 * 2. User requests claim signature from backend
 * 3. Backend signs with game signer private key
 * 4. User calls claim() with signature to receive tokens
 * 5. After first claim, window closes 30 minutes later
 */
contract JBMClaim is EIP712, Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;
    using ECDSA for bytes32;

    // The JBM token contract
    IERC20 public immutable token;

    // Address that signs claim requests (game backend wallet)
    address public signer;

    // Claim window duration: 30 minutes (1800 seconds)
    uint256 public constant CLAIM_WINDOW_DURATION = 30 minutes;

    // Timestamp of the first claim (0 if no claims yet)
    uint256 public firstClaimTimestamp;

    // Track if a user has claimed
    mapping(address => bool) public claimed;

    // Track amount claimed per user
    mapping(address => uint256) public amountClaimed;

    // Total tokens claimed
    uint256 public totalClaimed;

    // EIP-712 type hash for Claim (removed sessionId since single session)
    bytes32 public constant CLAIM_TYPEHASH = keccak256(
        "Claim(address recipient,uint256 amount,uint256 deadline)"
    );

    event Claimed(
        address indexed recipient,
        uint256 amount,
        uint256 timestamp
    );

    event SignerUpdated(address indexed oldSigner, address indexed newSigner);
    event TokensWithdrawn(address indexed to, uint256 amount);
    error ClaimWindowClosed();

    error InvalidSignature();
    error AlreadyClaimed();
    error ExpiredDeadline();
    error ZeroAmount();
    error InsufficientBalance();

    constructor(
        address _token,
        address _signer
    ) EIP712("JungleBayMemes", "1") Ownable(msg.sender) {
        token = IERC20(_token);
        signer = _signer;
    }

    /**
     * @notice Claim JBM tokens with a valid signature from the game backend
     * @param amount Amount of tokens to claim (in wei)
     * @param deadline Timestamp after which the signature expires
     * @param signature EIP-712 signature from the game signer
     * @dev Once the first claim is made, the claim window stays open for 30 minutes only
     */
    function claim(
        uint256 amount,
        uint256 deadline,
        bytes calldata signature
    ) external nonReentrant {
        if (amount == 0) revert ZeroAmount();
        if (block.timestamp > deadline) revert ExpiredDeadline();
        if (claimed[msg.sender]) revert AlreadyClaimed();

        // Check if claim window is still open
        if (firstClaimTimestamp > 0) {
            // Window started, check if it's still open (30 minutes from first claim)
            if (block.timestamp > firstClaimTimestamp + CLAIM_WINDOW_DURATION) {
                revert ClaimWindowClosed();
            }
        }

        // Verify signature
        bytes32 structHash = keccak256(
            abi.encode(
                CLAIM_TYPEHASH,
                msg.sender,
                amount,
                deadline
            )
        );
        bytes32 hash = _hashTypedDataV4(structHash);
        address recoveredSigner = ECDSA.recover(hash, signature);

        if (recoveredSigner != signer) revert InvalidSignature();

        // If this is the first claim, record the timestamp
        if (firstClaimTimestamp == 0) {
            firstClaimTimestamp = block.timestamp;
        }

        // Mark as claimed
        claimed[msg.sender] = true;
        amountClaimed[msg.sender] = amount;
        totalClaimed += amount;

        // Check balance before transfer
        if (token.balanceOf(address(this)) < amount) revert InsufficientBalance();

        // Transfer tokens
        token.safeTransfer(msg.sender, amount);

        emit Claimed(msg.sender, amount, block.timestamp);
    }

    /**
     * @notice Check if an address has claimed
     * @param user Address to check
     * @return True if the user has claimed
     */
    function hasClaimed(address user) external view returns (bool) {
        return claimed[user];
    }

    /**
     * @notice Check if the claim window is still open
     * @return True if claims are still allowed, false if window has closed
     */
    function isClaimWindowOpen() external view returns (bool) {
        if (firstClaimTimestamp == 0) {
            // No claims yet, window is open
            return true;
        }
        // Check if we're within 30 minutes of first claim
        return block.timestamp <= firstClaimTimestamp + CLAIM_WINDOW_DURATION;
    }

    /**
     * @notice Get the timestamp when the claim window will close
     * @return Timestamp when window closes (0 if no claims yet)
     */
    function claimWindowClosesAt() external view returns (uint256) {
        if (firstClaimTimestamp == 0) {
            return 0;
        }
        return firstClaimTimestamp + CLAIM_WINDOW_DURATION;
    }

    /**
     * @notice Get the domain separator for EIP-712
     */
    function domainSeparator() external view returns (bytes32) {
        return _domainSeparatorV4();
    }

    /**
     * @notice Update the signer address (owner only)
     * @param newSigner New signer address
     */
    function updateSigner(address newSigner) external onlyOwner {
        require(newSigner != address(0), "Invalid signer address");
        address oldSigner = signer;
        signer = newSigner;
        emit SignerUpdated(oldSigner, newSigner);
    }

    /**
     * @notice Withdraw remaining tokens after claim window closes (owner only)
     * @param to Address to send tokens to
     * @param amount Amount of tokens to withdraw
     */
    function withdrawTokens(address to, uint256 amount) external onlyOwner {
        require(to != address(0), "Invalid recipient address");
        require(
            firstClaimTimestamp > 0 &&
            block.timestamp > firstClaimTimestamp + CLAIM_WINDOW_DURATION,
            "Claim window still open"
        );
        token.safeTransfer(to, amount);
        emit TokensWithdrawn(to, amount);
    }
}
