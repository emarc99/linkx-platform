//SPDX-License-Identifier: MIT
pragma solidity >=0.8.0 <0.9.0;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

contract DonationManager is AccessControl, ReentrancyGuard {
    bytes32 public constant ORGANIZATION_ROLE = keccak256("ORGANIZATION_ROLE");
    
    struct Donation {
        bytes32 organizationId;
        address donor;
        uint256 amount;
        string targetProject; // Optional specific project
        uint256 timestamp;
        bool converted; // To local currency
        string donorMessage;
        string currency; // "ETH", "USDC", etc.
        bool refunded;
    }
    
    struct Project {
        bytes32 organizationId;
        string name;
        string description;
        uint256 targetAmount;
        uint256 raisedAmount;
        uint256 deadline;
        bool active;
        string metadataHash; // IPFS hash for additional data
    }
    
    mapping(bytes32 => Donation[]) public organizationDonations;
    mapping(address => Donation[]) public donorHistory;
    mapping(bytes32 => uint256) public totalDonationsReceived; // orgId => total
    mapping(bytes32 => uint256) public donationCount; // orgId => count
    
    // Project management
    mapping(bytes32 => Project) public projects; // projectId => Project
    mapping(bytes32 => bytes32[]) public organizationProjects; // orgId => projectIds[]
    uint256 public projectCounter;
    
    // Donation matching
    mapping(bytes32 => uint256) public matchingPools; // orgId => pool amount
    mapping(bytes32 => uint256) public matchingRatio; // orgId => ratio (e.g., 100 = 1:1)
    
    event DonationReceived(
        bytes32 indexed organizationId,
        address indexed donor,
        uint256 amount,
        string targetProject,
        string currency
    );
    
    event ProjectCreated(
        bytes32 indexed organizationId,
        bytes32 indexed projectId,
        string name,
        uint256 targetAmount
    );
    
    event ProjectFunded(
        bytes32 indexed projectId,
        uint256 amount,
        uint256 totalRaised
    );
    
    event DonationRefunded(
        bytes32 indexed organizationId,
        address indexed donor,
        uint256 amount
    );
    
    constructor() {
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
    }
    
    modifier onlyOrgOwner(bytes32 _organizationId) {
        require(
            hasRole(ORGANIZATION_ROLE, msg.sender) ||
            msg.sender == getOrganizationOwner(_organizationId),
            "Not authorized to manage this organization"
        );
        _;
    }
    
    function donate(
        bytes32 _organizationId,
        string memory _targetProject,
        string memory _message,
        string memory _currency
    ) external payable nonReentrant {
        require(msg.value > 0, "Donation amount must be greater than 0");
        require(_organizationId != 0, "Invalid organization ID");
        
        Donation memory newDonation = Donation({
            organizationId: _organizationId,
            donor: msg.sender,
            amount: msg.value,
            targetProject: _targetProject,
            timestamp: block.timestamp,
            converted: false,
            donorMessage: _message,
            currency: _currency,
            refunded: false
        });
        
        organizationDonations[_organizationId].push(newDonation);
        donorHistory[msg.sender].push(newDonation);
        
        // Update totals
        totalDonationsReceived[_organizationId] += msg.value;
        donationCount[_organizationId]++;
        
        // Handle project-specific donations
        if (bytes(_targetProject).length > 0) {
            bytes32 projectId = keccak256(abi.encodePacked(_organizationId, _targetProject));
            if (projects[projectId].active) {
                projects[projectId].raisedAmount += msg.value;
                emit ProjectFunded(projectId, msg.value, projects[projectId].raisedAmount);
            }
        }
        
        // Apply matching if available
        _applyMatching(_organizationId, msg.value);
        
        emit DonationReceived(_organizationId, msg.sender, msg.value, _targetProject, _currency);
    }
    
    function createProject(
        bytes32 _organizationId,
        string memory _name,
        string memory _description,
        uint256 _targetAmount,
        uint256 _deadline,
        string memory _metadataHash
    ) external onlyOrgOwner(_organizationId) returns (bytes32) {
        require(bytes(_name).length > 0, "Project name cannot be empty");
        require(_targetAmount > 0, "Target amount must be greater than 0");
        require(_deadline > block.timestamp, "Deadline must be in the future");
        
        bytes32 projectId = keccak256(abi.encodePacked(_organizationId, _name, projectCounter));
        
        projects[projectId] = Project({
            organizationId: _organizationId,
            name: _name,
            description: _description,
            targetAmount: _targetAmount,
            raisedAmount: 0,
            deadline: _deadline,
            active: true,
            metadataHash: _metadataHash
        });
        
        organizationProjects[_organizationId].push(projectId);
        projectCounter++;
        
        emit ProjectCreated(_organizationId, projectId, _name, _targetAmount);
        
        return projectId;
    }
    
    function withdrawDonations(
        bytes32 _organizationId,
        uint256 _amount
    ) external nonReentrant onlyOrgOwner(_organizationId) {
        require(_amount <= address(this).balance, "Insufficient contract balance");
        require(_amount <= totalDonationsReceived[_organizationId], "Insufficient organization balance");
        
        address payable orgOwner = payable(getOrganizationOwner(_organizationId));
        require(orgOwner != address(0), "Invalid organization owner");
        
        totalDonationsReceived[_organizationId] -= _amount;
        
        (bool success, ) = orgOwner.call{value: _amount}("");
        require(success, "Transfer failed");
    }
    
    function setMatchingPool(
        bytes32 _organizationId,
        uint256 _ratio
    ) external payable onlyRole(DEFAULT_ADMIN_ROLE) {
        matchingPools[_organizationId] += msg.value;
        matchingRatio[_organizationId] = _ratio;
    }
    
    function _applyMatching(bytes32 _organizationId, uint256 _donationAmount) internal {
        uint256 pool = matchingPools[_organizationId];
        uint256 ratio = matchingRatio[_organizationId];
        
        if (pool > 0 && ratio > 0) {
            uint256 matchAmount = (_donationAmount * ratio) / 100;
            if (matchAmount <= pool) {
                totalDonationsReceived[_organizationId] += matchAmount;
                matchingPools[_organizationId] -= matchAmount;
            }
        }
    }
    
    function getOrganizationDonations(bytes32 _organizationId) 
        external 
        view 
        returns (Donation[] memory) 
    {
        return organizationDonations[_organizationId];
    }
    
    function getDonorHistory(address _donor) 
        external 
        view 
        returns (Donation[] memory) 
    {
        return donorHistory[_donor];
    }
    
    function getOrganizationProjects(bytes32 _organizationId) 
        external 
        view 
        returns (bytes32[] memory) 
    {
        return organizationProjects[_organizationId];
    }
    
    function getProject(bytes32 _projectId) 
        external 
        view 
        returns (Project memory) 
    {
        return projects[_projectId];
    }
    
    function getTotalDonationsReceived(bytes32 _organizationId) 
        external 
        view 
        returns (uint256) 
    {
        return totalDonationsReceived[_organizationId];
    }
    
    // Placeholder function - should interface with OrganizationRegistry
    function getOrganizationOwner(bytes32 _organizationId) internal pure returns (address) {
        return address(0);
    }
    
    function grantOrganizationRole(address _account) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _grantRole(ORGANIZATION_ROLE, _account);
    }
    
    receive() external payable {
        // Allow contract to receive ETH
    }
}