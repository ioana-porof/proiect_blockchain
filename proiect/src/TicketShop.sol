// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {MessageHashUtils} from "@openzeppelin/contracts/utils/cryptography/MessageHashUtils.sol";

interface NFTTicket {
    function safeMint(address to, string calldata uri) external returns (uint256);
    function internSell(address from, address to, uint256 tokenId) external;
    function burn(uint256 tokenId) external;
    function ownerOf(uint256 tokenId) external view returns (address);
}

contract TicketShop {
    struct Eveniment {
        address organizator;
        uint40 data;
        bool cancelled;
        bool baniLuati;
        uint128 pretBilet;
        uint64 maxTickets;
        uint64 soldTickets;
        string name;
    }

    NFTTicket public immutable nftTicket;
    uint256 public constant maxProcentRevanzare = 11000; 
    uint256 public nextEventId;
    bool transient private locked;
    mapping(uint256 => Eveniment) public evenimente;
    mapping(uint256 => uint256) public biletEveniment;  
    mapping(uint256 => uint256) public preturiRevanzare;
    error NotOrganizer();
    error ErrEventCancelled();
    error EventNotCancelled();
    error EventPassed();
    error EventNotFinished();
    error SoldOut();
    error IncorrectPayment(uint256 expected, uint256 sent);
    error NotTicketOwner();
    error MaxResalePriceExceeded(uint256 maxAllowed, uint256 requested);
    error TicketNotForSale();
    error TransferFailed();
    error ReentrantCall();
    error BaniIncasati();
    error InvalidParameters();
    event EventCreated(
        uint256 indexed eventId,
        address indexed organizator,
        string name,
        uint256 pret,
        uint256 maxTickets,
        uint256 data
    );
    event TicketPurchased(uint256 indexed eventId, uint256 indexed tokenId, address indexed buyer, uint256 price);
    event TicketForResale(uint256 indexed tokenId, address indexed seller, uint256 price);
    event TicketResaleCancelled(uint256 indexed tokenId, address indexed seller);
    event TicketResold(uint256 indexed tokenId, address indexed seller, address indexed buyer, uint256 price);
    event EventCancelled(uint256 indexed eventId);
    event RefundWithdrawn(uint256 indexed eventId, uint256 indexed tokenId, address indexed holder, uint256 amount);
    event BaniIncasatiDeOrganizator(uint256 indexed eventId, address indexed organizer, uint256 amount);

    modifier nonReentrant() {
        if (locked) revert ReentrantCall();
        locked = true;
        _;
        locked = false;
    }

    modifier onlyOrganizer(uint256 eventId) {
        if (evenimente[eventId].organizator != msg.sender) revert NotOrganizer();
        _;
    }

    modifier eventNow(uint256 eventId) {
        Eveniment storage ev = evenimente[eventId];
        if (ev.organizator == address(0)) revert InvalidParameters();
        if (ev.cancelled) revert ErrEventCancelled();
        if (block.timestamp >= ev.data) revert EventPassed();
        _;
    }

    constructor(address _nftTicket) {
        if (_nftTicket == address(0)) revert InvalidParameters();
        nftTicket = NFTTicket(_nftTicket);
    }

    /// @notice eveniment nou
    function createEvent(string calldata name, uint128 pret, uint64 maxTickets, uint40 data) external returns (uint256 eventId) {
        if (pret == 0 || maxTickets == 0 || data <= block.timestamp) {
            revert InvalidParameters();
        }
        eventId = nextEventId++;
        evenimente[eventId] = Eveniment({
        organizator: msg.sender,
        data: data,
        cancelled: false,
        baniLuati: false,
        pretBilet: pret,
        maxTickets: maxTickets,
        soldTickets: 0,
        name: name
    });

        emit EventCreated(eventId, msg.sender, name, pret, maxTickets, data);
    }

    function buyTicket(uint256 eventId, string calldata uri)external payable nonReentrant eventNow(eventId) returns (uint256 tokenId)
    {
        Eveniment storage ev = evenimente[eventId];
        if (ev.soldTickets >= ev.maxTickets) revert SoldOut();
        if (msg.value != ev.pretBilet) revert IncorrectPayment(ev.pretBilet, msg.value);
        ev.soldTickets += 1;
        tokenId = nftTicket.safeMint(msg.sender, uri);
        biletEveniment[tokenId] = eventId;
        emit TicketPurchased(eventId, tokenId, msg.sender, msg.value);
    }

///@notice se pune anunt de ravznare bilet
    function revanzareBilet(uint256 tokenId, uint256 pretResale) external {
        if (nftTicket.ownerOf(tokenId) != msg.sender) revert NotTicketOwner();
        uint256 eventId = biletEveniment[tokenId];
        Eveniment storage ev = evenimente[eventId];
        if (ev.cancelled) revert ErrEventCancelled();
        if (block.timestamp >= ev.data) revert EventPassed();
        uint256 pretMaxResale = calculPretRevanzare(ev.pretBilet);
        if (pretResale == 0 ||pretResale >pretMaxResale) {
            revert MaxResalePriceExceeded(pretMaxResale, pretResale);
        }
        preturiRevanzare[tokenId] = pretResale;
        emit TicketForResale(tokenId, msg.sender, pretResale);
    }

    function cancelResale(uint256 tokenId) external {
        if (nftTicket.ownerOf(tokenId) != msg.sender) revert NotTicketOwner();
        if (preturiRevanzare[tokenId] == 0) revert TicketNotForSale();
        delete preturiRevanzare[tokenId];
        emit TicketResaleCancelled(tokenId, msg.sender);
    }

    function buyResaleTicket(uint256 tokenId) external payable nonReentrant {
        uint256 pret = preturiRevanzare[tokenId];
        if (pret == 0) revert TicketNotForSale();
        uint256 eventId = biletEveniment[tokenId];
        Eveniment storage ev = evenimente[eventId];
        if (ev.cancelled) revert ErrEventCancelled();
        if (block.timestamp >= ev.data) revert EventPassed();
        if (msg.value !=pret) revert IncorrectPayment(pret, msg.value);
        address seller = nftTicket.ownerOf(tokenId);
        delete preturiRevanzare[tokenId];
        nftTicket.internSell(seller, msg.sender, tokenId);
        emit TicketResold(tokenId, seller, msg.sender, pret);
        (bool success, ) = payable(seller).call{value: pret}("");
        if (!success) revert TransferFailed();
    }
     function cancelEvent(uint256 eventId) external onlyOrganizer(eventId) {
        Eveniment storage ev = evenimente[eventId];
        if (ev.cancelled) revert ErrEventCancelled();
        if (ev.baniLuati) revert BaniIncasati();
        ev.cancelled = true;
        emit EventCancelled(eventId);
    }
    function withdrawRefund(uint256 tokenId) external nonReentrant {
        uint256 eventId = biletEveniment[tokenId];
        Eveniment storage ev = evenimente[eventId];
        if (!ev.cancelled) revert EventNotCancelled();
        if (nftTicket.ownerOf(tokenId) != msg.sender) revert NotTicketOwner();
        uint256 refund = ev.pretBilet;
        delete preturiRevanzare[tokenId];
        delete biletEveniment[tokenId];
        nftTicket.burn(tokenId);
        emit RefundWithdrawn(eventId, tokenId, msg.sender, refund);
        (bool success, ) = payable(msg.sender).call{value: refund}("");
        if (!success) revert TransferFailed();
    }
    
    function incasareBani(uint256 eventId) external nonReentrant onlyOrganizer(eventId) {
        Eveniment storage ev = evenimente[eventId];
        if (ev.cancelled) revert ErrEventCancelled();
        if (block.timestamp < ev.data) revert EventNotFinished();
        if (ev.baniLuati) revert BaniIncasati();
        uint256 totalAmount = uint256(ev.soldTickets) * uint256(ev.pretBilet);
        ev.baniLuati = true;
        emit BaniIncasatiDeOrganizator(eventId, msg.sender, totalAmount);
        (bool success, ) = payable(msg.sender).call{value: totalAmount}("");
        if (!success) revert TransferFailed();
    }

    function entryCheck(uint256 eventId, uint256 tokenId, bytes calldata signature) external view returns (bool) {
        if (evenimente[eventId].cancelled || biletEveniment[tokenId] != eventId) {
            return false;
        }
        bytes32 messageHash = keccak256(abi.encodePacked(eventId, tokenId, address(this)));
        bytes32 ethSignedHash = MessageHashUtils.toEthSignedMessageHash(messageHash);
        (address semnatar, ECDSA.RecoverError err, ) = ECDSA.tryRecover(ethSignedHash, signature);
        if (err != ECDSA.RecoverError.NoError) {
            return false;
        }
        return semnatar == nftTicket.ownerOf(tokenId);
    }

    function calculPretRevanzare(uint256 pret) public pure returns (uint256) {
        return (pret * maxProcentRevanzare) / 10000;
    }
    function getEvent(uint256 eventId) external view returns (Eveniment memory) {
        return evenimente[eventId];
    }
}