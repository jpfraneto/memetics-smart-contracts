// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/V1_DMT_LAGOON.sol";

/**
 * @title MockJBM
 * @notice Mock burnable ERC20 token for testing
 */
contract MockJBM {
    string public name = "Jungle Bay Meme";
    string public symbol = "JBM";
    uint8 public decimals = 18;
    uint256 public totalSupply;

    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    event Transfer(address indexed from, address indexed to, uint256 value);
    event Approval(address indexed owner, address indexed spender, uint256 value);

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
        totalSupply += amount;
        emit Transfer(address(0), to, amount);
    }

    function burn(uint256 amount) external {
        require(balanceOf[msg.sender] >= amount, "Insufficient balance");
        balanceOf[msg.sender] -= amount;
        totalSupply -= amount;
        emit Transfer(msg.sender, address(0), amount);
    }

    function burnFrom(address account, uint256 amount) external {
        require(allowance[account][msg.sender] >= amount, "Insufficient allowance");
        require(balanceOf[account] >= amount, "Insufficient balance");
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
        require(balanceOf[msg.sender] >= amount, "Insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        emit Transfer(msg.sender, to, amount);
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        require(allowance[from][msg.sender] >= amount, "Insufficient allowance");
        require(balanceOf[from] >= amount, "Insufficient balance");
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        emit Transfer(from, to, amount);
        return true;
    }
}

