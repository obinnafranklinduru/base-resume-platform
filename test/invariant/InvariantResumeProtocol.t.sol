// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {ResumeProtocol} from "../../src/ResumeProtocol.sol";
import {ResumeHandler} from "./handlers/ResumeHandler.sol";

contract InvariantResumeProtocol is StdInvariant, Test {
    ResumeProtocol public protocol;
    ResumeHandler public handler;

    function setUp() public {
        protocol = new ResumeProtocol();
        handler = new ResumeHandler(protocol);

        // Direct Foundry to use the handler for random calls
        targetContract(address(handler));
    }

    /// @notice Invariant: Token existence should match ghost variables
    function invariant_GhostStateMatchesEndorsements() public view {
        // If handler says token exists, ownerOf should not revert
        // If handler says token burned, ownerOf should revert
        if (handler.ghost_mintedCount() > 0) {
            // Check the last minted token if it hasn't been burned
            uint256 id = handler.ghost_mintedCount();
            if (handler.ghost_tokenExists(id)) {
                try protocol.ownerOf(id) returns (address) {
                    // Success
                } catch {
                    assert(false); // Should have existed
                }
            }
        }
    }

    /// @notice Invariant: Soulbound properties (No Approvals)
    /// This ensures no update accidentally enables approvals
    function invariant_SoulboundNoApprovals() public {
        if (handler.ghost_mintedCount() > 0) {
            uint256 id = handler.ghost_mintedCount();
            if (handler.ghost_tokenExists(id)) {
                address owner = protocol.ownerOf(id);
                
                vm.startPrank(owner);
                vm.expectRevert(ResumeProtocol.SoulboundNoApprovals.selector);
                protocol.approve(makeAddr("spender"), id);
                
                vm.expectRevert(ResumeProtocol.SoulboundNoApprovals.selector);
                protocol.setApprovalForAll(makeAddr("operator"), true);
                vm.stopPrank();
            }
        }
    }
}