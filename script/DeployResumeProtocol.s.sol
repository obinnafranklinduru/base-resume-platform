// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console2} from "forge-std/Script.sol";
import {ResumeProtocol} from "../src/ResumeProtocol.sol";

contract DeployResumeProtocol is Script {
    function run() public {
        // 1. Setup
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address oracleAddress = vm.envOr("ORACLE_ADDRESS", address(0)); 

        vm.startBroadcast(deployerPrivateKey);

        // 2. Deploy
        ResumeProtocol protocol = new ResumeProtocol();

        // 3. Configure (Grant Oracle Role if provided)
        if (oracleAddress != address(0)) {
            protocol.grantRole(protocol.ORACLE_ROLE(), oracleAddress);
            console2.log("Granted ORACLE_ROLE to:", oracleAddress);
        }

        vm.stopBroadcast();

        // 4. Log
        console2.log("ResumeProtocol deployed to:", address(protocol));
    }
}