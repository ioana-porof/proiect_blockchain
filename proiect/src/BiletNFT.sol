// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.28;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract BiletNFT is ERC721, ERC721URIStorage, Ownable{
    uint256 public urmBiletId;
    error DirectTransferNotAllowed();
    error NotTicketOwner();
    error InvalidReceiver();
    constructor(address initialOwner)
        ERC721("EventTickets", "TCKT")
        Ownable(initialOwner)
    {}

    ///@notice --> comentariu aici 
    function safeMint(address to, string calldata uri) external onlyOwner returns (uint256 idBilet) {
        idBilet = urmBiletId++;
        _safeMint(to, idBilet);
        _setTokenURI(idBilet, uri);
    }

    ///@notice --> vanzare interna de la un client la altul
    function internSell(address from, address to, uint256 idBilet) external onlyOwner
    {
        // deci e address(0) pt ca in mod normal ar trebui sa fie un authorizer, dar cum functia e onlyOwner anyway e useless
        if (_ownerOf(idBilet) != from) revert NotTicketOwner();
        if (to == address(0)) revert InvalidReceiver();
        _update(to, idBilet, address(0));
    }

    function burn(uint256 idBilet) external onlyOwner {
        _burn(idBilet);
    }

    function _update(address to, uint256 idBilet, address auth) internal override(ERC721) returns (address)
    {
        address from = _ownerOf(idBilet);
        // deci _update are voie sa faca doar minting(adica from=address(0)), burning(to=address(0)) si transfer prin contract prin owner
        if (from!=address(0)&&to!=address(0)&&msg.sender!=owner()) {
            revert DirectTransferNotAllowed();
        }
        return super._update(to, idBilet, auth);
    }

    function tokenURI(uint256 idBilet) public view override(ERC721, ERC721URIStorage) returns (string memory)
    {
        return super.tokenURI(idBilet);
    }

    function supportsInterface(bytes4 interfaceId) public view override(ERC721, ERC721URIStorage) returns (bool) {
        return super.supportsInterface(interfaceId);
    }

}