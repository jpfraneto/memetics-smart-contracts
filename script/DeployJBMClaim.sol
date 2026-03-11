// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/JBMClaim.sol";

/**
 * @title DeployJBMClaim
 * @notice Deployment script for the JBM Claim contract on Base mainnet
 *
 * Usage:
 *   1. Set up your .env file with:
 *      - PRIVATE_KEY=your_private_key
 *      - BASE_MAINNET_RPC_URL=your_base_rpc_url
 *      - BASESCAN_API_KEY=your_basescan_api_key
 *      - JBM_TOKEN=0x... (JBM token address)
 *      - CLAIM_SIGNER=0x... (Game backend signer address)
 *
 *   2. Load environment variables:
 *      source .env
 *
 *   3. Run the deployment:
 *      forge script script/DeployJBMClaim.sol:DeployJBMClaim \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        --broadcast \
 *        --verify \
 *        --etherscan-api-key $BASESCAN_API_KEY \
 *        -vvvv
 *
 *   4. For a dry run (simulation without broadcasting):
 *      forge script script/DeployJBMClaim.sol:DeployJBMClaim \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        -vvvv
 */
contract DeployJBMClaim is Script {
    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    DEPLOYMENT CONFIGURATION
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    // JBM Token address on Base mainnet
    // Can be set via environment variable or hardcoded here
    address constant JBM_TOKEN = 0x3313338Fe4bB2A166B81483bfCb2d4A6A1ebBa8D;

    // Game backend signer address (signs claim requests)
    // TODO: Replace this with the actual signer address before deployment
    // This should be the address that holds the private key used to sign EIP-712 claims
    address constant CLAIM_SIGNER = address(0);

    function run() external {
        // ─────────────────────────────────────────────────────────────────────
        // PRE-DEPLOYMENT VALIDATION
        // ─────────────────────────────────────────────────────────────────────

        // Try to get from environment variable first, fallback to constant
        address jbmToken = JBM_TOKEN;
        try vm.envAddress("JBM_TOKEN") returns (address envToken) {
            jbmToken = envToken;
        } catch {}

        address claimSigner = CLAIM_SIGNER;
        try vm.envAddress("CLAIM_SIGNER") returns (address envSigner) {
            claimSigner = envSigner;
        } catch {}

        require(jbmToken != address(0), "JBM_TOKEN address must be set before deployment");
        require(claimSigner != address(0), "CLAIM_SIGNER address must be set before deployment");

        // Get deployer address from private key
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("==============================================");
        console.log("  JBM CLAIM DEPLOYMENT - BASE MAINNET");
        console.log("==============================================");
        console.log("");
        console.log("Deployer:", deployer);
        console.log("JBM Token:", jbmToken);
        console.log("Claim Signer:", claimSigner);
        console.log("");

        // ─────────────────────────────────────────────────────────────────────
        // DEPLOYMENT
        // ─────────────────────────────────────────────────────────────────────

        vm.startBroadcast(deployerPrivateKey);

        // Deploy JBMClaim
        JBMClaim claimContract = new JBMClaim(
            jbmToken,
            claimSigner
        );

        vm.stopBroadcast();

        // ─────────────────────────────────────────────────────────────────────
        // POST-DEPLOYMENT LOGGING
        // ─────────────────────────────────────────────────────────────────────

        console.log("");
        console.log("==============================================");
        console.log("  DEPLOYMENT SUCCESSFUL");
        console.log("==============================================");
        console.log("");
        console.log("JBMClaim deployed to:", address(claimContract));
        console.log("");
        console.log("Configuration:");
        console.log("  - Owner:", claimContract.owner());
        console.log("  - JBM Token:", address(claimContract.token()));
        console.log("  - Signer:", claimContract.signer());
        console.log("");
        console.log("Next steps:");
        console.log("  1. Verify contract on BaseScan (if not auto-verified)");
        console.log("  2. Transfer JBM tokens to the claim contract");
        console.log("  3. Ensure the signer address has the correct private key");
        console.log("  4. Test claim flow with a valid signature");
        console.log("  5. Optionally transfer ownership if using multisig");
        console.log("");
    }
}

/**
 * @title DeployJBMClaimTestnet
 * @notice Deployment script for testing on Base Sepolia testnet
 *
 * Usage:
 *   forge script script/DeployJBMClaim.sol:DeployJBMClaimTestnet \
 *     --rpc-url https://sepolia.base.org \
 *     --private-key $PRIVATE_KEY \
 *     --broadcast \
 *     -vvvv
 */
contract DeployJBMClaimTestnet is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        // For testnet, use deployer as signer (you can change this)
        address testSigner = deployer;

        console.log("==============================================");
        console.log("  JBM CLAIM DEPLOYMENT - BASE SEPOLIA TESTNET");
        console.log("==============================================");
        console.log("");
        console.log("Deployer:", deployer);
        console.log("Test Signer:", testSigner);

        vm.startBroadcast(deployerPrivateKey);

        // For testnet, we deploy a mock JBM token first
        MockERC20 mockJBM = new MockERC20("Jungle Bay Meme", "JBM", 18);

        // Deploy JBMClaim with mock JBM
        JBMClaim claimContract = new JBMClaim(
            address(mockJBM),
            testSigner
        );

        // Mint some test tokens to the claim contract
        mockJBM.mint(address(claimContract), 1_000_000 * 1e18);

        vm.stopBroadcast();

        console.log("");
        console.log("==============================================");
        console.log("  TESTNET DEPLOYMENT SUCCESSFUL");
        console.log("==============================================");
        console.log("");
        console.log("Mock JBM Token:", address(mockJBM));
        console.log("JBMClaim:", address(claimContract));
        console.log("");
        console.log("Test tokens minted to claim contract: 1,000,000 JBM");
        console.log("");
        console.log("To test:");
        console.log("  1. Generate EIP-712 signature with testSigner private key");
        console.log("  2. Call claimContract.claim(amount, deadline, signature)");
        console.log("  3. Check claimed status: claimContract.hasClaimed(user)");
        console.log("  4. Check amount claimed: claimContract.amountClaimed(user)");
        console.log("  5. Check if window is open: claimContract.isClaimWindowOpen()");
        console.log("  6. Check window closes at: claimContract.claimWindowClosesAt()");
        console.log("");
        console.log("Note: After first claim, window stays open for 30 minutes only");
        console.log("");
    }
}

/**
 * @title MockERC20
 * @notice Simple ERC20 mock for testing purposes
 */
contract MockERC20 {
    string public name;
    string public symbol;
    uint8 public decimals;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    constructor(string memory _name, string memory _symbol, uint8 _decimals) {
        name = _name;
        symbol = _symbol;
        decimals = _decimals;
    }

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
        emit Transfer(address(0), to, amount);
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        emit Approval(msg.sender, spender, amount);
        return true;
    }

    function transfer(address to, uint256 amount) external returns (bool) {
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}
