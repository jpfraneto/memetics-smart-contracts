// scripts/seedBungalows.ts
import { createWalletClient, createPublicClient, http, parseAbi } from "viem";
import { base } from "viem/chains";
import { privateKeyToAccount } from "viem/accounts";

// Contract address
const CONTRACT_ADDRESS = "0x0830b3aE82Ae67b371Ef8E77F5Cda3f23E00beBC";

// ABI for the functions we need
const abi = parseAbi([
  "function ownerBatchCreateBungalows((string chain, string tokenAddress, string imageURI, string name)[] inputs) external returns (uint256[])",
  "function bungalowCount() external view returns (uint256)",
]);

// Bungalows to seed
const bungalows = [
  // 1. Jungle Bay Collection (NFT - no token address, use collection address)
  {
    chain: "ethereum",
    tokenAddress: "0xd37264c71e9af940e49795f0d3a8336afaafdda9",
    imageURI: "https://junglebayisland.com/images/jungle-bay.jpg",
    name: "Jungle Bay Collection",
  },
  // 2. JBM on Base
  {
    chain: "base",
    tokenAddress: "0x3313338fe4bb2a166b81483bfcb2d4a6a1ebba8d",
    imageURI: "https://junglebayisland.com/images/jungle-bay-memes.png",
    name: "Jungle Bay Memes",
  },
  // 3. BOBO on Base
  {
    chain: "base",
    tokenAddress: "0x570b1533f6daa82814b25b62b5c7c4c55eb83947",
    imageURI: "https://junglebayisland.com/images/bobo.png",
    name: "BOBO",
  },
  // 4. BRAINLET on Solana
  {
    chain: "solana",
    tokenAddress: "8NNXWrWVctNw1UFeaBypffimTdcLCcD8XJzHvYsmgwpF",
    imageURI: "https://junglebayisland.com/images/brainlet.png",
    name: "BRAINLET",
  },
  // 5. mfer on Ethereum
  {
    chain: "ethereum",
    tokenAddress: "0xe3086852a4b125803c815a158249ae468a3254ca",
    imageURI: "https://junglebayisland.com/images/mfercoin.png",
    name: "mfer",
  },
  // 6. Vibe Market (platform - use a placeholder or contract address)
  {
    chain: "base",
    tokenAddress: "vibe.market",
    imageURI: "https://junglebayisland.com/images/vibechain.jpg",
    name: "Vibe Market",
  },
  // 7. BNKR on Base
  {
    chain: "base",
    tokenAddress: "0x22af33fe49fd1fa80c7149773dde5890d3c76f3b",
    imageURI: "https://junglebayisland.com/images/bankr.png",
    name: "BNKR",
  },
  // 8. PEPE on Ethereum
  {
    chain: "ethereum",
    tokenAddress: "0x6982508145454ce325ddbe47a25d4ec3d2311933",
    imageURI: "https://junglebayisland.com/images/pepe.png",
    name: "PEPE",
  },
  // 9. RIZZ on Base
  {
    chain: "base",
    tokenAddress: "0x58d6e314755c2668f3d7358cc7a7a06c4314b238",
    imageURI: "https://junglebayisland.com/images/rizz.png",
    name: "RIZZ",
  },
  // 10. DRB on Base
  {
    chain: "base",
    tokenAddress: "0x3ec2156d4c0a9cbdab4a016633b7bcf6a8d68ea2",
    imageURI: "https://junglebayisland.com/images/drb.jpg",
    name: "DebtReliefBot",
  },
  // 11. ALPHA on Base
  {
    chain: "base",
    tokenAddress: "0x3d01fe5a38ddbd307fdd635b4cb0e29681226d6f",
    imageURI: "https://junglebayisland.com/images/alpha.png",
    name: "ALPHA",
  },
  // 12. QR on Base
  {
    chain: "base",
    tokenAddress: "0x2b5050f01d64fbb3e4ac44dc07f0732bfb5ecadf",
    imageURI: "https://junglebayisland.com/images/qr.webp",
    name: "QR",
  },
  // 13. TOWELI on Base
  {
    chain: "base",
    tokenAddress: "0x279e7cfdeddea6bc78d59bc17798113ad278f9d",
    imageURI: "https://junglebayisland.com/images/toweli.png",
    name: "TOWELI",
  },
];

async function main() {
  // Get private key from environment
  const privateKey = process.env.PRIVATE_KEY;
  if (!privateKey) {
    throw new Error("PRIVATE_KEY environment variable not set");
  }

  // Create account from private key
  const account = privateKeyToAccount(`0x${privateKey.replace("0x", "")}`);

  console.log("==============================================");
  console.log("  SEEDING BUNGALOWS - JUNGLE BAY ISLAND");
  console.log("==============================================\n");
  console.log("Account:", account.address);
  console.log("Contract:", CONTRACT_ADDRESS);
  console.log("Bungalows to create:", bungalows.length);
  console.log("");

  // Create clients
  const publicClient = createPublicClient({
    chain: base,
    transport: http(),
  });

  const walletClient = createWalletClient({
    account,
    chain: base,
    transport: http(),
  });

  // Check current bungalow count
  const currentCount = await publicClient.readContract({
    address: CONTRACT_ADDRESS,
    abi,
    functionName: "bungalowCount",
  });
  console.log("Current bungalow count:", currentCount.toString());

  // Log what we're creating
  console.log("\nBungalows to create:");
  bungalows.forEach((b, i) => {
    console.log(
      `  ${i + 1}. ${b.name} (${b.chain}:${b.tokenAddress.slice(0, 10)}...)`,
    );
  });

  console.log("\nSending transaction...\n");

  // Send transaction
  const hash = await walletClient.writeContract({
    address: CONTRACT_ADDRESS,
    abi,
    functionName: "ownerBatchCreateBungalows",
    args: [bungalows],
  });

  console.log("Transaction hash:", hash);
  console.log("Waiting for confirmation...\n");

  // Wait for confirmation
  const receipt = await publicClient.waitForTransactionReceipt({ hash });

  console.log("==============================================");
  console.log("  SUCCESS!");
  console.log("==============================================\n");
  console.log("Block:", receipt.blockNumber.toString());
  console.log("Gas used:", receipt.gasUsed.toString());
  console.log("");

  // Check new count
  const newCount = await publicClient.readContract({
    address: CONTRACT_ADDRESS,
    abi,
    functionName: "bungalowCount",
  });
  console.log("New bungalow count:", newCount.toString());

  console.log("\nTopics for NET Protocol:");
  bungalows.forEach((b, i) => {
    console.log(`  ${i + 1}. ${b.chain}:${b.tokenAddress}`);
  });
}

main().catch(console.error);
