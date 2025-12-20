// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";

/**
 * @title ResumeProtocol
 * @author BinnaDev
 * @notice A decentralized registry for peer-to-peer professional endorsements.
 * @dev Implements strict Soulbound logic, anti-spam mechanisms, revocation, and gas optimization.
 */
contract ResumeProtocol is ERC721, AccessControl {
    ///////////////////
    // Types        //
    ///////////////////
    // Status of an endorsement
    enum Status { Pending, Active }

    // Endorsement Data Structure
    struct Endorsement {
        address issuer; // 20 bytes
        uint64 timestamp; // 8 bytes
        Status status; // 1 byte (Enum)
        address recipient; // 20 bytes
        bytes32 skillId;
        string skill;
        string dataURI;
    }

    ///////////////////
    // Events        //
    ///////////////////
    event EndorsementMinted(
        uint256 indexed tokenId,
        address indexed issuer,
        address indexed recipient,
        bytes32 skillId,
        string skill,
        Status status
    );
    event EndorsementStatusUpdated(uint256 indexed tokenId, Status status);
    event EndorsementRevoked(uint256 indexed tokenId, address indexed issuer, address indexed recipient);

    ///////////////////
    // Errors       //
    ///////////////////
    error SoulboundNonTransferable();
    error SoulboundNoApprovals();
    error SelfEndorsementNotAllowed();
    error EmptyInputs();
    error NotEndorsementIssuer();
    error NotEndorsementRecipient();
    error InvalidRecipient();
    error RateLimitExceeded();
    error BatchSizeExceeded();
    error EndorsementNotPending();

    ///////////////////
    // State        //
    ///////////////////
    // Constants & Roles
    bytes32 public constant ORACLE_ROLE = keccak256("ORACLE_ROLE");
    uint256 public constant RATE_LIMIT_COOLDOWN = 5 minutes;
    uint256 public constant MAX_BATCH_SIZE = 20;

    // Storage
    uint256 private _nextTokenId;

    // Map Issuer Address to Last Endorsement Timestamp
    mapping(address => uint64) public lastEndorsementTimestamp;

    // Map TokenID to Endorsement Details
    mapping(uint256 => Endorsement) public endorsements;

    ///////////////////
    // Constructor     //
    ///////////////////
    constructor() ERC721("Base Resume Protocol", "BRP") {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _nextTokenId = 1;
    }

    ////////////////////////////
    // Core Logic Functions     //
    ///////////////////////////

    /**
     * @notice Peer-to-Peer Endorsement with Anti-Spam checks.
     * @dev Enforces Rate Limits. Mints as PENDING (requires acceptance).
     */
    function endorsePeer(address to, string calldata skill, string calldata dataURI) external {
        // 1. Rate Limit Check
        if (block.timestamp < lastEndorsementTimestamp[msg.sender] + RATE_LIMIT_COOLDOWN) {
            revert RateLimitExceeded();
        }

        // 2. Mint as Pending
        _mintEndorsement(msg.sender, to, skill, dataURI, Status.Pending);

        // 3. Update Timestamp (Checks-Effects-Interactions)
        lastEndorsementTimestamp[msg.sender] = uint64(block.timestamp);
    }

    /**
     * @notice Batch Endorsement.
     * @dev Enforces Batch Limits and Rate Limits.
     */
    function batchEndorsePeer(address[] calldata recipients, string[] calldata skills, string[] calldata dataURIs)
        external
    {
        if (recipients.length > MAX_BATCH_SIZE) revert BatchSizeExceeded();
        if (recipients.length != skills.length || skills.length != dataURIs.length) revert EmptyInputs();

        // Rate limit applies to the batch action
        if (block.timestamp < lastEndorsementTimestamp[msg.sender] + RATE_LIMIT_COOLDOWN) {
            revert RateLimitExceeded();
        }

        for (uint256 i = 0; i < recipients.length; i++) {
            _mintEndorsement(msg.sender, recipients[i], skills[i], dataURIs[i], Status.Pending);
        }

        // Update Timestamp
        lastEndorsementTimestamp[msg.sender] = uint64(block.timestamp);
    }

    /**
     * @notice Oracle Endorsement.
     * @dev Callable only by ORACLE_ROLE. Bypasses rate limits. Mints as ACTIVE.
     * @dev Trusted Oracles are assumed to have consent or authority, so we bypass the Pending state.
     * @dev Note: Frontends should visually distinguish these trusted endorsements from peer endorsements.
     */
    function endorseOracle(address to, string calldata skill, string calldata dataURI) external onlyRole(ORACLE_ROLE) {
        _mintEndorsement(msg.sender, to, skill, dataURI, Status.Active);
    }

    /**
     * @notice Accept a pending endorsement.
     * @dev Prevents spam from appearing on your profile without consent.
     */
    function acceptEndorsement(uint256 tokenId) external {
        _requireOwned(tokenId);
        Endorsement storage endorsement = endorsements[tokenId];

        if (endorsement.recipient != msg.sender) revert NotEndorsementRecipient();
        if (endorsement.status != Status.Pending) revert EndorsementNotPending();

        endorsement.status = Status.Active;
        emit EndorsementStatusUpdated(tokenId, Status.Active);
    }

    /**
     * @notice Revoke an endorsement.
     * @dev Only the original issuer can revoke their endorsement.
     * This performs a "Hard Delete" (burns token, clears storage).
     */
    function revokeEndorsement(uint256 tokenId) external {
        _requireOwned(tokenId);

        Endorsement storage endorsement = endorsements[tokenId];

        // Only the issuer can revoke
        if (msg.sender != endorsement.issuer) revert NotEndorsementIssuer();

        address recipient = endorsement.recipient;

        // Burn the token (Removes from owner)
        _burn(tokenId);

        // Clear storage (Gas refund)
        delete endorsements[tokenId];

        emit EndorsementRevoked(tokenId, msg.sender, recipient);
    }

    ////////////////////////////
    // Internal Functions     //
    ///////////////////////////

    function _mintEndorsement(address issuer, address to, string calldata skill, string calldata dataURI, Status status)
        internal
    {
        if (to == issuer) revert SelfEndorsementNotAllowed();
        if (to == address(0)) revert InvalidRecipient();
        if (bytes(skill).length == 0 || bytes(dataURI).length == 0) revert EmptyInputs();

        uint256 newTokenId = _nextTokenId++;

        // Calculate Skill ID for indexing (Keccak-256)
        // DEVELOPER NOTE: Frontends MUST normalize (lowercase, trim) input strings before calling this
        // to ensure 'Solidity' and 'solidity' map to the same ID.
        bytes32 skillId;
        bytes memory skillBytes = bytes(skill);
        assembly {
            skillId := keccak256(add(skillBytes, 32), mload(skillBytes))
        }

        // Mint SBT to the RECIPIENT
        _safeMint(to, newTokenId);

        // Store verification data
        endorsements[newTokenId] = Endorsement({
            issuer: issuer,
            recipient: to,
            timestamp: uint64(block.timestamp),
            status: status,
            skillId: skillId,
            skill: skill,
            dataURI: dataURI
        });

        emit EndorsementMinted(newTokenId, issuer, to, skillId, skill, status);
    }

    function _update(address to, uint256 tokenId, address auth) internal override returns (address) {
        address from = _ownerOf(tokenId);
        if (from != address(0) && to != address(0)) {
            revert SoulboundNonTransferable();
        }
        return super._update(to, tokenId, auth);
    }

    // --- Overrides / View Functions ---

    function approve(address, uint256) public virtual override {
        revert SoulboundNoApprovals();
    }

    function setApprovalForAll(address, bool) public virtual override {
        revert SoulboundNoApprovals();
    }

    function tokenURI(uint256 tokenId) public view override returns (string memory) {
        _requireOwned(tokenId);
        return endorsements[tokenId].dataURI;
    }

    function supportsInterface(bytes4 interfaceId) public view override(ERC721, AccessControl) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
