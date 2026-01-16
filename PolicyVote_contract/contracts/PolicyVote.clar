;; title: PolicyVote
;; version: 1.0.0
;; summary: Community voting protocol for content policy decisions
;; description: Transparent dispute resolution and stake-weighted moderation enforcement mechanisms

;; ==================== TRAITS ====================

;; ==================== CONSTANTS ====================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-EXISTS (err u101))
(define-constant ERR-NOT-FOUND (err u102))
(define-constant ERR-INVALID-STATUS (err u103))
(define-constant ERR-VOTING-CLOSED (err u104))
(define-constant ERR-VOTING-ACTIVE (err u105))
(define-constant ERR-ALREADY-VOTED (err u106))
(define-constant ERR-INSUFFICIENT-STAKE (err u107))
(define-constant ERR-INVALID-AMOUNT (err u108))
(define-constant ERR-DISPUTE-EXISTS (err u109))
(define-constant ERR-NO-DISPUTE (err u110))
(define-constant ERR-COOLDOWN-ACTIVE (err u111))
(define-constant ERR-SELF-VOTE (err u112))

;; Policy proposal status
(define-constant STATUS-DRAFT u0)
(define-constant STATUS-VOTING u1)
(define-constant STATUS-APPROVED u2)
(define-constant STATUS-REJECTED u3)
(define-constant STATUS-DISPUTED u4)
(define-constant STATUS-RESOLVED u5)

;; Dispute resolution outcomes
(define-constant RESOLUTION-PENDING u0)
(define-constant RESOLUTION-UPHELD u1)
(define-constant RESOLUTION-OVERTURNED u2)

;; Protocol parameters
(define-constant MIN-STAKE-AMOUNT u1000000) ;; 1 STX minimum stake
(define-constant VOTING-PERIOD u144) ;; ~1 day in blocks
(define-constant DISPUTE-PERIOD u72) ;; ~12 hours in blocks
(define-constant QUORUM-PERCENTAGE u20) ;; 20% of total stake required
(define-constant DISPUTE-STAKE-MULTIPLIER u2) ;; 2x stake required to dispute

;; ==================== DATA VARIABLES ====================

;; Contract administrator
(define-data-var contract-admin principal tx-sender)

;; Policy proposal counter
(define-data-var proposal-nonce uint u0)

;; Dispute counter
(define-data-var dispute-nonce uint u0)

;; Total staked amount across all users
(define-data-var total-staked uint u0)

;; Protocol enabled flag
(define-data-var protocol-enabled bool true)

;; ==================== DATA MAPS ====================

;; User stakes for voting weight
(define-map user-stakes
    principal
    {
        amount: uint,
        locked-until: uint,
        reputation: uint
    }
)

;; Policy proposals
(define-map proposals
    uint
    {
        creator: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        category: (string-ascii 50),
        status: uint,
        created-at: uint,
        voting-ends-at: uint,
        votes-for: uint,
        votes-against: uint,
        total-vote-weight: uint,
        executed: bool
    }
)

;; User votes on proposals
(define-map user-votes
    { proposal-id: uint, voter: principal }
    {
        vote: bool,
        weight: uint,
        voted-at: uint
    }
)

;; Disputes on proposals
(define-map disputes
    uint
    {
        proposal-id: uint,
        challenger: principal,
        reason: (string-ascii 300),
        stake-amount: uint,
        created-at: uint,
        resolution-ends-at: uint,
        resolution: uint,
        votes-uphold: uint,
        votes-overturn: uint
    }
)

;; Dispute votes
(define-map dispute-votes
    { dispute-id: uint, voter: principal }
    {
        vote-uphold: bool,
        weight: uint,
        voted-at: uint
    }
)

;; Proposal to dispute mapping
(define-map proposal-disputes
    uint
    uint
)

;; Moderator registry
(define-map moderators
    principal
    {
        is-active: bool,
        appointed-at: uint,
        actions-taken: uint
    }
)

;; Moderation actions log
(define-map moderation-actions
    uint
    {
        moderator: principal,
        proposal-id: uint,
        action-type: (string-ascii 50),
        timestamp: uint,
        reason: (string-ascii 200)
    }
)

(define-data-var moderation-action-nonce uint u0)

;; ==================== PRIVATE FUNCTIONS ====================

;; Check if caller is admin
(define-private (is-admin)
    (is-eq tx-sender (var-get contract-admin))
)

