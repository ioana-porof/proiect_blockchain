// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {BiletNFT} from "../src/BiletNFT.sol";
import {TicketShop} from "../src/TicketShop.sol";

contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envOr(
            "PRIVATE_KEY",
            uint256(0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80)
        );
        address deployerAddress = vm.addr(deployerPrivateKey);

        // tot ce este intre startBroadcast si stopBroadcast se trimite ca tranzactii reale pe retea
        vm.startBroadcast(deployerPrivateKey);

        BiletNFT biletNft = new BiletNFT(deployerAddress); //initial deployer-ul este owner
        TicketShop ticketShop = new TicketShop(address(biletNft));

        biletNft.transferOwnership(address(ticketShop));
        vm.stopBroadcast();

        console.log("BiletNFT deployed la adresa:", address(biletNft));
        console.log("TicketShop deployed la adresa:", address(ticketShop));
    }
}