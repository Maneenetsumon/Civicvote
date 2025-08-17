(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u101))
(define-constant ERR_VOTING_CLOSED (err u102))
(define-constant ERR_ALREADY_VOTED (err u103))
(define-constant ERR_INSUFFICIENT_FUNDS (err u104))
(define-constant ERR_PROPOSAL_ACTIVE (err u105))
(define-constant ERR_INVALID_VOTE (err u106))
(define-constant ERR_DELEGATION_ACTIVE (err u107))
(define-constant ERR_SELF_DELEGATION (err u108))
(define-constant ERR_CIRCULAR_DELEGATION (err u109))
(define-constant ERR_DELEGATE_NOT_FOUND (err u110))
(define-constant ERR_ALREADY_DELEGATED (err u111))
(define-constant ERR_NOT_DELEGATED (err u112))
(define-constant ERR_INVALID_DELEGATION (err u113))
(define-constant ERR_DELEGATION_EXPIRED (err u114))
(define-constant ERR_AMENDMENT_NOT_FOUND (err u115))
(define-constant ERR_AMENDMENT_CLOSED (err u116))
(define-constant ERR_CANNOT_AMEND_FINALIZED (err u117))
(define-constant ERR_INVALID_AMENDMENT_TYPE (err u118))
(define-constant ERR_AMENDMENT_ALREADY_APPLIED (err u119))
(define-constant ERR_NOT_AMENDMENT_PROPOSER (err u120))

(define-data-var proposal-counter uint u0)
(define-data-var total-budget uint u0)
(define-data-var delegation-counter uint u0)
(define-data-var amendment-counter uint u0)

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

(define-map delegations
  { delegator: principal }
  { 
    delegate: principal,
    delegation-id: uint,
    created-block: uint,
    expires-block: uint,
    categories: (list 10 (string-ascii 50)),
    active: bool
  }
)

(define-map delegate-profiles
  { delegate: principal }
  {
    expertise-categories: (list 10 (string-ascii 50)),
    total-delegators: uint,
    total-votes-cast: uint,
    reputation-score: uint,
    bio: (string-ascii 200)
  }
)

(define-map delegation-votes
  { proposal-id: uint, voter: principal }
  { 
    vote: bool,
    block-height: uint,
    voting-power: uint,
    delegated-by: (list 50 principal)
  }
)

(define-map voting-power-snapshots
  { proposal-id: uint, voter: principal }
  { 
    direct-power: uint,
    delegated-power: uint,
    total-power: uint
  }
)

(define-map amendments
  { amendment-id: uint }
  {
    proposal-id: uint,
    amendment-type: (string-ascii 20),
    original-value: (string-ascii 500),
    proposed-value: (string-ascii 500),
    proposer: principal,
    votes-for: uint,
    votes-against: uint,
    start-block: uint,
    end-block: uint,
    status: (string-ascii 20),
    applied-block: (optional uint)
  }
)

(define-map amendment-votes
  { amendment-id: uint, voter: principal }
  { vote: bool, block-height: uint }
)

