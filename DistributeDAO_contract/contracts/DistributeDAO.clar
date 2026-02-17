;; title: DistributeDAO
;; version: 1.0.0
;; summary: Profit-sharing protocol with tokenized reward claims and automated distribution mechanics
;; description:
;;   DistributeDAO enables on-chain profit sharing by allowing an admin to deposit STX rewards
;;   into the contract, which are then distributed proportionally to registered participants
;;   based on their share weights. Participants receive tokenized "reward claim" vouchers
;;   (tracked on-chain) and can claim their allocated STX at any time. Each distribution
;;   round is tracked independently, preventing double-claims.

;; ============================================================
;; traits
;; ============================================================

;; ============================================================
;; token definitions
;; ============================================================

;; Fungible token used as a governance/share token to represent
;; a participant's proportional stake in the DAO.
(define-fungible-token distribute-dao-token)

;; ============================================================
;; constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-ALREADY-REGISTERED   (err u101))
(define-constant ERR-NOT-REGISTERED       (err u102))
(define-constant ERR-ZERO-AMOUNT          (err u103))
(define-constant ERR-NO-ACTIVE-ROUND      (err u104))
(define-constant ERR-ROUND-ACTIVE         (err u105))
(define-constant ERR-ALREADY-CLAIMED      (err u106))
(define-constant ERR-INSUFFICIENT-BALANCE (err u107))
(define-constant ERR-ZERO-SHARES          (err u108))
(define-constant ERR-TRANSFER-FAILED      (err u109))
(define-constant ERR-INVALID-PARTICIPANT  (err u110))

;; ============================================================
;; data vars
;; ============================================================

;; Total shares issued across all participants
(define-data-var total-shares uint u0)

;; Current distribution round ID (0 = no round started yet)
(define-data-var current-round uint u0)

;; Whether a distribution round is currently open for claims
(define-data-var round-active bool false)

;; Total STX deposited into the current round's reward pool
(define-data-var round-reward-pool uint u0)

;; Cumulative STX distributed across all completed rounds
(define-data-var total-distributed uint u0)

;; ============================================================
;; data maps
;; ============================================================

;; Participant registry: maps principal -> share weight
(define-map participants
  principal
  { shares: uint, registered-at-block: uint })

;; Tracks whether a participant has claimed in a given round
;; Key: { round-id, participant }
(define-map round-claims
  { round-id: uint, participant: principal }
  { claimed: bool, amount: uint })

;; Per-round metadata
(define-map round-info
  uint
  { reward-pool:     uint,
    total-shares:    uint,
    start-block:     uint,
    end-block:       uint,
    finalized:       bool })

;; ============================================================
;; public functions
;; ============================================================

;; ---------------------------------------------------------------------------
;; register-participant
;; Registers a new participant with an initial share weight.
;; Only the contract owner may register participants.
;; ---------------------------------------------------------------------------
(define-public (register-participant (participant principal) (shares uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (> shares u0) ERR-ZERO-SHARES)
    (asserts! (is-none (map-get? participants participant)) ERR-ALREADY-REGISTERED)

    ;; Mint DAO tokens equal to the participant's share weight
    (try! (ft-mint? distribute-dao-token shares participant))

    ;; Record participant in the registry
    (map-set participants participant
      { shares: shares, registered-at-block: stacks-block-height })

    ;; Update global total shares
    (var-set total-shares (+ (var-get total-shares) shares))

    (print { event: "participant-registered", participant: participant, shares: shares })
    (ok true)))

;; ---------------------------------------------------------------------------
;; update-participant-shares
;; Adjusts an existing participant's share weight.
;; Only the contract owner may call this; no active round must be open.
;; ---------------------------------------------------------------------------
(define-public (update-participant-shares (participant principal) (new-shares uint))
  (let ((record (unwrap! (map-get? participants participant) ERR-NOT-REGISTERED))
        (old-shares (get shares record)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get round-active)) ERR-ROUND-ACTIVE)
    (asserts! (> new-shares u0) ERR-ZERO-SHARES)

    ;; Adjust DAO token holdings to reflect the new share weight
    (if (> new-shares old-shares)
      (try! (ft-mint? distribute-dao-token (- new-shares old-shares) participant))
      (try! (ft-burn? distribute-dao-token (- old-shares new-shares) participant)))

    ;; Update total shares
    (var-set total-shares
      (+ (- (var-get total-shares) old-shares) new-shares))

    ;; Update participant record
    (map-set participants participant
      (merge record { shares: new-shares }))

    (print { event: "shares-updated", participant: participant,
             old-shares: old-shares, new-shares: new-shares })
    (ok true)))

;; ---------------------------------------------------------------------------
;; start-distribution-round
;; Opens a new distribution round and deposits STX rewards into the pool.
;; Only the contract owner may call this; no round must currently be active.
;; ---------------------------------------------------------------------------
(define-public (start-distribution-round (reward-amount uint))
  (let ((new-round (+ (var-get current-round) u1))
        (shares    (var-get total-shares)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get round-active)) ERR-ROUND-ACTIVE)
    (asserts! (> reward-amount u0) ERR-ZERO-AMOUNT)
    (asserts! (> shares u0) ERR-ZERO-SHARES)

    ;; Transfer STX reward into contract
    (try! (stx-transfer? reward-amount tx-sender (as-contract tx-sender)))

    ;; Persist round metadata
    (map-set round-info new-round
      { reward-pool:  reward-amount,
        total-shares: shares,
        start-block:  stacks-block-height,
        end-block:    u0,
        finalized:    false })

    ;; Activate round
    (var-set current-round new-round)
    (var-set round-active true)
    (var-set round-reward-pool reward-amount)

    (print { event: "round-started", round-id: new-round,
             reward-pool: reward-amount, total-shares: shares })
    (ok new-round)))