;; Check if caller is moderator
(define-private (is-moderator (user principal))
    (match (map-get? moderators user)
        mod-data (get is-active mod-data)
        false
    )
)

;; Get user stake amount
(define-private (get-user-stake-amount (user principal))
    (match (map-get? user-stakes user)
        stake-data (get amount stake-data)
        u0
    )
)

;; Calculate vote weight based on stake and reputation
(define-private (calculate-vote-weight (user principal))
    (match (map-get? user-stakes user)
        stake-data
            (let (
                (base-weight (get amount stake-data))
                (reputation (get reputation stake-data))
            )
                ;; Weight = stake + (stake * reputation / 100)
                (+ base-weight (/ (* base-weight reputation) u100))
            )
        u0
    )
)

;; Check if voting period is active
(define-private (is-voting-active (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (and
                (is-eq (get status proposal) STATUS-VOTING)
                (<= stacks-block-height (get voting-ends-at proposal))
            )
        false
    )
)

;; Check if quorum is reached
(define-private (check-quorum (proposal-id uint))
    (match (map-get? proposals proposal-id)
        proposal
            (let (
                (total-votes (get total-vote-weight proposal))
                (required-votes (/ (* (var-get total-staked) QUORUM-PERCENTAGE) u100))
            )
                (>= total-votes required-votes)
            )
        false
    )
)

;; ==================== PUBLIC FUNCTIONS ====================

;; Stake tokens to participate in voting
(define-public (stake-tokens (amount uint))
    (begin
        (asserts! (var-get protocol-enabled) ERR-NOT-AUTHORIZED)
        (asserts! (>= amount MIN-STAKE-AMOUNT) ERR-INVALID-AMOUNT)

        ;; Transfer STX to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

        ;; Update or create stake
        (match (map-get? user-stakes tx-sender)
            existing-stake
                (map-set user-stakes tx-sender {
                    amount: (+ (get amount existing-stake) amount),
                    locked-until: (get locked-until existing-stake),
                    reputation: (get reputation existing-stake)
                })
            (map-set user-stakes tx-sender {
                amount: amount,
                locked-until: u0,
                reputation: u0
            })
        )

        ;; Update total staked
        (var-set total-staked (+ (var-get total-staked) amount))

        (ok amount)
    )
)

;; Unstake tokens (if not locked)
(define-public (unstake-tokens (amount uint))
    (let (
        (stake-data (unwrap! (map-get? user-stakes tx-sender) ERR-NOT-FOUND))
        (current-amount (get amount stake-data))
        (locked-until (get locked-until stake-data))
    )
        (asserts! (>= current-amount amount) ERR-INSUFFICIENT-STAKE)
        (asserts! (> stacks-block-height locked-until) ERR-COOLDOWN-ACTIVE)

        ;; Transfer STX back to user
        (try! (as-contract (stx-transfer? amount tx-sender tx-sender)))

        ;; Update stake
        (map-set user-stakes tx-sender {
            amount: (- current-amount amount),
            locked-until: locked-until,
            reputation: (get reputation stake-data)
        })

        ;; Update total staked
        (var-set total-staked (- (var-get total-staked) amount))

        (ok amount)
    )
)

;; Create a new policy proposal
(define-public (create-proposal
    (title (string-ascii 100))
    (description (string-ascii 500))
    (category (string-ascii 50))
)
    (let (
        (proposal-id (var-get proposal-nonce))
        (user-stake (get-user-stake-amount tx-sender))
    )
        (asserts! (var-get protocol-enabled) ERR-NOT-AUTHORIZED)
        (asserts! (>= user-stake MIN-STAKE-AMOUNT) ERR-INSUFFICIENT-STAKE)

        ;; Create proposal
        (map-set proposals proposal-id {
            creator: tx-sender,
            title: title,
            description: description,
            category: category,
            status: STATUS-DRAFT,
            created-at: stacks-block-height,
            voting-ends-at: u0,
            votes-for: u0,
            votes-against: u0,
            total-vote-weight: u0,
            executed: false
        })

        ;; Increment nonce
        (var-set proposal-nonce (+ proposal-id u1))

        (ok proposal-id)
    )
)

;; Start voting on a proposal
(define-public (start-voting (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-NOT-FOUND))
    )
        (asserts! (or (is-eq tx-sender (get creator proposal)) (is-admin)) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get status proposal) STATUS-DRAFT) ERR-INVALID-STATUS)

        ;; Update proposal status
        (map-set proposals proposal-id (merge proposal {
            status: STATUS-VOTING,
            voting-ends-at: (+ stacks-block-height VOTING-PERIOD)
        }))

        (ok true)
    )
)

