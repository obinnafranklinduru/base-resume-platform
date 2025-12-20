// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ResumeProtocol} from "../../src/ResumeProtocol.sol";

contract FuzzResumeProtocolTest is Test {
    ResumeProtocol public protocol;
    address public admin = makeAddr("admin");

    function setUp() public {
        vm.prank(admin);
        protocol = new ResumeProtocol();
    }

    /// @notice Ensure endorsePeer works for any valid random input combination
    function testFuzz_EndorsePeer(
        address issuer, 
        address to, 
        string calldata skill, 
        string calldata uri
    ) public {
        // 1. Bound / Assume inputs to match valid contract constraints
        vm.assume(issuer != address(0));
        vm.assume(to != address(0));
        vm.assume(to != address(0));
        vm.assume(to.code.length == 0); // Ensure 'to' is an EOA for simplicity
        vm.assume(issuer != to); // Contract reverts on self-endorsement
        vm.assume(bytes(skill).length > 0);
        vm.assume(bytes(uri).length > 0);

        // 2. Skip rate limit for fuzzing (move time forward)
        vm.warp(block.timestamp + 5 minutes + 1); // Bypass the 5 minute cooldown

        // 3. Execute
        vm.prank(issuer);
        protocol.endorsePeer(to, skill, uri);

        // 4. Verify State (We can't easily predict tokenId in stateless fuzzing, but we verify no revert)
        // Check rate limit was applied
        assertEq(protocol.lastEndorsementTimestamp(issuer), block.timestamp);
    }

    /// @notice Ensure batch endorsement respects limits and validates arrays
    function testFuzz_BatchEndorsePeer(
        address issuer,
        uint8 batchSize,
        uint256 seed
    ) public {
        vm.assume(issuer != address(0));
        
        // Bound batch size to be within or slightly over limit to test logic
        // MAX_BATCH_SIZE is 20. We test range [1, 25]
        uint256 size = bound(batchSize, 1, 25);
        
        address[] memory recipients = new address[](size);
        string[] memory skills = new string[](size);
        string[] memory uris = new string[](size);

        for(uint256 i = 0; i < size; i++) {
            recipients[i] = address(uint160(uint256(keccak256(abi.encode(seed, i))) + 1));
            // Ensure no self-endorsement in batch
            if (recipients[i] == issuer) {
                // FIX: Cast address to uint160 before adding
                recipients[i] = address(uint160(recipients[i]) + 1);
            }
            
            skills[i] = "Skill";
            uris[i] = "URI";
        }

        // Skip rate limit for fuzzing
        vm.warp(block.timestamp + 5 minutes + 1); // Bypass the 5 minute cooldown

        vm.startPrank(issuer);

        if (size > 20) {
            // Expect revert if over limit
            vm.expectRevert(ResumeProtocol.BatchSizeExceeded.selector);
            protocol.batchEndorsePeer(recipients, skills, uris);
        } else {
            // Expect success
            protocol.batchEndorsePeer(recipients, skills, uris);
            assertEq(protocol.lastEndorsementTimestamp(issuer), block.timestamp);
        }
        
        vm.stopPrank();
    }

    /// @notice Test rate limiting specifically
    function testFuzz_RateLimitEnforcement(
        address issuer,
        address to1,
        address to2,
        string calldata skill1,
        string calldata skill2,
        string calldata uri1,
        string calldata uri2
    ) public {
        vm.assume(issuer != address(0));
        vm.assume(to1 != address(0) && to2 != address(0));
        vm.assume(to1.code.length == 0 && to2.code.length == 0);
        vm.assume(issuer != to1 && issuer != to2 && to1 != to2);
        vm.assume(bytes(skill1).length > 0 && bytes(skill2).length > 0);
        vm.assume(bytes(uri1).length > 0 && bytes(uri2).length > 0);
        
        // First endorsement should succeed
        vm.warp(block.timestamp + 5 minutes + 1);
        vm.prank(issuer);
        protocol.endorsePeer(to1, skill1, uri1);
        
        // Second endorsement within cooldown should fail
        vm.prank(issuer);
        vm.expectRevert(ResumeProtocol.RateLimitExceeded.selector);
        protocol.endorsePeer(to2, skill2, uri2);
        
        // Move past cooldown, should succeed again
        vm.warp(block.timestamp + 5 minutes + 1);
        vm.prank(issuer);
        protocol.endorsePeer(to2, skill2, uri2);
    }
}