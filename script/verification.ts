// scripts/verifyBungalows.ts
import { createPublicClient, http, parseAbi } from "viem";
import { base } from "viem/chains";

const CONTRACT_ADDRESS = "0x5c1A5a5372A7D7C6d1458E82511F45C36DF7F93c";

const abi = parseAbi([
  "function bungalowCount() external view returns (uint256)",
  "function getBungalow(uint256 bungalowId) external view returns ((uint256 id, address creator, string chain, string tokenAddress, string imageURI, string name, uint256 createdAt, bool active))",
  "function getTopic(uint256 bungalowId) external view returns (string)",
]);

async function main() {
  const client = createPublicClient({
    chain: base,
    transport: http(),
  });

  const count = await client.readContract({
    address: CONTRACT_ADDRESS,
    abi,
    functionName: "bungalowCount",
  });

  console.log("Total bungalows:", count.toString());
  console.log("");

  for (let i = 1; i <= Number(count); i++) {
    const bungalow = await client.readContract({
      address: CONTRACT_ADDRESS,
      abi,
      functionName: "getBungalow",
      args: [BigInt(i)],
    });

    const topic = await client.readContract({
      address: CONTRACT_ADDRESS,
      abi,
      functionName: "getTopic",
      args: [BigInt(i)],
    });

    console.log(`#${i}: ${bungalow.name}`);
    console.log(`    Topic: ${topic}`);
    console.log(`    Active: ${bungalow.active}`);
    console.log("");
  }
}

main().catch(console.error);