contract DMTLagoonV1Test is Test {
    DMTLagoonV1 public lagoon;
    MockJBM public jbm;

    address public owner = address(1);
    address public alice = address(2);
    address public bob = address(3);

    uint256 public constant MESSAGE_COST = 10 * 1e18;
    uint256 public constant BUNGALOW_COST = 0;

    function setUp() public {
        // Deploy mock JBM
        jbm = new MockJBM();

        // Deploy lagoon
        vm.prank(owner);
        lagoon = new DMTLagoonV1(owner, address(jbm), MESSAGE_COST, BUNGALOW_COST);

        // Mint JBM to test users
        jbm.mint(alice, 10000 * 1e18);
        jbm.mint(bob, 10000 * 1e18);

        // Approve lagoon to spend JBM
        vm.prank(alice);
        jbm.approve(address(lagoon), type(uint256).max);
        vm.prank(bob);
        jbm.approve(address(lagoon), type(uint256).max);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    BUNGALOW CREATION TESTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function test_CreateBungalow() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow(
            "solana",
            "DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263",
            "ipfs://QmTest123",
            "Bonk Dog"
        );

        assertEq(bungalowId, 1);
        assertEq(lagoon.bungalowCount(), 1);

        DMTLagoonV1.Bungalow memory b = lagoon.getBungalow(bungalowId);
        assertEq(b.creator, alice);
        assertEq(b.chainName, "solana");
        assertEq(b.tokenAddress, "DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263");
        assertEq(b.imageURI, "ipfs://QmTest123");
        assertEq(b.name, "Bonk Dog");
        assertTrue(b.active);
    }

    function test_CreateBungalow_UpgradesRole() public {
        assertEq(uint256(lagoon.getUserRole(alice)), uint256(DMTLagoonV1.UserRole.Visitor));

        vm.prank(alice);
        lagoon.createBungalow("ethereum", "0x1234", "ipfs://image", "Test Token");

        assertEq(uint256(lagoon.getUserRole(alice)), uint256(DMTLagoonV1.UserRole.BungalowMaintainer));
    }

    function test_CreateBungalow_RevertsDuplicate() public {
        vm.prank(alice);
        lagoon.createBungalow("solana", "TokenAddress123", "ipfs://img", "Test");

        vm.prank(bob);
        vm.expectRevert(
            abi.encodeWithSelector(
                DMTLagoonV1.BungalowAlreadyExists.selector,
                "solana",
                "TokenAddress123"
            )
        );
        lagoon.createBungalow("solana", "TokenAddress123", "ipfs://img2", "Another Test");
    }

    function test_CreateBungalow_RevertsEmptyName() public {
        vm.prank(alice);
        vm.expectRevert(DMTLagoonV1.EmptyString.selector);
        lagoon.createBungalow("solana", "token", "ipfs://img", "");
    }

    function test_CreateBungalow_RevertsNameTooLong() public {
        string memory longName = "This is a very long name that exceeds the maximum allowed length of 64 characters for bungalow names";

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                DMTLagoonV1.NameTooLong.selector,
                bytes(longName).length,
                64
            )
        );
        lagoon.createBungalow("solana", "token", "ipfs://img", longName);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    MESSAGE POSTING TESTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function test_PostMessage() public {
        // Create a bungalow first
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Jungle Bay");

        uint256 aliceBalanceBefore = jbm.balanceOf(alice);

        // Post a message
        vm.prank(alice);
        uint256 messageId = lagoon.postMessage(bungalowId, "https://junglebay.xyz/amazing-art");

        assertEq(messageId, 1);
        assertEq(lagoon.messageCount(), 1);

        // Check JBM was burned
        assertEq(jbm.balanceOf(alice), aliceBalanceBefore - MESSAGE_COST);

        // Check message details
        DMTLagoonV1.Message memory m = lagoon.getMessage(messageId);
        assertEq(m.bungalowId, bungalowId);
        assertEq(m.author, alice);
        assertEq(m.content, "https://junglebay.xyz/amazing-art");
        assertEq(m.jbmBurned, MESSAGE_COST);
    }

    function test_PostMessage_UpgradesVisitorToArtist() public {
        // Create bungalow as alice
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Jungle Bay");

        // Bob is a visitor
        assertEq(uint256(lagoon.getUserRole(bob)), uint256(DMTLagoonV1.UserRole.Visitor));

        // Bob posts a message
        vm.prank(bob);
        lagoon.postMessage(bungalowId, "https://mylink.com");

        // Bob is now an artist
        assertEq(uint256(lagoon.getUserRole(bob)), uint256(DMTLagoonV1.UserRole.Artist));
    }

    function test_PostMessage_TracksUniqueContributions() public {
        // Create two bungalows
        vm.prank(alice);
        uint256 bungalow1 = lagoon.createBungalow("base", "0xToken1", "ipfs://1", "Token 1");
        vm.prank(alice);
        uint256 bungalow2 = lagoon.createBungalow("base", "0xToken2", "ipfs://2", "Token 2");

        // Bob posts to first bungalow
        vm.prank(bob);
        lagoon.postMessage(bungalow1, "Link 1");

        DMTLagoonV1.UserStats memory stats = lagoon.getUserStats(bob);
        assertEq(stats.uniqueBungalowsContributed, 1);

        // Bob posts again to first bungalow (should not increase unique count)
        vm.prank(bob);
        lagoon.postMessage(bungalow1, "Link 2");

        stats = lagoon.getUserStats(bob);
        assertEq(stats.uniqueBungalowsContributed, 1);

        // Bob posts to second bungalow (should increase unique count)
        vm.prank(bob);
        lagoon.postMessage(bungalow2, "Link 3");

        stats = lagoon.getUserStats(bob);
        assertEq(stats.uniqueBungalowsContributed, 2);
    }

    function test_PostMessage_RevertsMessageTooLong() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Test");

        // Create a message longer than 280 characters
        string memory longMessage = "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit.";

        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(
                DMTLagoonV1.MessageTooLong.selector,
                bytes(longMessage).length,
                280
            )
        );
        lagoon.postMessage(bungalowId, longMessage);
    }

    function test_PostMessage_RevertsBungalowNotFound() public {
        vm.prank(alice);
        vm.expectRevert(
            abi.encodeWithSelector(DMTLagoonV1.BungalowNotFound.selector, 999)
        );
        lagoon.postMessage(999, "Hello");
    }

    function test_PostMessage_RevertsInsufficientBalance() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Test");

        address broke = address(4);
        vm.prank(broke);
        jbm.approve(address(lagoon), type(uint256).max);

        vm.prank(broke);
        vm.expectRevert(
            abi.encodeWithSelector(DMTLagoonV1.InsufficientJbmBalance.selector, MESSAGE_COST, 0)
        );
        lagoon.postMessage(bungalowId, "I'm broke");
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    HEAT CALCULATION TESTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function test_Heat_StartsAtZero() public view {
        assertEq(lagoon.getHeat(alice), 0);
    }

    function test_Heat_IncreasesWithBungalowCreation() public {
        uint256 heatBefore = lagoon.getHeat(alice);

        vm.prank(alice);
        lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Test");

        uint256 heatAfter = lagoon.getHeat(alice);
        assertTrue(heatAfter > heatBefore);
    }

    function test_Heat_IncreasesWithMessages() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Test");

        uint256 heatBefore = lagoon.getHeat(bob);

        vm.prank(bob);
        lagoon.postMessage(bungalowId, "Message 1");

        uint256 heatAfter = lagoon.getHeat(bob);
        assertTrue(heatAfter > heatBefore);
    }

    function test_Heat_MaxIs100() public {
        // Create many bungalows and post many messages to maximize heat
        for (uint i = 0; i < 10; i++) {
            vm.prank(alice);
            lagoon.createBungalow(
                "chain",
                string(abi.encodePacked("token", vm.toString(i))),
                "ipfs://img",
                string(abi.encodePacked("Name", vm.toString(i)))
            );
        }

        // Post to all bungalows
        for (uint i = 1; i <= 10; i++) {
            vm.prank(alice);
            lagoon.postMessage(i, "Message");
        }

        // Post many more messages
        for (uint i = 0; i < 100; i++) {
            vm.prank(alice);
            lagoon.postMessage(1, "Msg");
        }

        uint256 heat = lagoon.getHeat(alice);
        assertLe(heat, 100);
    }

    function test_Heat_DecreasesWithInactivity() public {
        vm.prank(alice);
        lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Test");

        uint256 heatRecent = lagoon.getHeat(alice);

        // Fast forward 31 days
        vm.warp(block.timestamp + 31 days);

        uint256 heatLater = lagoon.getHeat(alice);
        assertTrue(heatLater < heatRecent);
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    ADMIN FUNCTION TESTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function test_SetJbmCosts() public {
        vm.prank(owner);
        lagoon.setJbmCosts(5 * 1e18, 100 * 1e18);

        assertEq(lagoon.jbmCostPerMessage(), 5 * 1e18);
        assertEq(lagoon.jbmCostPerBungalow(), 100 * 1e18);
    }

    function test_SetJbmCosts_RevertsNonOwner() public {
        vm.prank(alice);
        vm.expectRevert();
        lagoon.setJbmCosts(0, 0);
    }

    function test_SetNetEnabled() public {
        assertTrue(lagoon.netEnabled());

        vm.prank(owner);
        lagoon.setNetEnabled(false);

        assertFalse(lagoon.netEnabled());
    }

    function test_SetBungalowStatus() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Test");

        assertTrue(lagoon.getBungalow(bungalowId).active);

        vm.prank(owner);
        lagoon.setBungalowStatus(bungalowId, false);

        assertFalse(lagoon.getBungalow(bungalowId).active);

        // Cannot post to inactive bungalow
        vm.prank(bob);
        vm.expectRevert(
            abi.encodeWithSelector(DMTLagoonV1.BungalowNotActive.selector, bungalowId)
        );
        lagoon.postMessage(bungalowId, "Test");
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    MAINTAINER FUNCTION TESTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function test_UpdateBungalowImage() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://old", "Test");

        vm.prank(alice);
        lagoon.updateBungalowImage(bungalowId, "ipfs://new");

        assertEq(lagoon.getBungalow(bungalowId).imageURI, "ipfs://new");
    }

    function test_UpdateBungalowImage_RevertsNonCreator() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://old", "Test");

        vm.prank(bob);
        vm.expectRevert(
            abi.encodeWithSelector(DMTLagoonV1.NotBungalowCreator.selector, bungalowId, bob)
        );
        lagoon.updateBungalowImage(bungalowId, "ipfs://new");
    }

    // ═══════════════════════════════════════════════════════════════════════════════════════════
    //                                    VIEW FUNCTION TESTS
    // ═══════════════════════════════════════════════════════════════════════════════════════════

    function test_GetBungalowMessages_Pagination() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("base", "0xJBM", "ipfs://jbm", "Test");

        // Post 5 messages
        for (uint i = 0; i < 5; i++) {
            vm.prank(alice);
            lagoon.postMessage(bungalowId, string(abi.encodePacked("Msg", vm.toString(i))));
        }

        // Get first 2 messages
        uint256[] memory first2 = lagoon.getBungalowMessages(bungalowId, 0, 2);
        assertEq(first2.length, 2);
        assertEq(first2[0], 1);
        assertEq(first2[1], 2);

        // Get messages 3-4
        uint256[] memory middle = lagoon.getBungalowMessages(bungalowId, 2, 2);
        assertEq(middle.length, 2);
        assertEq(middle[0], 3);
        assertEq(middle[1], 4);

        // Get last message
        uint256[] memory last = lagoon.getBungalowMessages(bungalowId, 4, 10);
        assertEq(last.length, 1);
        assertEq(last[0], 5);
    }

    function test_GetBungalowByChainToken() public {
        vm.prank(alice);
        uint256 bungalowId = lagoon.createBungalow("solana", "BonkToken", "ipfs://bonk", "Bonk");

        uint256 found = lagoon.getBungalowByChainToken("solana", "BonkToken");
        assertEq(found, bungalowId);

        uint256 notFound = lagoon.getBungalowByChainToken("ethereum", "BonkToken");
        assertEq(notFound, 0);
    }

    function test_GetUserBungalows() public {
        vm.prank(alice);
        lagoon.createBungalow("base", "0x1", "ipfs://1", "One");
        vm.prank(alice);
        lagoon.createBungalow("base", "0x2", "ipfs://2", "Two");

        uint256[] memory aliceBungalows = lagoon.getUserBungalows(alice);
        assertEq(aliceBungalows.length, 2);
        assertEq(aliceBungalows[0], 1);
        assertEq(aliceBungalows[1], 2);
    }
}