(define-map proposal-amendment-history
  { proposal-id: uint }
  {
    amendment-count: uint,
    amendment-ids: (list 20 uint),
    last-amendment-block: uint
  }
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

(define-public (create-delegate-profile 
  (expertise-categories (list 10 (string-ascii 50)))
  (bio (string-ascii 200))
)
  (let
    (
      (citizen-data (unwrap! (map-get? citizen-registry { citizen: tx-sender }) ERR_NOT_AUTHORIZED))
    )
    (asserts! (get registered citizen-data) ERR_NOT_AUTHORIZED)
    
    (map-set delegate-profiles
      { delegate: tx-sender }
      {
        expertise-categories: expertise-categories,
        total-delegators: u0,
        total-votes-cast: u0,
        reputation-score: u100,
        bio: bio
      }
    )
    (ok true)
  )
)

(define-public (delegate-voting-power 
  (delegate principal)
  (duration uint)
  (categories (list 10 (string-ascii 50)))
)
  (let
    (
      (citizen-data (unwrap! (map-get? citizen-registry { citizen: tx-sender }) ERR_NOT_AUTHORIZED))
      (delegate-data (unwrap! (map-get? citizen-registry { citizen: delegate }) ERR_DELEGATE_NOT_FOUND))
      (delegate-profile (unwrap! (map-get? delegate-profiles { delegate: delegate }) ERR_DELEGATE_NOT_FOUND))
      (existing-delegation (map-get? delegations { delegator: tx-sender }))
      (delegation-id (+ (var-get delegation-counter) u1))
      (expires-block (+ stacks-block-height duration))
    )
    (asserts! (get registered citizen-data) ERR_NOT_AUTHORIZED)
    (asserts! (get registered delegate-data) ERR_DELEGATE_NOT_FOUND)
    (asserts! (not (is-eq tx-sender delegate)) ERR_SELF_DELEGATION)
    (asserts! (is-none existing-delegation) ERR_ALREADY_DELEGATED)
    
    (map-set delegations
      { delegator: tx-sender }
      {
        delegate: delegate,
        delegation-id: delegation-id,
        created-block: stacks-block-height,
        expires-block: expires-block,
        categories: categories,
        active: true
      }
    )
    
    (map-set delegate-profiles
      { delegate: delegate }
      (merge delegate-profile 
        { total-delegators: (+ (get total-delegators delegate-profile) u1) }
      )
    )
    
    (var-set delegation-counter delegation-id)
    (ok delegation-id)
  )
)

(define-public (revoke-delegation)
  (let
    (
      (citizen-data (unwrap! (map-get? citizen-registry { citizen: tx-sender }) ERR_NOT_AUTHORIZED))
      (delegation-data (unwrap! (map-get? delegations { delegator: tx-sender }) ERR_NOT_DELEGATED))
      (delegate-profile (unwrap! (map-get? delegate-profiles { delegate: (get delegate delegation-data) }) ERR_DELEGATE_NOT_FOUND))
    )
    (asserts! (get registered citizen-data) ERR_NOT_AUTHORIZED)
    (asserts! (get active delegation-data) ERR_INVALID_DELEGATION)
    
    (map-set delegations
      { delegator: tx-sender }
      (merge delegation-data { active: false })
    )
    
    (map-set delegate-profiles
      { delegate: (get delegate delegation-data) }
      (merge delegate-profile 
        { total-delegators: (- (get total-delegators delegate-profile) u1) }
      )
    )
    
    (ok true)
  )
)

(define-public (delegate-vote-on-proposal (proposal-id uint) (vote-for bool))
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (citizen-data (unwrap! (map-get? citizen-registry { citizen: tx-sender }) ERR_NOT_AUTHORIZED))
      (delegate-profile (unwrap! (map-get? delegate-profiles { delegate: tx-sender }) ERR_NOT_AUTHORIZED))
      (existing-vote (map-get? delegation-votes { proposal-id: proposal-id, voter: tx-sender }))
      (voting-power (get-delegate-voting-power tx-sender proposal-id))
    )
    (asserts! (get registered citizen-data) ERR_NOT_AUTHORIZED)
    (asserts! (is-none existing-vote) ERR_ALREADY_VOTED)
    (asserts! (is-eq (get status proposal) "active") ERR_VOTING_CLOSED)
    (asserts! (<= stacks-block-height (get end-block proposal)) ERR_VOTING_CLOSED)
    (asserts! (> voting-power u0) ERR_INVALID_DELEGATION)
    
    (map-set delegation-votes
      { proposal-id: proposal-id, voter: tx-sender }
      { 
        vote: vote-for,
        block-height: stacks-block-height,
        voting-power: voting-power,
        delegated-by: (get-active-delegators tx-sender (get category proposal))
      }
    )
    
    (let
      (
        (updated-votes-for (if vote-for (+ (get votes-for proposal) voting-power) (get votes-for proposal)))
        (updated-votes-against (if vote-for (get votes-against proposal) (+ (get votes-against proposal) voting-power)))
      )
      (map-set proposals
        { proposal-id: proposal-id }
        (merge proposal { 
          votes-for: updated-votes-for,
          votes-against: updated-votes-against
        })
      )
    )
    
    (map-set delegate-profiles
      { delegate: tx-sender }
      (merge delegate-profile 
        { 
          total-votes-cast: (+ (get total-votes-cast delegate-profile) u1),
          reputation-score: (+ (get reputation-score delegate-profile) u1)
        }
      )
    )
    
    (ok true)
  )
)

