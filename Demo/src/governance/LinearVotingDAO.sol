// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {GovernanceToken} from "./GovernanceToken.sol";
import {IDAOAccessManager} from "../interfaces/IDAOAccessManager.sol";

/**
 * @title LinearVotingDAO
 * @notice Layer-1 Governance contract implementing Linear Voting (1 token = 1 vote)
 *         backed by OpenZeppelin ERC20Votes historical Checkpoints.
 *
 *         Key properties:
 *         - Naturally Sybil-invariant: splitting 100 tokens across 100 wallets yields 100 * 1 = 100 votes.
 *         - Flash-loan resistant: vote weights are strictly snapshotted at `snapshotBlock < block.number`.
 *         - Non-custodial: cannot directly pull funds from Safe; winning proposals only call
 *           `DAOAccessManager.schedule(...)` -> wait Timelock -> `DAOAccessManager.execute(...)`
 *           under `DAO_EXECUTOR_ROLE`, where `GUARDIAN_ROLE` can cancel malicious operations.
 */
contract LinearVotingDAO {
    enum VoteSupport {
        Against, // 0
        For, // 1
        Abstain // 2
    }

    enum ProposalState {
        Pending,
        Active,
        Defeated,
        Succeeded,
        Queued,
        Executed,
        Canceled
    }

    struct Proposal {
        address proposer;
        address target;
        bytes data;
        bytes32 descriptionHash;
        uint256 snapshotBlock;
        uint256 endBlock;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 abstainVotes;
        bytes32 operationId;
        bool queued;
        bool executed;
    }

    GovernanceToken public immutable governanceToken;
    IDAOAccessManager public immutable accessManager;

    uint256 public immutable votingDelayBlocks;
    uint256 public immutable votingPeriodBlocks;
    uint256 public immutable quorumVotes;
    uint256 public immutable proposalThreshold;

    uint256 public proposalCount;
    mapping(uint256 proposalId => Proposal) private _proposals;
    mapping(uint256 proposalId => mapping(address voter => bool)) public hasVoted;

    error InvalidConfig();
    error InvalidTarget();
    error BelowProposalThreshold(uint256 votes, uint256 required);
    error UnknownProposal(uint256 proposalId);
    error VotingNotActive(uint256 proposalId);
    error AlreadyVoted(uint256 proposalId, address voter);
    error ZeroVotingPower(address voter, uint256 snapshotBlock);
    error ProposalNotSucceeded(uint256 proposalId);
    error ProposalNotQueued(uint256 proposalId);
    error ProposalAlreadyExecuted(uint256 proposalId);
    error ProposalCanceledOrExpired(uint256 proposalId);

    event ProposalCreated(
        uint256 indexed proposalId,
        address indexed proposer,
        address indexed target,
        bytes data,
        uint256 snapshotBlock,
        uint256 endBlock,
        bytes32 descriptionHash
    );

    event VoteCast(
        uint256 indexed proposalId,
        address indexed voter,
        VoteSupport support,
        uint256 weight
    );

    event ProposalQueued(uint256 indexed proposalId, bytes32 indexed operationId, uint32 nonce);
    event ProposalExecuted(uint256 indexed proposalId, bytes32 indexed operationId);

    constructor(
        address governanceToken_,
        address accessManager_,
        uint256 votingDelayBlocks_,
        uint256 votingPeriodBlocks_,
        uint256 quorumVotes_,
        uint256 proposalThreshold_
    ) {
        if (
            governanceToken_ == address(0) ||
            accessManager_ == address(0) ||
            votingDelayBlocks_ == 0 ||
            votingPeriodBlocks_ == 0 ||
            quorumVotes_ == 0
        ) {
            revert InvalidConfig();
        }

        governanceToken = GovernanceToken(governanceToken_);
        accessManager = IDAOAccessManager(accessManager_);
        votingDelayBlocks = votingDelayBlocks_;
        votingPeriodBlocks = votingPeriodBlocks_;
        quorumVotes = quorumVotes_;
        proposalThreshold = proposalThreshold_;
    }

    /**
     * @notice Creates a governance proposal targeting `target` with calldata `data`.
     * @dev Snapshot is fixed at `block.number + votingDelayBlocks` so voting starts strictly after snapshot.
     */
    function propose(
        address target,
        bytes calldata data,
        bytes32 descriptionHash
    ) external returns (uint256 proposalId) {
        if (target == address(0)) revert InvalidTarget();

        uint256 proposerVotes = block.number > 0
            ? governanceToken.getPastVotes(msg.sender, block.number - 1)
            : 0;
        if (proposerVotes < proposalThreshold) {
            revert BelowProposalThreshold(proposerVotes, proposalThreshold);
        }

        proposalId = ++proposalCount;
        uint256 snapshotBlock = block.number + votingDelayBlocks;
        uint256 endBlock = snapshotBlock + votingPeriodBlocks;

        _proposals[proposalId] = Proposal({
            proposer: msg.sender,
            target: target,
            data: data,
            descriptionHash: descriptionHash,
            snapshotBlock: snapshotBlock,
            endBlock: endBlock,
            forVotes: 0,
            againstVotes: 0,
            abstainVotes: 0,
            operationId: bytes32(0),
            queued: false,
            executed: false
        });

        emit ProposalCreated(proposalId, msg.sender, target, data, snapshotBlock, endBlock, descriptionHash);
    }

    /**
     * @notice Casts a linear vote (1 token = 1 vote) using ERC20Votes snapshot weight at `proposal.snapshotBlock`.
     */
    function castVote(uint256 proposalId, VoteSupport support) external returns (uint256 weight) {
        Proposal storage p = _proposals[proposalId];
        if (p.proposer == address(0)) revert UnknownProposal(proposalId);
        if (block.number <= p.snapshotBlock || block.number > p.endBlock) {
            revert VotingNotActive(proposalId);
        }
        if (hasVoted[proposalId][msg.sender]) {
            revert AlreadyVoted(proposalId, msg.sender);
        }

        // Flash-loan & transfer proof: reads Checkpoints strictly at past snapshotBlock
        weight = governanceToken.getPastVotes(msg.sender, p.snapshotBlock);
        if (weight == 0) {
            revert ZeroVotingPower(msg.sender, p.snapshotBlock);
        }

        hasVoted[proposalId][msg.sender] = true;

        if (support == VoteSupport.For) {
            p.forVotes += weight;
        } else if (support == VoteSupport.Against) {
            p.againstVotes += weight;
        } else {
            p.abstainVotes += weight;
        }

        emit VoteCast(proposalId, msg.sender, support, weight);
    }

    /**
     * @notice Queues a succeeded proposal into DAOAccessManager's Timelock under DAO_EXECUTOR_ROLE.
     */
    function queueProposal(uint256 proposalId) external returns (bytes32 operationId) {
        if (state(proposalId) != ProposalState.Succeeded) {
            revert ProposalNotSucceeded(proposalId);
        }

        Proposal storage p = _proposals[proposalId];
        uint32 nonce;
        (operationId, nonce) = accessManager.schedule(p.target, p.data, 0);

        p.operationId = operationId;
        p.queued = true;

        emit ProposalQueued(proposalId, operationId, nonce);
    }

    /**
     * @notice Executes a queued proposal once DAOAccessManager's Timelock delay has elapsed.
     */
    function executeProposal(uint256 proposalId) external {
        Proposal storage p = _proposals[proposalId];
        if (p.proposer == address(0)) revert UnknownProposal(proposalId);
        if (!p.queued) revert ProposalNotQueued(proposalId);
        if (p.executed) revert ProposalAlreadyExecuted(proposalId);
        if (accessManager.getSchedule(p.operationId) == 0) {
            revert ProposalCanceledOrExpired(proposalId);
        }

        // CEI: mark executed before external call
        p.executed = true;
        accessManager.execute(p.target, p.data);

        emit ProposalExecuted(proposalId, p.operationId);
    }

    function state(uint256 proposalId) public view returns (ProposalState) {
        Proposal storage p = _proposals[proposalId];
        if (p.proposer == address(0)) revert UnknownProposal(proposalId);

        if (p.executed) return ProposalState.Executed;
        if (p.queued) {
            if (accessManager.getSchedule(p.operationId) == 0) {
                return ProposalState.Canceled;
            }
            return ProposalState.Queued;
        }
        if (block.number <= p.snapshotBlock) return ProposalState.Pending;
        if (block.number <= p.endBlock) return ProposalState.Active;
        if (p.forVotes > p.againstVotes && p.forVotes >= quorumVotes) {
            return ProposalState.Succeeded;
        }
        return ProposalState.Defeated;
    }

    function getProposal(uint256 proposalId) external view returns (Proposal memory) {
        if (_proposals[proposalId].proposer == address(0)) revert UnknownProposal(proposalId);
        return _proposals[proposalId];
    }
}
