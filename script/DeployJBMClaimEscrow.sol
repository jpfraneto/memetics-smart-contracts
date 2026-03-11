// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";
import "../src/JBMClaimEscrow.sol";

/**
 * @title DeployJBMClaimEscrow
 * @notice Deployment script for the JBM Claim Escrow contract on Base mainnet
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
 *      forge script script/DeployJBMClaimEscrow.sol:DeployJBMClaimEscrow \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        --broadcast \
 *        --verify \
 *        --etherscan-api-key $BASESCAN_API_KEY \
 *        -vvvv
 *
 *   4. For a dry run (simulation without broadcasting):
 *      forge script script/DeployJBMClaimEscrow.sol:DeployJBMClaimEscrow \
 *        --rpc-url $BASE_MAINNET_RPC_URL \
 *        --private-key $PRIVATE_KEY \
 *        -vvvv
 */
contract DeployJBMClaimEscrow is Script {
    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    DEPLOYMENT CONFIGURATION
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    // JBM Token address on Base mainnet
    // Can be set via environment variable or hardcoded here
    address constant JBM_TOKEN = 0x3313338Fe4bB2A166B81483bfCb2d4A6A1ebBa8D;

    // Game backend signer address (signs claim requests)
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
        console.log("  JBM CLAIM ESCROW DEPLOYMENT - BASE MAINNET");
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

        // Deploy JBMClaimEscrow
        JBMClaimEscrow escrowContract = new JBMClaimEscrow(jbmToken, claimSigner);

        vm.stopBroadcast();

        // ─────────────────────────────────────────────────────────────────────
        // POST-DEPLOYMENT LOGGING
        // ─────────────────────────────────────────────────────────────────────

        console.log("");
        console.log("==============================================");
        console.log("  DEPLOYMENT SUCCESSFUL");
        console.log("==============================================");
        console.log("");
        console.log("JBMClaimEscrow deployed to:", address(escrowContract));
        console.log("");
        console.log("Configuration:");
        console.log("  - Admin:", escrowContract.admin());
        console.log("  - JBM Token:", escrowContract.tokenContract());
        console.log("  - Signer:", escrowContract.signer());
        console.log("");
        console.log("Next steps:");
        console.log("  1. Verify contract on BaseScan (if not auto-verified)");
        console.log("  2. Fund your chosen escrow address with JBM and approve this contract");
        console.log("  3. Ensure the signer address has the correct private key for EIP-712 claims");
        console.log("  4. Test claim flow with a valid signature");
        console.log("  5. Optionally rotate admin if using multisig");
        console.log("");
    }
}

