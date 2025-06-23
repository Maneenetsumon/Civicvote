(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u101))
(define-constant ERR_VOTING_CLOSED (err u102))
(define-constant ERR_ALREADY_VOTED (err u103))
(define-constant ERR_INSUFFICIENT_FUNDS (err u104))
(define-constant ERR_PROPOSAL_ACTIVE (err u105))
(define-constant ERR_INVALID_VOTE (err u106))

(define-data-var proposal-counter uint u0)
(define-data-var total-budget uint u0)

(define-map proposals
  { proposal-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    budget-requested: uint,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    proposer: principal,
    status: (string-ascii 20),
    category: (string-ascii 50)
  }
)

(define-map votes
  { proposal-id: uint, voter: principal }
  { vote: bool, block-height: uint }
)

(define-map citizen-registry
  { citizen: principal }
  { registered: bool, registration-block: uint }
)

(define-map budget-allocations
  { category: (string-ascii 50) }
  { allocated-amount: uint, spent-amount: uint }
)

(define-public (register-citizen)
  (begin
    (map-set citizen-registry
      { citizen: tx-sender }
      { registered: true, registration-block: stacks-block-height }
    )
    (ok true)
  )
)

(define-public (set-total-budget (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set total-budget amount)
    (ok true)
  )
)

(define-public (allocate-category-budget (category (string-ascii 50)) (amount uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (map-set budget-allocations
      { category: category }
      { allocated-amount: amount, spent-amount: u0 }
    )
    (ok true)
  )
)

(define-public (create-proposal 
  (title (string-ascii 100))
  (description (string-ascii 500))
  (budget-requested uint)
  (voting-duration uint)
  (category (string-ascii 50))
)
  (let
    (
      (proposal-id (+ (var-get proposal-counter) u1))
      (citizen-data (map-get? citizen-registry { citizen: tx-sender }))
    )
    (asserts! (is-some citizen-data) ERR_NOT_AUTHORIZED)
    (asserts! (get registered (unwrap-panic citizen-data)) ERR_NOT_AUTHORIZED)
    
    (map-set proposals
      { proposal-id: proposal-id }
      {
        title: title,
        description: description,
        budget-requested: budget-requested,
        votes-for: u0,
        votes-against: u0,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height voting-duration),
        proposer: tx-sender,
        status: "active",
        category: category
      }
    )
    (var-set proposal-counter proposal-id)
    (ok proposal-id)
  )
)

(define-public (vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (citizen-data (unwrap! (map-get? citizen-registry { citizen: tx-sender }) ERR_NOT_AUTHORIZED))
      (existing-vote (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
    )
    (asserts! (get registered citizen-data) ERR_NOT_AUTHORIZED)
    (asserts! (is-none existing-vote) ERR_ALREADY_VOTED)
    (asserts! (is-eq (get status proposal) "active") ERR_VOTING_CLOSED)
    (asserts! (<= stacks-block-height (get end-block proposal)) ERR_VOTING_CLOSED)
    
    (map-set votes
      { proposal-id: proposal-id, voter: tx-sender }
      { vote: vote-for, block-height: stacks-block-height }
    )
    
    (if vote-for
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { votes-for: (+ (get votes-for proposal) u1) })
      )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { votes-against: (+ (get votes-against proposal) u1) })
      )
    )
    (ok true)
  )
)

(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (category-budget (map-get? budget-allocations { category: (get category proposal) }))
    )
    (asserts! (> stacks-block-height (get end-block proposal)) ERR_PROPOSAL_ACTIVE)
    (asserts! (is-eq (get status proposal) "active") ERR_VOTING_CLOSED)
    
    (if (> (get votes-for proposal) (get votes-against proposal))
      (begin
        (if (is-some category-budget)
          (let
            (
              (budget-data (unwrap-panic category-budget))
              (available-budget (- (get allocated-amount budget-data) (get spent-amount budget-data)))
            )
            (if (>= available-budget (get budget-requested proposal))
              (begin
                (map-set budget-allocations
                  { category: (get category proposal) }
                  (merge budget-data { spent-amount: (+ (get spent-amount budget-data) (get budget-requested proposal)) })
                )
                (map-set proposals
                  { proposal-id: proposal-id }
                  (merge proposal { status: "approved" })
                )
              )
              (map-set proposals
                { proposal-id: proposal-id }
                (merge proposal { status: "rejected-budget" })
              )
            )
          )
          (map-set proposals
            { proposal-id: proposal-id }
            (merge proposal { status: "approved" })
          )
        )
      )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { status: "rejected" })
      )
    )
    (ok true)
  )
)

(define-public (emergency-close-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status proposal) "active") ERR_VOTING_CLOSED)
    
    (map-set proposals
      { proposal-id: proposal-id }
      (merge proposal { status: "emergency-closed" })
    )
    (ok true)
  )
)

(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

(define-read-only (is-citizen-registered (citizen principal))
  (default-to false (get registered (map-get? citizen-registry { citizen: citizen })))
)

(define-read-only (get-proposal-count)
  (var-get proposal-counter)
)

(define-read-only (get-total-budget)
  (var-get total-budget)
)

(define-read-only (get-category-budget (category (string-ascii 50)))
  (map-get? budget-allocations { category: category })
)

(define-read-only (get-proposal-results (proposal-id uint))
  (let
    (
      (proposal (map-get? proposals { proposal-id: proposal-id }))
    )
    (if (is-some proposal)
      (let
        (
          (prop-data (unwrap-panic proposal))
          (total-votes (+ (get votes-for prop-data) (get votes-against prop-data)))
        )
        (some {
          proposal-id: proposal-id,
          votes-for: (get votes-for prop-data),
          votes-against: (get votes-against prop-data),
          total-votes: total-votes,
          status: (get status prop-data),
          budget-requested: (get budget-requested prop-data)
        })
      )
      none
    )
  )
)

(define-read-only (is-voting-active (proposal-id uint))
  (let
    (
      (proposal (map-get? proposals { proposal-id: proposal-id }))
    )
    (if (is-some proposal)
      (let
        (
          (prop-data (unwrap-panic proposal))
        )
        (and 
          (is-eq (get status prop-data) "active")
          (<= stacks-block-height (get end-block prop-data))
        )
      )
      false
    )
  )
)

(define-read-only (get-citizen-info (citizen principal))
  (map-get? citizen-registry { citizen: citizen })
)