// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import "@openzeppelin/contracts/utils/cryptography/EIP712.sol";

/**
 * @title JBMClaimEscrow
 * @notice Global per-period claim escrow for Jungle Bay Island.
 *
 * @dev V8 model:
 * - One signed payload per wallet per period (no per-bungalow calldata loop).
 * - One transferFrom from escrow to recipient.
 * - Backend remains source of truth for detailed breakdowns and signs breakdownHash.
 */
contract JBMClaimEscrow is EIP712 {
    using ECDSA for bytes32;

    // ============ EIP-712 Constants ============

    bytes32 private constant BATCH_TOTAL_CLAIM_TYPEHASH =
        keccak256(
            "BatchTotalClaim(address token,address escrow,address recipient,uint256 amount,uint256 periodId,uint256 nonce,uint256 deadline,bytes32 breakdownHash)"
        );

    // ============ State ============

    /// @dev The JBM token address
    address public tokenContract;

    /// @dev Designated off-chain signer (the backend)
    address public signer;

    /// @dev Contract administrator
    address public admin;

    /// @dev Nonces per recipient to prevent replay attacks
    mapping(address => uint256) public nonces;

    /// @dev Track claims: periodId => recipient => claimed
    mapping(uint256 => mapping(address => bool)) public periodClaimed;

    uint256 public constant REWARD_RESET_OFFSET_SECONDS = 12 hours;

    // ============ Events ============

    event ClaimedTotal(
        address indexed token,
        address indexed escrow,
        address indexed recipient,
        uint256 amount,
        uint256 periodId,
        bytes32 breakdownHash,
        address caller
    );

    event SignerUpdated(address indexed oldSigner, address indexed newSigner);
    event TokenContractUpdated(address indexed oldTokenContract, address indexed newTokenContract);

    // ============ Errors ============

    error AdminOnly();
    error ZeroAddress();
    error SignatureExpired();
    error EscrowEqualsRecipient();
    error ZeroAmount();
    error ArrayLengthMismatch();
    error PeriodAlreadyClaimed();
    error InvalidSignature();
    error InsufficientBalance();
    error InsufficientAllowance();
    error TransferFailed();

    // ============ Modifiers ============

    modifier onlyAdmin() {
        if (msg.sender != admin) revert AdminOnly();
        _;
    }

    // ============ Constructor ============

    /**
     * @param _tokenContract JBM token address (0x33130dc28e1e4e8e6a34b1d0e5b3a8bfba8dba8d on Base)
     * @param _signer Backend signer address (public key corresponding to CLAIM_SIGNER_PRIVATE_KEY)
     */
    constructor(
        address _tokenContract,
        address _signer
    ) EIP712("JBMClaimEscrowV8", "1") {
        if (_tokenContract == address(0) || _signer == address(0)) revert ZeroAddress();

        tokenContract = _tokenContract;
        signer = _signer;
        admin = msg.sender;
    }

    // ============ Admin Functions ============

    function setSigner(address _signer) external onlyAdmin {
        if (_signer == address(0)) revert ZeroAddress();
        address old = signer;
        signer = _signer;
        emit SignerUpdated(old, _signer);
    }

    function setTokenContract(address _tokenContract) external onlyAdmin {
        if (_tokenContract == address(0)) revert ZeroAddress();
        address old = tokenContract;
        tokenContract = _tokenContract;
        emit TokenContractUpdated(old, _tokenContract);
    }

    /**
     * @notice Reset one period claim status for testing/emergency recovery.
     */
    function resetPeriodClaimed(uint256 periodId, address recipient) external onlyAdmin {
        if (recipient == address(0)) revert ZeroAddress();
        periodClaimed[periodId][recipient] = false;
    }

    // ============ Claim ============

    /**
     * @notice Claim all rewards for one period with a single signature.
     *
     * @param escrow Address holding JBM (must have approved this contract)
     * @param recipient Address receiving JBM (the holder with heat)
     * @param amount Total JBM amount for the period (wei)
     * @param periodId Claim period id (backend-defined, UTC noon reset recommended)
     * @param deadline Signature expiration timestamp
     * @param breakdownHash Keccak hash of canonical offchain breakdown payload
     * @param signature EIP-712 signature from authorized backend signer
     */
    function claimPeriodTotal(
        address escrow,
        address recipient,
        uint256 amount,
        uint256 periodId,
        uint256 deadline,
        bytes32 breakdownHash,
        bytes calldata signature
    ) external {
        if (block.timestamp > deadline) revert SignatureExpired();
        if (escrow == address(0) || recipient == address(0)) revert ZeroAddress();
        if (escrow == recipient) revert EscrowEqualsRecipient();
        if (amount == 0) revert ZeroAmount();
        if (periodClaimed[periodId][recipient]) revert PeriodAlreadyClaimed();

        uint256 nonce = nonces[recipient];

        bytes32 structHash = keccak256(
            abi.encode(
                BATCH_TOTAL_CLAIM_TYPEHASH,
                tokenContract,
                escrow,
                recipient,
                amount,
                periodId,
                nonce,
                deadline,
                breakdownHash
            )
        );

        bytes32 digest = _hashTypedDataV4(structHash);
        address recovered = digest.recover(signature);
        if (recovered != signer) revert InvalidSignature();

        // Update state before transfer (checks-effects-interactions)
        nonces[recipient] = nonce + 1;
        periodClaimed[periodId][recipient] = true;

        // Transfer JBM from escrow to recipient
        IERC20 token = IERC20(tokenContract);
        if (token.balanceOf(escrow) < amount) revert InsufficientBalance();
        if (token.allowance(escrow, address(this)) < amount) revert InsufficientAllowance();
        if (!token.transferFrom(escrow, recipient, amount)) revert TransferFailed();

        emit ClaimedTotal(
            tokenContract,
            escrow,
            recipient,
            amount,
            periodId,
            breakdownHash,
            msg.sender
        );
    }

    // ============ View Functions ============

    function DOMAIN_SEPARATOR() external view returns (bytes32) {
        return _domainSeparatorV4();
    }

    /**
     * @notice Check whether a recipient already claimed this period.
     */
    function hasClaimedPeriod(uint256 periodId, address recipient) external view returns (bool) {
        return periodClaimed[periodId][recipient];
    }

    /**
     * @notice Legacy compatibility view. Bungalow id is ignored in V8 model.
     */
    function hasClaimed(
        uint256 periodId,
        bytes32,
        address recipient
    ) external view returns (bool) {
        return periodClaimed[periodId][recipient];
    }

    function getNonce(address recipient) external view returns (uint256) {
        return nonces[recipient];
    }

    /**
     * @notice Legacy compatibility batch view. Bungalow ids are ignored in V8 model.
     */
    function hasClaimedBatch(
        uint256[] calldata _periodIds,
        bytes32[] calldata _bungalowIds,
        address[] calldata _recipients
    ) external view returns (bool[] memory claimed) {
        uint256 length = _periodIds.length;
        if (length != _bungalowIds.length || length != _recipients.length) revert ArrayLengthMismatch();
        claimed = new bool[](_periodIds.length);
        for (uint256 i = 0; i < length; i++) {
            claimed[i] = periodClaimed[_periodIds[i]][_recipients[i]];
        }
    }

    /**
     * @notice Helper: compute hash over canonical offchain breakdown payload bytes.
     */
    function computeBreakdownHash(
        bytes calldata canonicalBreakdownPayload
    ) external pure returns (bytes32) {
        return keccak256(canonicalBreakdownPayload);
    }

    /**
     * @notice Helper: compute current period id using UTC noon reset.
     */
    function currentPeriodId() external view returns (uint256) {
        if (block.timestamp < REWARD_RESET_OFFSET_SECONDS) {
            return 0;
        }
        return (block.timestamp - REWARD_RESET_OFFSET_SECONDS) / 86400;
    }
}
