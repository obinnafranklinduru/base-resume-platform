// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ResumeProtocol} from "../../src/ResumeProtocol.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";

contract ResumeProtocolTest is Test {
    ResumeProtocol public protocol;
    
    address public admin = makeAddr("admin");
    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public carol = makeAddr("carol");
    address public oracleUser = makeAddr("oracleUser");

    // Replicate Enum for testing
    enum Status { Pending, Active }

    // Events to verify (Must match contract definition exactly)
    event EndorsementMinted(
        uint256 indexed tokenId, 
        address indexed issuer, 
        address indexed recipient, 
        bytes32 skillId,
        string skill,
        Status status
    );
    
    event EndorsementStatusUpdated(
        uint256 indexed tokenId,
        Status status
    );

    event EndorsementRevoked(
        uint256 indexed tokenId,
        address indexed issuer,
        address indexed recipient
    );

    function setUp() public {
        // Deploy
        protocol = new ResumeProtocol();
        
        // Grant Roles
        protocol.grantRole(protocol.DEFAULT_ADMIN_ROLE(), admin);
        protocol.grantRole(protocol.ORACLE_ROLE(), oracleUser);
        
        // Label addresses
        vm.label(admin, "Admin");
        vm.label(alice, "Alice");
        vm.label(bob, "Bob");
        vm.label(carol, "Carol");
        vm.label(oracleUser, "OracleUser");
    }

    // --- 1. Initialization & Metadata ---

    function test_InitialState() public  view {
        assertEq(protocol.name(), "Base Resume Protocol");
        assertEq(protocol.symbol(), "BRP");
        assertTrue(protocol.hasRole(protocol.DEFAULT_ADMIN_ROLE(), admin));
        assertTrue(protocol.hasRole(protocol.ORACLE_ROLE(), oracleUser));
    }

    function test_SupportsInterface() public view {
        bytes4 IERC721InterfaceId = type(IERC721).interfaceId; // 0x80ac58cd
        bytes4 IERC165InterfaceId = type(IERC165).interfaceId; // 0x7965db0b
        assertTrue(protocol.supportsInterface(IERC721InterfaceId)); // ERC721
        assertTrue(protocol.supportsInterface(IERC165InterfaceId)); // AccessControl
        assertFalse(protocol.supportsInterface(0xffffffff));
    }

    // --- 2. Peer Endorsement (Pending State & Rate Limits) ---

    function test_EndorsePeer_Success() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        
        // Expect Pending status
        vm.expectEmit(true, true, true, true);
        emit EndorsementMinted(1, alice, bob, keccak256(bytes("Solidity")), "Solidity", Status.Pending);
        
        protocol.endorsePeer(bob, "Solidity", "ipfs://QmHash");

        // Verify Storage
        (address issuer, uint64 timestamp, ResumeProtocol.Status status, address recipient, bytes32 skillId, string memory skill, string memory uri) 
            = protocol.endorsements(1);
        
        assertEq(issuer, alice);
        assertEq(recipient, bob);
        assertEq(uint(status), uint(ResumeProtocol.Status.Pending));
        assertEq(skill, "Solidity");
        assertEq(uri, "ipfs://QmHash");
        assertEq(skillId, keccak256(bytes("Solidity")));
        assertEq(protocol.ownerOf(1), bob);
        assertEq(timestamp, block.timestamp);
    }

    function test_RevertIf_RateLimitExceeded() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://1");

        // Immediately try again
        vm.prank(alice);
        vm.expectRevert(ResumeProtocol.RateLimitExceeded.selector);
        protocol.endorsePeer(carol, "React", "ipfs://2");

        // Move past cooldown (5 mins)
        vm.warp(block.timestamp + 5 minutes + 1 seconds);

        // Should succeed now
        vm.prank(alice);
        protocol.endorsePeer(carol, "React", "ipfs://2");
    }

    // --- 3. Acceptance Flow ---

    function test_AcceptEndorsement_Success() public {
         vm.warp(block.timestamp + 5 minutes + 1 seconds);
        // Alice endorses Bob (Pending)
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://hash");

        // Bob accepts
        vm.prank(bob);
        vm.expectEmit(true, false, false, true);
        emit EndorsementStatusUpdated(1, Status.Active);
        
        protocol.acceptEndorsement(1);

        // Verify Active
        (,, ResumeProtocol.Status status,,,,) = protocol.endorsements(1);
        assertEq(uint(status), uint(Status.Active));
    }

    function test_RevertIf_Accept_NotRecipient() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://hash");

        vm.prank(carol);
        vm.expectRevert(ResumeProtocol.NotEndorsementRecipient.selector);
        protocol.acceptEndorsement(1);
    }

    function test_RevertIf_Accept_NotPending() public {
        // Setup Active endorsement via Oracle
        vm.prank(oracleUser);
        protocol.endorseOracle(bob, "KYC", "ipfs://kyc");

        // Try to accept an already Active endorsement
        vm.prank(bob);
        vm.expectRevert(ResumeProtocol.EndorsementNotPending.selector);
        protocol.acceptEndorsement(1);
    }

    // --- 4. Batch Endorsement ---

    function test_BatchEndorsePeer_Success() public {
        address[] memory recipients = new address[](2);
        recipients[0] = bob; recipients[1] = carol;
        string[] memory skills = new string[](2);
        skills[0] = "A"; skills[1] = "B";
        string[] memory uris = new string[](2);
        uris[0] = "u1"; uris[1] = "u2";

        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.batchEndorsePeer(recipients, skills, uris);

        // Verify token 1 and 2
        assertEq(protocol.ownerOf(1), bob);
        assertEq(protocol.ownerOf(2), carol);
        
        // Verify Rate Limit was updated
        assertEq(protocol.lastEndorsementTimestamp(alice), block.timestamp);
    }

    function test_RevertIf_Batch_RateLimit() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://1");

        address[] memory recipients = new address[](1);
        recipients[0] = carol;
        string[] memory skills = new string[](1);
        skills[0] = "A";
        string[] memory uris = new string[](1);
        uris[0] = "u";

        vm.prank(alice);
        vm.expectRevert(ResumeProtocol.RateLimitExceeded.selector);
        protocol.batchEndorsePeer(recipients, skills, uris);
    }

    function test_RevertIf_BatchSizeExceeded() public {
        // Max is 20, create 21
        address[] memory recipients = new address[](21);
        string[] memory skills = new string[](21);
        string[] memory uris = new string[](21);

        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        vm.expectRevert(ResumeProtocol.BatchSizeExceeded.selector);
        protocol.batchEndorsePeer(recipients, skills, uris);
    }

    function test_RevertIf_BatchMismatch() public {
        address[] memory recipients = new address[](1);
        recipients[0] = bob;
        string[] memory skills = new string[](2); // Mismatch
        skills[0] = "A"; skills[1] = "B";
        string[] memory uris = new string[](1);
        uris[0] = "u";

        vm.prank(alice);
        vm.expectRevert(ResumeProtocol.EmptyInputs.selector);
        protocol.batchEndorsePeer(recipients, skills, uris);
    }

    // --- 5. Oracle Endorsement ---

    function test_EndorseOracle_Success() public {
        vm.prank(oracleUser);
        
        // Expect Active status immediately
        vm.expectEmit(true, true, true, true);
        emit EndorsementMinted(1, oracleUser, alice, keccak256(bytes("KYC")), "KYC", Status.Active);
        
        protocol.endorseOracle(alice, "KYC", "ipfs://kyc");

        (,, ResumeProtocol.Status status,,,,) = protocol.endorsements(1);
        assertEq(uint(status), uint(Status.Active));
    }

    function test_RevertIf_EndorseOracle_Unauthorized() public {
        vm.prank(alice);
        // OZ 5.x AccessControl Error
        vm.expectRevert();
        protocol.endorseOracle(bob, "Skill", "uri");
    }

    // --- 6. Revocation ---

    function test_RevokeEndorsement_Success() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://hash");

        vm.prank(alice);
        vm.expectEmit(true, true, true, true);
        emit EndorsementRevoked(1, alice, bob);
        
        protocol.revokeEndorsement(1);

        // Verify Burn
        vm.expectRevert(); // OZ NonExistentToken
        protocol.ownerOf(1);

        // Verify Struct Deletion
        (address issuer,,,,,,) = protocol.endorsements(1);
        assertEq(issuer, address(0));
    }

    function test_RevertIf_Revoke_NotIssuer() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://hash");

        vm.prank(bob);
        vm.expectRevert(ResumeProtocol.NotEndorsementIssuer.selector);
        protocol.revokeEndorsement(1);
    }

    // --- 7. Validation Errors (Edge Cases) ---

    function test_RevertIf_SelfEndorsement() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        vm.expectRevert(ResumeProtocol.SelfEndorsementNotAllowed.selector);
        protocol.endorsePeer(alice, "Solidity", "ipfs://hash");
    }

    function test_RevertIf_InvalidRecipient() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        vm.expectRevert(ResumeProtocol.InvalidRecipient.selector);
        protocol.endorsePeer(address(0), "Solidity", "ipfs://hash");
    }

    function test_RevertIf_EmptySkill() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        vm.expectRevert(ResumeProtocol.EmptyInputs.selector);
        protocol.endorsePeer(bob, "", "ipfs://hash");
    }

    function test_RevertIf_EmptyURI() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        vm.expectRevert(ResumeProtocol.EmptyInputs.selector);
        protocol.endorsePeer(bob, "Solidity", "");
    }

    // --- 8. Soulbound Enforcement ---

    function test_RevertIf_Transfer() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://hash");

        vm.prank(bob);
        vm.expectRevert(ResumeProtocol.SoulboundNonTransferable.selector);
        protocol.transferFrom(bob, carol, 1);
    }

    function test_RevertIf_Approve() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://hash");

        vm.prank(bob);
        vm.expectRevert(ResumeProtocol.SoulboundNoApprovals.selector);
        protocol.approve(carol, 1);
    }

    function test_RevertIf_SetApprovalForAll() public {
        vm.prank(bob);
        vm.expectRevert(ResumeProtocol.SoulboundNoApprovals.selector);
        protocol.setApprovalForAll(carol, true);
    }
    
    // --- 9. Token URI ---

    function test_TokenURI() public {
        vm.warp(block.timestamp + 5 minutes + 1 seconds);
        vm.prank(alice);
        protocol.endorsePeer(bob, "Solidity", "ipfs://unique-hash");
        
        assertEq(protocol.tokenURI(1), "ipfs://unique-hash");
    }

    function test_RevertIf_TokenURI_NonExistent() public {
        vm.expectRevert(); // OZ NonExistentToken
        protocol.tokenURI(999);
    }
}