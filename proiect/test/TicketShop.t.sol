// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {IERC721Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";
import {BiletNFT} from "../src/BiletNFT.sol";
import {TicketShop} from "../src/TicketShop.sol";

contract TicketShopTest is Test {
    BiletNFT public nftTicket;
    TicketShop public shop;
    address public organizator;
    address public alice;
    address public bob;
    uint256 public privateAddress;
    address public publicAddress;
    uint128 public constant PRET_BILET = 0.1 ether;
    uint64 public constant MAX_TICKETS = 10;
    uint40 public data;

    function setUp() public {
        organizator = makeAddr("organizator");
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        privateAddress = 0xA11CE;
        publicAddress = vm.addr(privateAddress);
        vm.deal(alice, 5 ether);
        vm.deal(bob, 5 ether);
        vm.deal(publicAddress, 5 ether);
        nftTicket = new BiletNFT(address(this));
        shop = new TicketShop(address(nftTicket));
        nftTicket.transferOwnership(address(shop));
        data= uint40(block.timestamp + 7 days);
        vm.prank(organizator);
        shop.createEvent("Untold", PRET_BILET, MAX_TICKETS, data);
    }

    function testBuyTicket() public {
        vm.expectEmit(true, true, true, true, address(shop));
        emit TicketShop.TicketPurchased(0, 0, alice, PRET_BILET);
        vm.prank(alice);
        uint256 tokenId =shop.buyTicket{value: PRET_BILET}(0, "ipfs://ticket-0.json");
        assertEq(tokenId, 0);
        assertEq(nftTicket.ownerOf(0), alice);
        assertEq(address(shop).balance, PRET_BILET);
        assertEq(shop.getEvent(0).soldTickets, 1);
    }
    function testStopTransferDirect() public {
        vm.prank(alice);
        uint256 tokenId = shop.buyTicket{value: PRET_BILET}(0, "ipfs://ticket-0.json");
        vm.prank(alice);
        vm.expectRevert(BiletNFT.DirectTransferNotAllowed.selector);
        nftTicket.transferFrom(alice, bob, tokenId);
    }

    function testRevanzare() public {
        vm.prank(alice);
        uint256 tokenId = shop.buyTicket{value: PRET_BILET}(0, "ipfs://ticket-0.json");
        uint256 maxResale = shop.calculPretRevanzare(PRET_BILET); 
        vm.prank(alice);
        shop.revanzareBilet(tokenId, maxResale);
        uint256 aliceBalanceBefore = alice.balance;
        vm.prank(bob);
        shop.buyResaleTicket{value: maxResale}(tokenId);
        assertEq(nftTicket.ownerOf(tokenId), bob);
        assertEq(alice.balance, aliceBalanceBefore + maxResale);
        assertEq(shop.preturiRevanzare(tokenId), 0);
    }

    function testRevanzareBiletFail() public {
        vm.prank(alice);
        uint256 tokenId = shop.buyTicket{value: PRET_BILET}(0, "ipfs://ticket-0.json");
        uint256 maxAllowed = shop.calculPretRevanzare(PRET_BILET);
        uint256 preaScump = maxAllowed + 1 wei;
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(TicketShop.MaxResalePriceExceeded.selector, maxAllowed, preaScump ));
        shop.revanzareBilet(tokenId, preaScump);
    }

    function testRecumparareBilet(uint256 resalePrice) public {
        uint256 maxAllowed = shop.calculPretRevanzare(PRET_BILET);
        resalePrice = bound(resalePrice, 1, maxAllowed);
        vm.prank(alice);
        uint256 tokenId = shop.buyTicket{value: PRET_BILET}(0, "ipfs://ticket-0.json");
        vm.prank(alice);
        shop.revanzareBilet(tokenId, resalePrice);
        vm.prank(bob);
        shop.buyResaleTicket{value: resalePrice}(tokenId);
        assertEq(nftTicket.ownerOf(tokenId), bob);
    }

    function testVerificareBilet() public {
        vm.prank(publicAddress);
        uint256 tokenId = shop.buyTicket{value: PRET_BILET}(0, "ipfs://ticket-holder.json");
        bytes32 messageHash = keccak256(abi.encodePacked(uint256(0), tokenId, address(shop)));
        bytes32 ethSignedHash = MessageHashUtils.toEthSignedMessageHash(messageHash);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateAddress, ethSignedHash);
        bytes memory validSignature = abi.encodePacked(r, s, v);
        assertTrue(shop.entryCheck(0, tokenId, validSignature));
        (uint8 v2, bytes32 r2, bytes32 s2) = vm.sign(0xB0B, ethSignedHash);
        bytes memory fakeSignature = abi.encodePacked(r2, s2, v2);
        assertFalse(shop.entryCheck(0, tokenId, fakeSignature));
    }

    function testCancelEvent() public {
        vm.prank(alice);
        uint256 tokenId = shop.buyTicket{value: PRET_BILET}(0, "ipfs://ticket-0.json");
        vm.prank(organizator);
        shop.cancelEvent(0);
        uint256 aliceBalanceBefore = alice.balance;
        vm.prank(alice);
        shop.withdrawRefund(tokenId);
        assertEq(alice.balance, aliceBalanceBefore +PRET_BILET);
        assertEq(address(shop).balance, 0);
        vm.expectRevert(abi.encodeWithSelector(IERC721Errors.ERC721NonexistentToken.selector, tokenId));
        nftTicket.ownerOf(tokenId);
    }

    function testIncasareBani() public {
        vm.prank(alice);
        shop.buyTicket{value: PRET_BILET}(0, "ipfs://ticket-0.json");
        vm.warp(data + 1);
        uint256 fonduriOrganizator = organizator.balance;
        vm.prank(organizator);
        shop.incasareBani(0);
        assertEq(organizator.balance, fonduriOrganizator + PRET_BILET);
    }
}