(define-public (update-delegate-reputation (delegate principal) (score-change int))
  (let
    (
      (delegate-profile (unwrap! (map-get? delegate-profiles { delegate: delegate }) ERR_DELEGATE_NOT_FOUND))
      (current-score (get reputation-score delegate-profile))
      (new-score (if (> score-change 0) 
                    (+ current-score (to-uint score-change))
                    (if (>= current-score (to-uint (- score-change)))
                        (- current-score (to-uint (- score-change)))
                        u0)))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    
    (map-set delegate-profiles
      { delegate: delegate }
      (merge delegate-profile { reputation-score: new-score })
    )
    
    (ok true)
  )
)

(define-read-only (get-delegation-info (delegator principal))
  (map-get? delegations { delegator: delegator })
)

(define-read-only (get-delegate-profile (delegate principal))
  (map-get? delegate-profiles { delegate: delegate })
)

(define-read-only (get-delegate-voting-power (delegate principal) (proposal-id uint))
  (let
    (
      (delegators (get-active-delegators delegate ""))
      (direct-power u1)
    )
    (+ direct-power (len delegators))
  )
)

(define-read-only (get-active-delegators (delegate principal) (category (string-ascii 50)))
  (list)
)

(define-read-only (check-active-delegation (delegator principal) (result (list 50 principal)))
  (let
    (
      (delegation-data (map-get? delegations { delegator: delegator }))
    )
    (if (is-some delegation-data)
      (let
        (
          (delegation (unwrap-panic delegation-data))
        )
        (if (and 
              (get active delegation)
              (> (get expires-block delegation) stacks-block-height))
          (unwrap-panic (as-max-len? (append result delegator) u50))
          result
        )
      )
      result
    )
  )
)

(define-read-only (is-delegation-active (delegator principal))
  (let
    (
      (delegation-data (map-get? delegations { delegator: delegator }))
    )
    (if (is-some delegation-data)
      (let
        (
          (delegation (unwrap-panic delegation-data))
        )
        (and 
          (get active delegation)
          (> (get expires-block delegation) stacks-block-height)
        )
      )
      false
    )
  )
)

(define-read-only (get-delegation-count)
  (var-get delegation-counter)
)

(define-read-only (get-voting-power-snapshot (proposal-id uint) (voter principal))
  (map-get? voting-power-snapshots { proposal-id: proposal-id, voter: voter })
)

(define-public (propose-amendment 
  (proposal-id uint)
  (amendment-type (string-ascii 20))
  (original-value (string-ascii 500))
  (proposed-value (string-ascii 500))
  (voting-duration uint)
)
  (let
    (
      (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (citizen-data (unwrap! (map-get? citizen-registry { citizen: tx-sender }) ERR_NOT_AUTHORIZED))
      (amendment-id (+ (var-get amendment-counter) u1))
      (history (default-to 
                 { amendment-count: u0, amendment-ids: (list), last-amendment-block: u0 }
                 (map-get? proposal-amendment-history { proposal-id: proposal-id })))
    )
    (asserts! (get registered citizen-data) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status proposal) "active") ERR_CANNOT_AMEND_FINALIZED)
    (asserts! (<= stacks-block-height (get end-block proposal)) ERR_VOTING_CLOSED)
    (asserts! (or 
                (is-eq amendment-type "title")
                (or (is-eq amendment-type "description")
                    (or (is-eq amendment-type "budget")
                        (is-eq amendment-type "category"))))
              ERR_INVALID_AMENDMENT_TYPE)
    
    (map-set amendments
      { amendment-id: amendment-id }
      {
        proposal-id: proposal-id,
        amendment-type: amendment-type,
        original-value: original-value,
        proposed-value: proposed-value,
        proposer: tx-sender,
        votes-for: u0,
        votes-against: u0,
        start-block: stacks-block-height,
        end-block: (+ stacks-block-height voting-duration),
        status: "active",
        applied-block: none
      }
    )
    
    (map-set proposal-amendment-history
      { proposal-id: proposal-id }
      {
        amendment-count: (+ (get amendment-count history) u1),
        amendment-ids: (unwrap-panic (as-max-len? 
                        (append (get amendment-ids history) amendment-id) 
                        u20)),
        last-amendment-block: stacks-block-height
      }
    )
    
    (var-set amendment-counter amendment-id)
    (ok amendment-id)
  )
)

