```solidity
// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {DutchAuctionFactory} from "../src/DutchAuctionFactory.sol";
import {DutchAuction} from "../src/DutchAuction.sol";

contract Deploy is Script {
    function run() external {
        vm.startBroadcast();

        DutchAuctionFactory factory = new DutchAuctionFactory();
        console.log("Factory deployed at:", address(factory));

        // example: deploy one auction immediately
        address auction = factory.create(
            bytes32("example-item-v1"),
            1 ether,
            0.1 ether,
            3600 // 1 hour decay
        );

        console.log("Example auction at:", auction);
        console.log("Start price:       ", DutchAuction(auction).startPrice());
        console.log("Reserve price:     ", DutchAuction(auction).reservePrice());
        console.log("Duration (s):      ", DutchAuction(auction).duration());

        vm.stopBroadcast();
    }
}
```