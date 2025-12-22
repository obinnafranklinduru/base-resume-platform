// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title IResumeProtocol
 * @author BinnaDev
 * @notice Interface for Resume Protocol integration
 * @dev Use this interface for type-safe integration with the Resume Protocol contract
 */
interface IResumeProtocol {
    // ==================== ENUMS ====================
    
    /**
     * @notice Status of an endorsement
     */
    enum Status {
        Pending,
        Active
    }
    
    // ==================== EVENTS ====================
    
    /**
     * @notice Emitted when a new endorsement is minted
     * @param tokenId The unique ID of the endorsement token
     * @param issuer The address that issued the endorsement
     * @param recipient The address that received the endorsement
     * @param skillId The keccak256 hash of the skill name
     * @param skill The human-readable skill name
     * @param status The initial status of the endorsement (Pending/Active)
     */
    event EndorsementMinted(
        uint256 indexed tokenId,
        address indexed issuer,
        address indexed recipient,
        bytes32 skillId,
        string skill,
        Status status
    );
    
    /**
     * @notice Emitted when an endorsement's status changes
     * @param tokenId The ID of the endorsement token
     * @param status The new status of the endorsement
     */
    event EndorsementStatusUpdated(uint256 indexed tokenId, Status status);
    
    /**
     * @notice Emitted when an endorsement is revoked
     * @param tokenId The ID of the endorsement token
     * @param issuer The original issuer of the endorsement
     * @param recipient The recipient of the endorsement
     */
    event EndorsementRevoked(
        uint256 indexed tokenId,
        address indexed issuer,
        address indexed recipient
    );
    
    // ==================== STRUCTS ====================
    
    /**
     * @notice Endorsement data structure
     * @param issuer Address of the endorser
     * @param timestamp When the endorsement was created
     * @param status Current status (Pending/Active)
     * @param recipient Address receiving the endorsement
     * @param skillId Keccak256 hash of the skill
     * @param skill Human-readable skill name
     * @param dataURI IPFS URI containing metadata
     */
    struct Endorsement {
        address issuer;
        uint64 timestamp;
        Status status;
        address recipient;
        bytes32 skillId;
        string skill;
        string dataURI;
    }
    
    // ==================== CONSTANTS ====================
    
    /**
     * @notice Returns the ORACLE_ROLE hash
     * @dev Use this for role-based access control checks
     */
    function ORACLE_ROLE() external view returns (bytes32);
    
    /**
     * @notice Returns the cooldown period between endorsements from the same issuer
     * @dev Prevents spam: issuers must wait this duration between endorsements
     */
    function RATE_LIMIT_COOLDOWN() external view returns (uint256);
    
    /**
     * @notice Maximum number of endorsements that can be minted in a single batch
     */
    function MAX_BATCH_SIZE() external view returns (uint256);
    
    // ==================== STATE GETTERS ====================
    
    /**
     * @notice Get the last endorsement timestamp for an issuer
     * @param issuer The address of the endorser
     * @return timestamp UNIX timestamp of last endorsement
     */
    function lastEndorsementTimestamp(address issuer) external view returns (uint64);
    
    /**
     * @notice Get endorsement details for a specific token
     * @param tokenId The ID of the endorsement token
     * @return Endorsement struct containing all details
     */
    function endorsements(uint256 tokenId) external view returns (Endorsement memory);
    
    // ==================== ERC721 FUNCTIONS ====================
    
    /**
     * @notice Get token URI (IPFS link) for a specific endorsement
     * @param tokenId The ID of the endorsement token
     * @return dataURI IPFS URI containing metadata
     */
    function tokenURI(uint256 tokenId) external view returns (string memory);
    
    /**
     * @notice Get the owner of an endorsement token
     * @param tokenId The ID of the endorsement token
     * @return owner Address of the token owner (recipient)
     */
    function ownerOf(uint256 tokenId) external view returns (address owner);
    
    /**
     * @notice Check if contract supports an interface
     * @param interfaceId The interface identifier
     * @return bool True if interface is supported
     */
    function supportsInterface(bytes4 interfaceId) external view returns (bool);
    
    // ==================== ENDORSEMENT FUNCTIONS ====================
    
    /**
     * @notice Issue a peer-to-peer endorsement
     * @dev Enforces rate limits. Endorsement starts as Pending.
     * @param to Address receiving the endorsement
     * @param skill Human-readable skill name
     * @param dataURI IPFS URI containing certificate metadata
     */
    function endorsePeer(address to, string calldata skill, string calldata dataURI) external;
    
    /**
     * @notice Issue multiple endorsements in a single transaction
     * @dev Enforces batch size and rate limits
     * @param recipients Array of recipient addresses
     * @param skills Array of skill names
     * @param dataURIs Array of IPFS URIs
     */
    function batchEndorsePeer(
        address[] calldata recipients,
        string[] calldata skills,
        string[] calldata dataURIs
    ) external;
    
    /**
     * @notice Issue a trusted endorsement (Oracle only)
     * @dev Callable only by addresses with ORACLE_ROLE
     * @param to Address receiving the endorsement
     * @param skill Human-readable skill name
     * @param dataURI IPFS URI containing certificate metadata
     */
    function endorseOracle(address to, string calldata skill, string calldata dataURI) external;
    
    /**
     * @notice Accept a pending endorsement
     * @dev Can only be called by the endorsement recipient
     * @param tokenId The ID of the endorsement token
     */
    function acceptEndorsement(uint256 tokenId) external;
    
    /**
     * @notice Revoke an endorsement
     * @dev Can only be called by the original issuer. Burns the token.
     * @param tokenId The ID of the endorsement token
     */
    function revokeEndorsement(uint256 tokenId) external;
    
    // ==================== UTILITY FUNCTIONS ====================
    
    /**
     * @notice Calculate the skill ID for a given skill name
     * @dev Frontends should normalize skill names (lowercase, trim) before calling
     * @param skill Human-readable skill name
     * @return skillId Keccak256 hash of the skill
     */
    function calculateSkillId(string calldata skill) external pure returns (bytes32 skillId);
    
    /**
     * @notice Get all endorsement token IDs owned by an address
     * @dev Note: This is an optional helper function that might not exist in the main contract
     * @param owner Address to query
     * @return tokenIds Array of token IDs owned by the address
     */
    function tokensOfOwner(address owner) external view returns (uint256[] memory tokenIds);
    
    /**
     * @notice Check if an address has a specific role
     * @param role The role hash to check
     * @param account The address to check
     * @return bool True if address has the role
     */
    function hasRole(bytes32 role, address account) external view returns (bool);
}