(define-public (vote-on-amendment (amendment-id uint) (vote-for bool))
  (let
    (
      (amendment (unwrap! (map-get? amendments { amendment-id: amendment-id }) ERR_AMENDMENT_NOT_FOUND))
      (citizen-data (unwrap! (map-get? citizen-registry { citizen: tx-sender }) ERR_NOT_AUTHORIZED))
      (existing-vote (map-get? amendment-votes { amendment-id: amendment-id, voter: tx-sender }))
    )
    (asserts! (get registered citizen-data) ERR_NOT_AUTHORIZED)
    (asserts! (is-none existing-vote) ERR_ALREADY_VOTED)
    (asserts! (is-eq (get status amendment) "active") ERR_AMENDMENT_CLOSED)
    (asserts! (<= stacks-block-height (get end-block amendment)) ERR_AMENDMENT_CLOSED)
    
    (map-set amendment-votes
      { amendment-id: amendment-id, voter: tx-sender }
      { vote: vote-for, block-height: stacks-block-height }
    )
    
    (if vote-for
      (map-set amendments
        { amendment-id: amendment-id }
        (merge amendment { votes-for: (+ (get votes-for amendment) u1) })
      )
      (map-set amendments
        { amendment-id: amendment-id }
        (merge amendment { votes-against: (+ (get votes-against amendment) u1) })
      )
    )
    (ok true)
  )
)

(define-public (finalize-amendment (amendment-id uint))
  (let
    (
      (amendment (unwrap! (map-get? amendments { amendment-id: amendment-id }) ERR_AMENDMENT_NOT_FOUND))
      (proposal (unwrap! (map-get? proposals { proposal-id: (get proposal-id amendment) }) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (> stacks-block-height (get end-block amendment)) ERR_AMENDMENT_CLOSED)
    (asserts! (is-eq (get status amendment) "active") ERR_AMENDMENT_CLOSED)
    
    (if (> (get votes-for amendment) (get votes-against amendment))
      (begin
        (map-set amendments
          { amendment-id: amendment-id }
          (merge amendment { 
            status: "approved",
            applied-block: (some stacks-block-height)
          })
        )
        (ok true)
      )
      (begin
        (map-set amendments
          { amendment-id: amendment-id }
          (merge amendment { status: "rejected" })
        )
        (ok true)
      )
    )
  )
)



(define-public (withdraw-amendment (amendment-id uint))
  (let
    (
      (amendment (unwrap! (map-get? amendments { amendment-id: amendment-id }) ERR_AMENDMENT_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get proposer amendment)) ERR_NOT_AMENDMENT_PROPOSER)
    (asserts! (is-eq (get status amendment) "active") ERR_AMENDMENT_CLOSED)
    
    (map-set amendments
      { amendment-id: amendment-id }
      (merge amendment { status: "withdrawn" })
    )
    (ok true)
  )
)

(define-read-only (get-amendment (amendment-id uint))
  (map-get? amendments { amendment-id: amendment-id })
)

(define-read-only (get-amendment-vote (amendment-id uint) (voter principal))
  (map-get? amendment-votes { amendment-id: amendment-id, voter: voter })
)

(define-read-only (get-proposal-amendment-history (proposal-id uint))
  (map-get? proposal-amendment-history { proposal-id: proposal-id })
)

(define-read-only (get-amendment-count)
  (var-get amendment-counter)
)

(define-read-only (get-amendment-results (amendment-id uint))
  (let
    (
      (amendment (map-get? amendments { amendment-id: amendment-id }))
    )
    (if (is-some amendment)
      (let
        (
          (amend-data (unwrap-panic amendment))
          (total-votes (+ (get votes-for amend-data) (get votes-against amend-data)))
        )
        (some {
          amendment-id: amendment-id,
          proposal-id: (get proposal-id amend-data),
          votes-for: (get votes-for amend-data),
          votes-against: (get votes-against amend-data),
          total-votes: total-votes,
          status: (get status amend-data),
          amendment-type: (get amendment-type amend-data)
        })
      )
      none
    )
  )
)

(define-read-only (is-amendment-active (amendment-id uint))
  (let
    (
      (amendment (map-get? amendments { amendment-id: amendment-id }))
    )
    (if (is-some amendment)
      (let
        (
          (amend-data (unwrap-panic amendment))
        )
        (and 
          (is-eq (get status amend-data) "active")
          (<= stacks-block-height (get end-block amend-data))
        )
      )
      false
    )
  )
)