;; Cast vote on a proposal (stake-weighted)
(define-public (cast-vote (proposal-id uint) (vote-for bool))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-NOT-FOUND))
        (vote-weight (calculate-vote-weight tx-sender))
        (vote-key { proposal-id: proposal-id, voter: tx-sender })
    )
        (asserts! (var-get protocol-enabled) ERR-NOT-AUTHORIZED)
        (asserts! (is-voting-active proposal-id) ERR-VOTING-CLOSED)
        (asserts! (> vote-weight u0) ERR-INSUFFICIENT-STAKE)
        (asserts! (is-none (map-get? user-votes vote-key)) ERR-ALREADY-VOTED)
        (asserts! (not (is-eq tx-sender (get creator proposal))) ERR-SELF-VOTE)

        ;; Record vote
        (map-set user-votes vote-key {
            vote: vote-for,
            weight: vote-weight,
            voted-at: stacks-block-height
        })

        ;; Update proposal vote counts
        (map-set proposals proposal-id (merge proposal {
            votes-for: (if vote-for
                (+ (get votes-for proposal) vote-weight)
                (get votes-for proposal)),
            votes-against: (if vote-for
                (get votes-against proposal)
                (+ (get votes-against proposal) vote-weight)),
            total-vote-weight: (+ (get total-vote-weight proposal) vote-weight)
        }))

        ;; Lock voter's stake until voting ends
        (match (map-get? user-stakes tx-sender)
            stake-data
                (map-set user-stakes tx-sender (merge stake-data {
                    locked-until: (get voting-ends-at proposal)
                }))
            false
        )

        (ok vote-weight)
    )
)

;; Finalize proposal after voting period
(define-public (finalize-proposal (proposal-id uint))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-NOT-FOUND))
    )
        (asserts! (is-eq (get status proposal) STATUS-VOTING) ERR-INVALID-STATUS)
        (asserts! (> stacks-block-height (get voting-ends-at proposal)) ERR-VOTING-ACTIVE)

        (let (
            (quorum-met (check-quorum proposal-id))
            (votes-for (get votes-for proposal))
            (votes-against (get votes-against proposal))
            (new-status (if (and quorum-met (> votes-for votes-against))
                STATUS-APPROVED
                STATUS-REJECTED))
        )
            ;; Update proposal status
            (map-set proposals proposal-id (merge proposal {
                status: new-status
            }))

            ;; Update creator reputation
            (match (map-get? user-stakes (get creator proposal))
                stake-data
                    (map-set user-stakes (get creator proposal) (merge stake-data {
                        reputation: (if (is-eq new-status STATUS-APPROVED)
                            (+ (get reputation stake-data) u5)
                            (get reputation stake-data))
                    }))
                false
            )

            (ok new-status)
        )
    )
)

;; Create a dispute on an approved/rejected proposal
(define-public (create-dispute (proposal-id uint) (reason (string-ascii 300)))
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-NOT-FOUND))
        (dispute-id (var-get dispute-nonce))
        (user-stake (get-user-stake-amount tx-sender))
        (required-stake (* MIN-STAKE-AMOUNT DISPUTE-STAKE-MULTIPLIER))
    )
        (asserts! (var-get protocol-enabled) ERR-NOT-AUTHORIZED)
        (asserts! (or (is-eq (get status proposal) STATUS-APPROVED)
                      (is-eq (get status proposal) STATUS-REJECTED)) ERR-INVALID-STATUS)
        (asserts! (is-none (map-get? proposal-disputes proposal-id)) ERR-DISPUTE-EXISTS)
        (asserts! (>= user-stake required-stake) ERR-INSUFFICIENT-STAKE)

        ;; Create dispute
        (map-set disputes dispute-id {
            proposal-id: proposal-id,
            challenger: tx-sender,
            reason: reason,
            stake-amount: required-stake,
            created-at: stacks-block-height,
            resolution-ends-at: (+ stacks-block-height DISPUTE-PERIOD),
            resolution: RESOLUTION-PENDING,
            votes-uphold: u0,
            votes-overturn: u0
        })

        ;; Link proposal to dispute
        (map-set proposal-disputes proposal-id dispute-id)

        ;; Update proposal status
        (map-set proposals proposal-id (merge proposal {
            status: STATUS-DISPUTED
        }))

        ;; Lock challenger's stake
        (match (map-get? user-stakes tx-sender)
            stake-data
                (map-set user-stakes tx-sender (merge stake-data {
                    locked-until: (+ stacks-block-height DISPUTE-PERIOD)
                }))
            false
        )

        ;; Increment nonce
        (var-set dispute-nonce (+ dispute-id u1))

        (ok dispute-id)
    )
)

