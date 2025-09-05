//SPDX-License-Identifier: MIT
pragma solidity >=0.8.0 <0.9.0;

import "@openzeppelin/contracts/access/AccessControl.sol";

contract OrganizationRegistry is AccessControl {
    bytes32 public constant VERIFIER_ROLE = keccak256("VERIFIER_ROLE");
    
    enum OrgType { Political, Charity, Government, Corporate }
    
    struct Organization {
        string ensName;
        OrgType orgType;
        address owner;
        string metadataHash; // IPFS hash for additional metadata
        bool verified; // EFP integration later
        uint256 reputationScore;
        uint256 createdAt;
        bool active;
    }
    
    mapping(bytes32 => Organization) public organizations;
    mapping(address => bytes32[]) public userOrganizations;
    mapping(string => bytes32) public ensToOrgId; // ENS name to org ID mapping
    
    bytes32[] public allOrganizations;
    uint256 public totalOrganizations;
    
    event OrganizationRegistered(
        bytes32 indexed orgId, 
        string ensName, 
        OrgType orgType, 
        address indexed owner
    );
    
    event OrganizationVerified(bytes32 indexed orgId, bool verified);
    event ReputationUpdated(bytes32 indexed orgId, uint256 newScore);
    
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(VERIFIER_ROLE, msg.sender);
    }
    
    function registerOrganization(
        string memory _ensName,
        OrgType _orgType,
        string memory _metadataHash
    ) external returns (bytes32) {
        require(bytes(_ensName).length > 0, "ENS name cannot be empty");
        require(ensToOrgId[_ensName] == 0, "ENS name already registered");
        
        bytes32 orgId = keccak256(abi.encodePacked(_ensName, block.timestamp, msg.sender));
        
        organizations[orgId] = Organization({
            ensName: _ensName,
            orgType: _orgType,
            owner: msg.sender,
            metadataHash: _metadataHash,
            verified: false,
            reputationScore: 100, // Starting reputation
            createdAt: block.timestamp,
            active: true
        });
        
        userOrganizations[msg.sender].push(orgId);
        ensToOrgId[_ensName] = orgId;
        allOrganizations.push(orgId);
        totalOrganizations++;
        
        emit OrganizationRegistered(orgId, _ensName, _orgType, msg.sender);
        
        return orgId;
    }
    
    function verifyOrganization(bytes32 _orgId, bool _verified) 
        external 
        onlyRole(VERIFIER_ROLE) 
    {
        require(organizations[_orgId].owner != address(0), "Organization does not exist");
        organizations[_orgId].verified = _verified;
        
        emit OrganizationVerified(_orgId, _verified);
    }
    
    function updateReputation(bytes32 _orgId, uint256 _newScore) 
        external 
        onlyRole(VERIFIER_ROLE) 
    {
        require(organizations[_orgId].owner != address(0), "Organization does not exist");
        organizations[_orgId].reputationScore = _newScore;
        
        emit ReputationUpdated(_orgId, _newScore);
    }
    
    function getOrganization(bytes32 _orgId) 
        external 
        view 
        returns (Organization memory) 
    {
        return organizations[_orgId];
    }
    
    function getOrganizationsByOwner(address _owner) 
        external 
        view 
        returns (bytes32[] memory) 
    {
        return userOrganizations[_owner];
    }
    
    function getOrganizationsByType(OrgType _orgType) 
        external 
        view 
        returns (bytes32[] memory) 
    {
        bytes32[] memory result = new bytes32[](totalOrganizations);
        uint256 count = 0;
        
        for (uint256 i = 0; i < allOrganizations.length; i++) {
            if (organizations[allOrganizations[i]].orgType == _orgType && 
                organizations[allOrganizations[i]].active) {
                result[count] = allOrganizations[i];
                count++;
            }
        }
        
        // Resize array to actual count
        bytes32[] memory filteredResult = new bytes32[](count);
        for (uint256 i = 0; i < count; i++) {
            filteredResult[i] = result[i];
        }
        
        return filteredResult;
    }
    
    function getAllOrganizations() external view returns (bytes32[] memory) {
        return allOrganizations;
    }
    
    function getOrgIdByENS(string memory _ensName) external view returns (bytes32) {
        return ensToOrgId[_ensName];
    }
}