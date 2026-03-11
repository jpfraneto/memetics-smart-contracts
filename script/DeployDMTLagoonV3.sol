// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/V3_DMT_LAGOON.sol";

/**
 * @title DeployDMTLagoonV3
 * @notice Deployment script for the DMT Lagoon V3 contract on Base mainnet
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
 *      forge script script/DeployDMTLagoonV3.sol:DeployDMTLagoonV3 \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        --broadcast \
 *        --verify \
 *        --etherscan-api-key $BASESCAN_API_KEY \
 *        -vvvv
 *
 *   4. For a dry run (simulation without broadcasting):
 *      forge script script/DeployDMTLagoonV3.sol:DeployDMTLagoonV3 \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        -vvvv
 */
contract DeployDMTLagoonV3 is Script {
    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    DEPLOYMENT CONFIGURATION
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    // JBM Token address on Base mainnet (must be burnable)
    // TODO: Replace this with the actual JBM token address before deployment
    address constant JBM_TOKEN = 0x3313338Fe4bB2A166B81483bfCb2d4A6A1ebBa8D;

    // Cost to create a bungalow (in JBM tokens, 18 decimals)
    // Default: 0 (permissionless creation)
    uint256 constant JBM_COST_PER_BUNGALOW = 0;

    function run() external {
        // ─────────────────────────────────────────────────────────────────────
        // PRE-DEPLOYMENT VALIDATION
        // ─────────────────────────────────────────────────────────────────────

        require(JBM_TOKEN != address(0), "JBM_TOKEN address must be set before deployment");

        // Get deployer address from private key
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("==============================================");
        console.log("  DMT LAGOON V3 DEPLOYMENT - BASE MAINNET");
        console.log("==============================================");
        console.log("");
        console.log("Deployer:", deployer);
        console.log("JBM Token:", JBM_TOKEN);
        console.log("JBM Cost per Bungalow:", JBM_COST_PER_BUNGALOW / 1e18, "JBM");
        console.log("");

        // ─────────────────────────────────────────────────────────────────────
        // DEPLOYMENT
        // ─────────────────────────────────────────────────────────────────────

        vm.startBroadcast(deployerPrivateKey);

        // Deploy JungleBayIslandV3
        JungleBayIslandV3 lagoon = new JungleBayIslandV3(
            deployer,
            JBM_TOKEN,
            JBM_COST_PER_BUNGALOW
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
        console.log("JungleBayIslandV3 deployed to:", address(lagoon));
        console.log("");
        console.log("Configuration:");
        console.log("  - Owner:", lagoon.owner());
        console.log("  - JBM Token:", address(lagoon.jbmToken()));
        console.log("  - Bungalow Cost:", lagoon.jbmCostPerBungalow() / 1e18, "JBM");
        console.log("");
        console.log("Next steps:");
        console.log("  1. Verify contract on BaseScan (if not auto-verified)");
        console.log("  2. Create initial bungalows via createBungalow()");
        console.log("  3. Optionally adjust cost via setJbmCost()");
        console.log("  4. Optionally transfer ownership if using multisig");
        console.log("");
    }
}

/**
 * @title DeployDMTLagoonV3Testnet
 * @notice Deployment script for testing on Base Sepolia testnet
 *
 * Usage:
 *   forge script script/DeployDMTLagoonV3.sol:DeployDMTLagoonV3Testnet \
 *     --rpc-url https://sepolia.base.org \
 *     --private-key $PRIVATE_KEY \
 *     --broadcast \
 *     -vvvv
 */
contract DeployDMTLagoonV3Testnet is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("==============================================");
        console.log("  DMT LAGOON V3 DEPLOYMENT - BASE SEPOLIA TESTNET");
        console.log("==============================================");
        console.log("");
        console.log("Deployer:", deployer);

        vm.startBroadcast(deployerPrivateKey);

        // For testnet, we deploy a mock JBM token first
        MockBurnableERC20 mockJBM = new MockBurnableERC20("Jungle Bay Meme", "JBM", 18);

        // Deploy JungleBayIslandV3 with mock JBM
        // Free bungalow creation for testing
        JungleBayIslandV3 lagoon = new JungleBayIslandV3(
            deployer,
            address(mockJBM),
            0  // Free bungalow creation
        );

        // Mint some test tokens to deployer
        mockJBM.mint(deployer, 1_000_000 * 1e18);

        vm.stopBroadcast();

        console.log("");
        console.log("==============================================");
        console.log("  TESTNET DEPLOYMENT SUCCESSFUL");
        console.log("==============================================");
        console.log("");
        console.log("Mock JBM Token:", address(mockJBM));
        console.log("JungleBayIslandV3:", address(lagoon));
        console.log("");
        console.log("Test tokens minted to deployer: 1,000,000 JBM");
        console.log("");
        console.log("To test:");
        console.log("  1. Approve JBM tokens: mockJBM.approve(lagoon, amount)");
        console.log("  2. Create a bungalow: lagoon.createBungalow(chain, token, image, name)");
        console.log("  3. Check heat: lagoon.getHeat(deployer)");
        console.log("");
    }
}

/**
 * @title MockBurnableERC20
 * @notice Simple burnable ERC20 mock for testing purposes
 */
contract MockBurnableERC20 {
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

    function burn(uint256 amount) external {
        balanceOf[msg.sender] -= amount;
        totalSupply -= amount;
        emit Transfer(msg.sender, address(0), amount);
    }

    function burnFrom(address account, uint256 amount) external {
        allowance[account][msg.sender] -= amount;
        balanceOf[account] -= amount;
        totalSupply -= amount;
        emit Transfer(account, address(0), amount);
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
