// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {ResumeProtocol} from "../../../src/ResumeProtocol.sol";

contract ResumeHandler is Test {
    ResumeProtocol public protocol;
    
    // Ghost Variables (Shadow State)
    mapping(uint256 => bool) public ghost_tokenExists;
    uint256 public ghost_mintedCount;
    uint256 public ghost_burnedCount;

    // Track actors to generate valid calls
    address[] public actors;
    address currentActor;

    constructor(ResumeProtocol _protocol) {
        protocol = _protocol;
        actors.push(makeAddr("alice"));
        actors.push(makeAddr("bob"));
        actors.push(makeAddr("carol"));
    }

    modifier useActor(uint256 actorIndexSeed) {
        currentActor = actors[bound(actorIndexSeed, 0, actors.length - 1)];
        vm.startPrank(currentActor);
        _;
        vm.stopPrank();
    }

    function endorsePeer(uint256 recipientIndexSeed, string memory skill) public useActor(recipientIndexSeed) {
        // Ensure valid inputs
        if (bytes(skill).length == 0) skill = "DefaultSkill";
        
        address to = actors[bound(recipientIndexSeed, 0, actors.length - 1)];
        
        // Avoid self-endorsement logic
        if (to == currentActor) {
            // Pick next actor or return if only 1 exists
            if(actors.length > 1) to = actors[(bound(recipientIndexSeed, 0, actors.length - 1) + 1) % actors.length];
            else return; 
        }

        // Warp time to bypass rate limit for invariant testing speed
        vm.warp(block.timestamp + 1 hours);

        protocol.endorsePeer(to, skill, "ipfs://handler");
        
        ghost_mintedCount++;
        // We assume IDs increment sequentially starting at 1
        ghost_tokenExists[ghost_mintedCount] = true;
    }

    function revokeEndorsement(uint256 tokenId) public {
        // Only try to revoke tokens that might exist
        if (ghost_mintedCount == 0) return;
        tokenId = bound(tokenId, 1, ghost_mintedCount);

        // Check if token exists in contract (it might have been burned already)
        try protocol.ownerOf(tokenId) returns (address) {
            // Token exists, get issuer to prank correctly
            (address issuer,,,,,,) = protocol.endorsements(tokenId);
            
            vm.startPrank(issuer);
            protocol.revokeEndorsement(tokenId);
            vm.stopPrank();

            ghost_tokenExists[tokenId] = false;
            ghost_burnedCount++;
        } catch {
            // Token already burned, do nothing
        }
    }
}