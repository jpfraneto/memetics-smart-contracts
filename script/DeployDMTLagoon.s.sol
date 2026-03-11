// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/V0_DMT_LAGOON.sol";

/**
 * @title DeployDMTLagoon
 * @notice Deployment script for the DMT Lagoon contract on Base mainnet
 *
 * Usage:
 *   1. Set up your .env file with:
 *      - PRIVATE_KEY=your_private_key
 *      - BASE_MAINNET_RPC_URL=your_base_rpc_url
 *      - BASESCAN_API_KEY=your_basescan_api_key
 *
 *   2. Load environment variables:
 *      source .env
 *
 *   3. Run the deployment:
 *      forge script script/DeployDMTLagoon.s.sol:DeployDMTLagoon \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        --broadcast \
 *        --verify \
 *        --etherscan-api-key $BASESCAN_API_KEY \
 *        -vvvv
 *
 *   4. For a dry run (simulation without broadcasting):
 *      forge script script/DeployDMTLagoon.s.sol:DeployDMTLagoon \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        -vvvv
 */
contract DeployDMTLagoon is Script {
    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    DEPLOYMENT CONFIGURATION
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    // JBM Token address on Base mainnet
    // TODO: Replace this with the actual JBM token address before deployment
    address constant JBM_TOKEN = 0x3313338Fe4bB2A166B81483bfCb2d4A6A1ebBa8D;

    function run() external {
        // ─────────────────────────────────────────────────────────────────────
        // PRE-DEPLOYMENT VALIDATION
        // ─────────────────────────────────────────────────────────────────────

        require(JBM_TOKEN != address(0), "JBM_TOKEN address must be set before deployment");

        // Get deployer address from private key
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("==============================================");
        console.log("  DMT LAGOON DEPLOYMENT - BASE MAINNET");
        console.log("==============================================");
        console.log("");
        console.log("Deployer:", deployer);
        console.log("JBM Token:", JBM_TOKEN);
        console.log("");

        // ─────────────────────────────────────────────────────────────────────
        // DEPLOYMENT
        // ─────────────────────────────────────────────────────────────────────

        vm.startBroadcast(deployerPrivateKey);

        // Deploy DMTLagoon with deployer as owner and JBM token whitelisted
        DMTLagoon lagoon = new DMTLagoon(deployer, JBM_TOKEN);

        vm.stopBroadcast();

        // ─────────────────────────────────────────────────────────────────────
        // POST-DEPLOYMENT LOGGING
        // ─────────────────────────────────────────────────────────────────────

        console.log("");
        console.log("==============================================");
        console.log("  DEPLOYMENT SUCCESSFUL");
        console.log("==============================================");
        console.log("");
        console.log("DMTLagoon deployed to:", address(lagoon));
        console.log("");
        console.log("Configuration:");
        console.log("  - Owner:", lagoon.owner());
        console.log("  - Whitelist enabled:", lagoon.whitelistEnabled());
        console.log("  - JBM token allowed:", lagoon.isTokenAllowed(JBM_TOKEN));
        console.log("");
        console.log("Next steps:");
        console.log("  1. Verify contract on BaseScan (if not auto-verified)");
        console.log("  2. Add additional tokens via addAllowedToken() or addAllowedTokensBatch()");
        console.log("  3. Optionally transfer ownership if using multisig");
        console.log("");
    }
}

/**
 * @title DeployDMTLagoonTestnet
 * @notice Deployment script for testing on Base Sepolia testnet
 *
 * Usage:
 *   forge script script/DeployDMTLagoon.s.sol:DeployDMTLagoonTestnet \
 *     --rpc-url https://sepolia.base.org \
 *     --private-key $PRIVATE_KEY \
 *     --broadcast \
 *     -vvvv
 */
contract DeployDMTLagoonTestnet is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("==============================================");
        console.log("  DMT LAGOON DEPLOYMENT - BASE SEPOLIA TESTNET");
        console.log("==============================================");
        console.log("");
        console.log("Deployer:", deployer);

        vm.startBroadcast(deployerPrivateKey);

        // For testnet, we deploy a mock JBM token first
        // In production, you would use the real JBM token address
        MockERC20 mockJBM = new MockERC20("Jungle Bay Meme", "JBM", 18);

        // Deploy DMTLagoon with mock JBM
        DMTLagoon lagoon = new DMTLagoon(deployer, address(mockJBM));

        // Mint some test tokens to deployer
        mockJBM.mint(deployer, 1_000_000 * 1e18);

        vm.stopBroadcast();

        console.log("");
        console.log("==============================================");
        console.log("  TESTNET DEPLOYMENT SUCCESSFUL");
        console.log("==============================================");
        console.log("");
        console.log("Mock JBM Token:", address(mockJBM));
        console.log("DMTLagoon:", address(lagoon));
        console.log("");
        console.log("Test tokens minted to deployer: 1,000,000 JBM");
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
