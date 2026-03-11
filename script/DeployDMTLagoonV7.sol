// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/V7_DMT_LAGOON.sol";

/**
 * @title DeployDMTLagoonV7
 * @notice Deployment script for the DMT Lagoon V7 contract on Base mainnet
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
 *      forge script script/DeployDMTLagoonV7.sol:DeployDMTLagoonV7 \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        --broadcast \
 *        --verify \
 *        --etherscan-api-key $BASESCAN_API_KEY \
 *        -vvvv
 *
 *   4. For a dry run (simulation without broadcasting):
 *      forge script script/DeployDMTLagoonV7.sol:DeployDMTLagoonV7 \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        -vvvv
 */
contract DeployDMTLagoonV7 is Script {
    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    DEPLOYMENT CONFIGURATION
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    // JBM Token address on Base mainnet
    address constant JBM_TOKEN = 0x3313338Fe4bB2A166B81483bfCb2d4A6A1ebBa8D;

    // Optional .env: TREASURY and BAYLA_SIGNER (addresses). If unset, deployer is used for both.

    function run() external {
        // ─────────────────────────────────────────────────────────────────────
        // PRE-DEPLOYMENT VALIDATION
        // ─────────────────────────────────────────────────────────────────────

        require(JBM_TOKEN != address(0), "JBM_TOKEN address must be set before deployment");

        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        // Treasury: receives JBM + native token when not in burn mode. Default: deployer.
        address treasury = vm.envOr("TREASURY", deployer);
        if (treasury == address(0)) treasury = deployer;

        // Bayla signer: authorizes content updates. Default: deployer.
        address baylaSigner = vm.envOr("BAYLA_SIGNER", deployer);
        if (baylaSigner == address(0)) baylaSigner = deployer;

        console.log("==============================================");
        console.log("  DMT LAGOON V7 DEPLOYMENT - BASE MAINNET");
        console.log("==============================================");
        console.log("");
        console.log("Deployer:", deployer);
        console.log("JBM Token:", JBM_TOKEN);
        console.log("Treasury:", treasury);
        console.log("Bayla Signer:", baylaSigner);
        console.log("");

        // ─────────────────────────────────────────────────────────────────────
        // DEPLOYMENT
        // ─────────────────────────────────────────────────────────────────────

        vm.startBroadcast(deployerPrivateKey);

        JungleBayIslandV7 lagoon = new JungleBayIslandV7(
            deployer,
            JBM_TOKEN,
            treasury,
            baylaSigner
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
        console.log("JungleBayIslandV7 deployed to:", address(lagoon));
        console.log("");
        console.log("Configuration:");
        console.log("  - Owner:", lagoon.owner());
        console.log("  - JBM Token:", address(lagoon.jbmToken()));
        console.log("  - Treasury:", lagoon.treasury());
        console.log("  - Bayla Signer:", lagoon.baylaSigner());
        console.log("  - Burn Mode:", lagoon.burnMode());
        console.log("  - Chain:", lagoon.CHAIN());
        console.log("");
        console.log("Next steps:");
        console.log("  1. Verify contract on BaseScan (if not auto-verified)");
        console.log("  2. Claim bungalows via claimBungalow() (open to anyone with Bayla sig)");
        console.log("  3. Optionally set treasury/signer via setTreasury() / setBaylaSigner()");
        console.log("  4. Toggle burn mode via setBurnMode() if desired");
        console.log("  5. Transfer ownership if using multisig");
        console.log("");
    }
}

/**
 * @title DeployDMTLagoonV7Testnet
 * @notice Deployment script for testing V7 on Base Sepolia testnet
 *
 * Usage:
 *   forge script script/DeployDMTLagoonV7.sol:DeployDMTLagoonV7Testnet \
 *     --rpc-url https://sepolia.base.org \
 *     --private-key $PRIVATE_KEY \
 *     --broadcast \
 *     -vvvv
 */
contract DeployDMTLagoonV7Testnet is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        console.log("==============================================");
        console.log("  DMT LAGOON V7 DEPLOYMENT - BASE SEPOLIA TESTNET");
        console.log("==============================================");
        console.log("");
        console.log("Deployer:", deployer);

        vm.startBroadcast(deployerPrivateKey);

        MockBurnableERC20 mockJBM = new MockBurnableERC20("Jungle Bay Meme", "JBM", 18);

        JungleBayIslandV7 lagoon = new JungleBayIslandV7(
            deployer,
            address(mockJBM),
            deployer,   // treasury
            deployer    // bayla signer
        );

        mockJBM.mint(deployer, 1_000_000 * 1e18);

        vm.stopBroadcast();

        console.log("");
        console.log("==============================================");
        console.log("  TESTNET DEPLOYMENT SUCCESSFUL");
        console.log("==============================================");
        console.log("");
        console.log("Mock JBM Token:", address(mockJBM));
        console.log("JungleBayIslandV7:", address(lagoon));
        console.log("");
        console.log("Test tokens minted to deployer: 1,000,000 JBM");
        console.log("");
        console.log("To test:");
        console.log("  1. Approve JBM: mockJBM.approve(lagoon, amount)");
        console.log("  2. Claim bungalow: lagoon.claimBungalow(tokenAddress, ipfsHash, name, jbmAmt, nativeAmt, sig, deadline)");
        console.log("  3. Admin takeover: lagoon.adminClaimBungalow(bungalowId, ipfsHash, jbmAmt, nativeAmt, sig, deadline)");
        console.log("  4. Deposit to lagoon: lagoon.depositToLagoon(bungalowId, token, amount)");
        console.log("  5. Check heat: lagoon.getHeat(deployer)");
        console.log("  6. Prime display: lagoon.getCurrentPrimeDisplay() / lagoon.getPrimeDisplayData()");
        console.log("  7. Finalize auction: lagoon.finalizeAuction(spotId)");
        console.log("  8. Bulk view: lagoon.getBungalows(0, 10)");
        console.log("  9. Pause/Unpause: lagoon.pause() / lagoon.unpause()");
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