;; Vote on a dispute resolution
(define-public (vote-on-dispute (dispute-id uint) (vote-uphold bool))
    (let (
        (dispute (unwrap! (map-get? disputes dispute-id) ERR-NOT-FOUND))
        (vote-weight (calculate-vote-weight tx-sender))
        (vote-key { dispute-id: dispute-id, voter: tx-sender })
    )
        (asserts! (var-get protocol-enabled) ERR-NOT-AUTHORIZED)
        (asserts! (is-eq (get resolution dispute) RESOLUTION-PENDING) ERR-INVALID-STATUS)
        (asserts! (<= stacks-block-height (get resolution-ends-at dispute)) ERR-VOTING-CLOSED)
        (asserts! (> vote-weight u0) ERR-INSUFFICIENT-STAKE)
        (asserts! (is-none (map-get? dispute-votes vote-key)) ERR-ALREADY-VOTED)
        (asserts! (not (is-eq tx-sender (get challenger dispute))) ERR-SELF-VOTE)

        ;; Record vote
        (map-set dispute-votes vote-key {
            vote-uphold: vote-uphold,
            weight: vote-weight,
            voted-at: stacks-block-height
        })

        ;; Update dispute vote counts
        (map-set disputes dispute-id (merge dispute {
            votes-uphold: (if vote-uphold
                (+ (get votes-uphold dispute) vote-weight)
                (get votes-uphold dispute)),
            votes-overturn: (if vote-uphold
                (get votes-overturn dispute)
                (+ (get votes-overturn dispute) vote-weight))
        }))

        (ok vote-weight)
    )
)

;; Resolve a dispute after resolution period
(define-public (resolve-dispute (dispute-id uint))
    (let (
        (dispute (unwrap! (map-get? disputes dispute-id) ERR-NOT-FOUND))
        (proposal (unwrap! (map-get? proposals (get proposal-id dispute)) ERR-NOT-FOUND))
    )
        (asserts! (is-eq (get resolution dispute) RESOLUTION-PENDING) ERR-INVALID-STATUS)
        (asserts! (> stacks-block-height (get resolution-ends-at dispute)) ERR-VOTING-ACTIVE)

        (let (
            (votes-uphold (get votes-uphold dispute))
            (votes-overturn (get votes-overturn dispute))
            (resolution-result (if (> votes-overturn votes-uphold)
                RESOLUTION-OVERTURNED
                RESOLUTION-UPHELD))
            (original-status (get status proposal))
        )
            ;; Update dispute
            (map-set disputes dispute-id (merge dispute {
                resolution: resolution-result
            }))

            ;; Update proposal status based on resolution
            (map-set proposals (get proposal-id dispute) (merge proposal {
                status: (if (is-eq resolution-result RESOLUTION-OVERTURNED)
                    ;; Flip the original decision
                    (if (is-eq original-status STATUS-APPROVED)
                        STATUS-REJECTED
                        STATUS-APPROVED)
                    STATUS-RESOLVED)
            }))

            ;; Update challenger reputation
            (match (map-get? user-stakes (get challenger dispute))
                stake-data
                    (map-set user-stakes (get challenger dispute) (merge stake-data {
                        reputation: (if (is-eq resolution-result RESOLUTION-OVERTURNED)
                            (+ (get reputation stake-data) u10)
                            (if (> (get reputation stake-data) u5)
                                (- (get reputation stake-data) u5)
                                u0))
                    }))
                false
            )

            (ok resolution-result)
        )
    )
)

;; ==================== MODERATOR FUNCTIONS ====================

;; Appoint a moderator (admin only)
(define-public (appoint-moderator (moderator principal))
    (begin
        (asserts! (is-admin) ERR-NOT-AUTHORIZED)

        (map-set moderators moderator {
            is-active: true,
            appointed-at: stacks-block-height,
            actions-taken: u0
        })

        (ok true)
    )
)

;; Remove a moderator (admin only)
(define-public (remove-moderator (moderator principal))
    (begin
        (asserts! (is-admin) ERR-NOT-AUTHORIZED)

        (match (map-get? moderators moderator)
            mod-data
                (map-set moderators moderator (merge mod-data {
                    is-active: false
                }))
            false
        )

        (ok true)
    )
)