;; ---------------------------------------------------------------------------
;; claim-reward
;; Allows a registered participant to claim their proportional STX reward
;; for the currently active distribution round.
;; ---------------------------------------------------------------------------
(define-public (claim-reward)
  (let ((round-id   (var-get current-round))
        (participant tx-sender))
    (let ((record     (unwrap! (map-get? participants participant) ERR-NOT-REGISTERED))
          (info       (unwrap! (map-get? round-info round-id) ERR-NO-ACTIVE-ROUND))
          (claim-key  { round-id: round-id, participant: participant }))

    (asserts! (var-get round-active) ERR-NO-ACTIVE-ROUND)

    ;; Prevent double-claiming
    (asserts!
      (match (map-get? round-claims claim-key)
        existing (not (get claimed existing))
        true)
      ERR-ALREADY-CLAIMED)

    ;; Calculate proportional reward:  (shares * pool) / total-shares
    (let ((payout (/ (* (get shares record) (get reward-pool info))
                     (get total-shares info))))

      (asserts! (> payout u0) ERR-ZERO-AMOUNT)

      ;; Transfer STX to participant
      (try! (as-contract (stx-transfer? payout tx-sender participant)))

      ;; Record claim
      (map-set round-claims claim-key { claimed: true, amount: payout })

      (print { event: "reward-claimed", round-id: round-id,
               participant: participant, amount: payout })
      (ok payout)))))

;; ---------------------------------------------------------------------------
;; finalize-round
;; Closes the current distribution round. Any unclaimed STX remains in the
;; contract and can be rolled over in a future round by the owner.
;; Only the contract owner may finalize.
;; ---------------------------------------------------------------------------
(define-public (finalize-round)
  (let ((round-id (var-get current-round))
        (pool     (var-get round-reward-pool)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (var-get round-active) ERR-NO-ACTIVE-ROUND)

    ;; Update round metadata with finalization info
    (match (map-get? round-info round-id)
      info (map-set round-info round-id
             (merge info { end-block: stacks-block-height, finalized: true }))
      false)

    ;; Accumulate distributed totals (full pool is considered "distributed")
    (var-set total-distributed (+ (var-get total-distributed) pool))

    ;; Deactivate round
    (var-set round-active false)
    (var-set round-reward-pool u0)

    (print { event: "round-finalized", round-id: round-id, pool: pool })
    (ok true)))

;; ---------------------------------------------------------------------------
;; withdraw-unclaimed
;; Allows the contract owner to reclaim STX left unclaimed after a round
;; is finalized (e.g., to roll over into the next round's pool).
;; ---------------------------------------------------------------------------
(define-public (withdraw-unclaimed (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (asserts! (not (var-get round-active)) ERR-ROUND-ACTIVE)
    (asserts! (> amount u0) ERR-ZERO-AMOUNT)
    (asserts! (<= amount (stx-get-balance (as-contract tx-sender)))
              ERR-INSUFFICIENT-BALANCE)

    (try! (as-contract (stx-transfer? amount tx-sender CONTRACT-OWNER)))

    (print { event: "unclaimed-withdrawn", amount: amount })
    (ok true)))

;; ============================================================
;; read only functions
;; ============================================================

;; Returns the share weight and registration block for a participant
(define-read-only (get-participant (participant principal))
  (map-get? participants participant))

;; Returns metadata for a specific distribution round
(define-read-only (get-round-info (round-id uint))
  (map-get? round-info round-id))

;; Returns claim status for a participant in a specific round
(define-read-only (get-claim-status (round-id uint) (participant principal))
  (default-to
    { claimed: false, amount: u0 }
    (map-get? round-claims { round-id: round-id, participant: participant })))

;; Returns the current global state of the contract
(define-read-only (get-contract-state)
  { total-shares:      (var-get total-shares),
    current-round:     (var-get current-round),
    round-active:      (var-get round-active),
    round-reward-pool: (var-get round-reward-pool),
    total-distributed: (var-get total-distributed),
    contract-balance:  (stx-get-balance (as-contract tx-sender)) })

;; Returns the DAO token balance (= share weight) for any principal
(define-read-only (get-token-balance (holder principal))
  (ft-get-balance distribute-dao-token holder))

;; Calculates the pending payout for a participant in the active round
;; without executing the claim
(define-read-only (calculate-pending-reward (participant principal))
  (match (map-get? participants participant)
    record
      (if (var-get round-active)
        (match (map-get? round-info (var-get current-round))
          info
            (let ((claim-key { round-id: (var-get current-round),
                               participant: participant }))
              (match (map-get? round-claims claim-key)
                existing (if (get claimed existing)
                           (ok u0)
                           (ok (/ (* (get shares record) (get reward-pool info))
                                  (get total-shares info))))
                (ok (/ (* (get shares record) (get reward-pool info))
                       (get total-shares info)))))
          (ok u0))
        (ok u0))
    (ok u0)))

;; ============================================================
;; private functions
;; ============================================================

;; (No private helpers required for current feature set)