;; Moderator action: Emergency pause proposal
(define-public (moderate-proposal
    (proposal-id uint)
    (action-type (string-ascii 50))
    (reason (string-ascii 200))
)
    (let (
        (proposal (unwrap! (map-get? proposals proposal-id) ERR-NOT-FOUND))
        (action-id (var-get moderation-action-nonce))
    )
        (asserts! (is-moderator tx-sender) ERR-NOT-AUTHORIZED)

        ;; Log moderation action
        (map-set moderation-actions action-id {
            moderator: tx-sender,
            proposal-id: proposal-id,
            action-type: action-type,
            timestamp: stacks-block-height,
            reason: reason
        })

        ;; Update moderator stats
        (match (map-get? moderators tx-sender)
            mod-data
                (map-set moderators tx-sender (merge mod-data {
                    actions-taken: (+ (get actions-taken mod-data) u1)
                }))
            false
        )

        ;; Increment action nonce
        (var-set moderation-action-nonce (+ action-id u1))

        (ok action-id)
    )
)

;; ==================== ADMIN FUNCTIONS ====================

;; Transfer admin role
(define-public (transfer-admin (new-admin principal))
    (begin
        (asserts! (is-admin) ERR-NOT-AUTHORIZED)
        (var-set contract-admin new-admin)
        (ok true)
    )
)

;; Toggle protocol enabled status
(define-public (set-protocol-enabled (enabled bool))
    (begin
        (asserts! (is-admin) ERR-NOT-AUTHORIZED)
        (var-set protocol-enabled enabled)
        (ok enabled)
    )
)

;; ==================== READ-ONLY FUNCTIONS ====================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
    (map-get? proposals proposal-id)
)

;; Get user stake info
(define-read-only (get-user-stake (user principal))
    (map-get? user-stakes user)
)

;; Get user vote on proposal
(define-read-only (get-user-vote (proposal-id uint) (voter principal))
    (map-get? user-votes { proposal-id: proposal-id, voter: voter })
)

;; Get dispute details
(define-read-only (get-dispute (dispute-id uint))
    (map-get? disputes dispute-id)
)

;; Get dispute for proposal
(define-read-only (get-proposal-dispute (proposal-id uint))
    (match (map-get? proposal-disputes proposal-id)
        dispute-id (map-get? disputes dispute-id)
        none
    )
)

;; Get user vote on dispute
(define-read-only (get-dispute-vote (dispute-id uint) (voter principal))
    (map-get? dispute-votes { dispute-id: dispute-id, voter: voter })
)

;; Get moderator info
(define-read-only (get-moderator (moderator principal))
    (map-get? moderators moderator)
)

;; Get moderation action
(define-read-only (get-moderation-action (action-id uint))
    (map-get? moderation-actions action-id)
)

;; Get total staked amount
(define-read-only (get-total-staked)
    (var-get total-staked)
)

;; Get proposal count
(define-read-only (get-proposal-count)
    (var-get proposal-nonce)
)

;; Get dispute count
(define-read-only (get-dispute-count)
    (var-get dispute-nonce)
)

;; Check if protocol is enabled
(define-read-only (is-protocol-enabled)
    (var-get protocol-enabled)
)

;; Get contract admin
(define-read-only (get-admin)
    (var-get contract-admin)
)

;; Calculate current vote weight for user
(define-read-only (get-vote-weight (user principal))
    (calculate-vote-weight user)
)

;; Check if user has voted on proposal
(define-read-only (has-voted (proposal-id uint) (voter principal))
    (is-some (map-get? user-votes { proposal-id: proposal-id, voter: voter }))
)

;; Check if user has voted on dispute
(define-read-only (has-voted-dispute (dispute-id uint) (voter principal))
    (is-some (map-get? dispute-votes { dispute-id: dispute-id, voter: voter }))
)

;; Get proposal status as string
(define-read-only (get-proposal-status-name (status uint))
    (if (is-eq status STATUS-DRAFT) "draft"
    (if (is-eq status STATUS-VOTING) "voting"
    (if (is-eq status STATUS-APPROVED) "approved"
    (if (is-eq status STATUS-REJECTED) "rejected"
    (if (is-eq status STATUS-DISPUTED) "disputed"
    (if (is-eq status STATUS-RESOLVED) "resolved"
    "unknown"))))))
)
