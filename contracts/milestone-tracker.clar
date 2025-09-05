;; Milestone Tracker Contract for Civicvote
;; Enables breaking approved proposals into trackable milestones with phased funding releases

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u201))
(define-constant ERR_PROPOSAL_NOT_APPROVED (err u202))
(define-constant ERR_MILESTONE_NOT_FOUND (err u203))
(define-constant ERR_MILESTONE_ALREADY_EXISTS (err u204))
(define-constant ERR_INVALID_MILESTONE_INDEX (err u205))
(define-constant ERR_MILESTONE_NOT_ACTIVE (err u206))
(define-constant ERR_ALREADY_VOTED_MILESTONE (err u207))
(define-constant ERR_INSUFFICIENT_APPROVAL (err u208))
(define-constant ERR_FUNDS_ALREADY_RELEASED (err u209))
(define-constant ERR_PREVIOUS_MILESTONE_NOT_COMPLETE (err u210))

(define-data-var milestone-counter uint u0)

;; Milestone data structure
(define-map milestones
  { proposal-id: uint, milestone-index: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 300),
    funding-percentage: uint,
    target-completion-block: uint,
    votes-approve: uint,
    votes-reject: uint,
    status: (string-ascii 20),
    funds-released: bool,
    completion-evidence: (optional (string-ascii 200)),
    created-block: uint
  }
)

;; Proposal milestone configuration
(define-map proposal-milestones
  { proposal-id: uint }
  {
    total-milestones: uint,
    completed-milestones: uint,
    proposer: principal,
    total-budget: uint,
    released-funds: uint
  }
)

;; Milestone votes from citizens
(define-map milestone-votes
  { proposal-id: uint, milestone-index: uint, voter: principal }
  { approve: bool, vote-block: uint }
)

;; Progress reports submitted by proposers
(define-map progress-reports
  { proposal-id: uint, milestone-index: uint }
  {
    evidence-url: (string-ascii 200),
    description: (string-ascii 400),
    submitted-block: uint,
    submitted-by: principal
  }
)

;; Create milestone structure for an approved proposal
(define-public (create-milestone-plan 
  (proposal-id uint)
  (total-budget uint)
)
  (let
    (
      (existing-plan (map-get? proposal-milestones { proposal-id: proposal-id }))
    )
    (asserts! (is-none existing-plan) ERR_MILESTONE_ALREADY_EXISTS)
    
    ;; Create milestone plan with basic info
    (map-set proposal-milestones
      { proposal-id: proposal-id }
      {
        total-milestones: u0,
        completed-milestones: u0,
        proposer: tx-sender,
        total-budget: total-budget,
        released-funds: u0
      }
    )
    
    (ok true)
  )
)

;; Add a single milestone to an existing plan
(define-public (add-milestone
  (proposal-id uint)
  (milestone-index uint)
  (title (string-ascii 100))
  (description (string-ascii 300))
  (funding-percentage uint)
  (target-blocks uint)
)
  (let
    (
      (milestone-plan (unwrap! (map-get? proposal-milestones { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (existing-milestone (map-get? milestones { proposal-id: proposal-id, milestone-index: milestone-index }))
    )
    (asserts! (is-eq tx-sender (get proposer milestone-plan)) ERR_NOT_AUTHORIZED)
    (asserts! (is-none existing-milestone) ERR_MILESTONE_ALREADY_EXISTS)
    
    ;; Create the milestone
    (map-set milestones
      { proposal-id: proposal-id, milestone-index: milestone-index }
      {
        title: title,
        description: description,
        funding-percentage: funding-percentage,
        target-completion-block: (+ stacks-block-height target-blocks),
        votes-approve: u0,
        votes-reject: u0,
        status: "pending",
        funds-released: false,
        completion-evidence: none,
        created-block: stacks-block-height
      }
    )
    
    ;; Update milestone count
    (map-set proposal-milestones
      { proposal-id: proposal-id }
      (merge milestone-plan { total-milestones: (+ (get total-milestones milestone-plan) u1) })
    )
    
    (ok true)
  )
)

;; Submit progress report for a milestone
(define-public (submit-progress-report
  (proposal-id uint)
  (milestone-index uint)
  (evidence-url (string-ascii 200))
  (description (string-ascii 400))
)
  (let
    (
      (milestone-plan (unwrap! (map-get? proposal-milestones { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (milestone (unwrap! (map-get? milestones { proposal-id: proposal-id, milestone-index: milestone-index }) ERR_MILESTONE_NOT_FOUND))
    )
    (asserts! (is-eq tx-sender (get proposer milestone-plan)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status milestone) "pending") ERR_MILESTONE_NOT_ACTIVE)
    
    ;; Check if previous milestone is completed (except for first milestone)
    (if (> milestone-index u0)
      (let
        (
          (prev-milestone (unwrap! (map-get? milestones { proposal-id: proposal-id, milestone-index: (- milestone-index u1) }) ERR_MILESTONE_NOT_FOUND))
        )
        (asserts! (is-eq (get status prev-milestone) "completed") ERR_PREVIOUS_MILESTONE_NOT_COMPLETE)
      )
      true
    )
    
    ;; Submit progress report
    (map-set progress-reports
      { proposal-id: proposal-id, milestone-index: milestone-index }
      {
        evidence-url: evidence-url,
        description: description,
        submitted-block: stacks-block-height,
        submitted-by: tx-sender
      }
    )
    
    ;; Update milestone status to under review
    (map-set milestones
      { proposal-id: proposal-id, milestone-index: milestone-index }
      (merge milestone { 
        status: "under-review",
        completion-evidence: (some evidence-url)
      })
    )
    
    (ok true)
  )
)

;; Vote on milestone completion
(define-public (vote-on-milestone 
  (proposal-id uint)
  (milestone-index uint)
  (approve bool)
)
  (let
    (
      (milestone (unwrap! (map-get? milestones { proposal-id: proposal-id, milestone-index: milestone-index }) ERR_MILESTONE_NOT_FOUND))
      (existing-vote (map-get? milestone-votes { proposal-id: proposal-id, milestone-index: milestone-index, voter: tx-sender }))
    )
    (asserts! (is-none existing-vote) ERR_ALREADY_VOTED_MILESTONE)
    (asserts! (is-eq (get status milestone) "under-review") ERR_MILESTONE_NOT_ACTIVE)
    
    ;; Record vote
    (map-set milestone-votes
      { proposal-id: proposal-id, milestone-index: milestone-index, voter: tx-sender }
      { approve: approve, vote-block: stacks-block-height }
    )
    
    ;; Update milestone vote counts
    (if approve
      (map-set milestones
        { proposal-id: proposal-id, milestone-index: milestone-index }
        (merge milestone { votes-approve: (+ (get votes-approve milestone) u1) })
      )
      (map-set milestones
        { proposal-id: proposal-id, milestone-index: milestone-index }
        (merge milestone { votes-reject: (+ (get votes-reject milestone) u1) })
      )
    )
    
    (ok true)
  )
)

;; Finalize milestone and release funds if approved
(define-public (finalize-milestone (proposal-id uint) (milestone-index uint))
  (let
    (
      (milestone (unwrap! (map-get? milestones { proposal-id: proposal-id, milestone-index: milestone-index }) ERR_MILESTONE_NOT_FOUND))
      (milestone-plan (unwrap! (map-get? proposal-milestones { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (is-eq (get status milestone) "under-review") ERR_MILESTONE_NOT_ACTIVE)
    (asserts! (not (get funds-released milestone)) ERR_FUNDS_ALREADY_RELEASED)
    
    ;; Check if milestone is approved (simple majority)
    (if (> (get votes-approve milestone) (get votes-reject milestone))
      (begin
        ;; Mark milestone as completed and release funds
        (map-set milestones
          { proposal-id: proposal-id, milestone-index: milestone-index }
          (merge milestone { 
            status: "completed",
            funds-released: true
          })
        )
        
        ;; Update milestone plan
        (let
          (
            (funding-amount (/ (* (get total-budget milestone-plan) (get funding-percentage milestone)) u100))
          )
          (map-set proposal-milestones
            { proposal-id: proposal-id }
            (merge milestone-plan {
              completed-milestones: (+ (get completed-milestones milestone-plan) u1),
              released-funds: (+ (get released-funds milestone-plan) funding-amount)
            })
          )
        )
        (ok "completed")
      )
      (begin
        ;; Mark milestone as rejected
        (map-set milestones
          { proposal-id: proposal-id, milestone-index: milestone-index }
          (merge milestone { status: "rejected" })
        )
        (ok "rejected")
      )
    )
  )
)

;; Read-only functions
(define-read-only (get-milestone (proposal-id uint) (milestone-index uint))
  (map-get? milestones { proposal-id: proposal-id, milestone-index: milestone-index })
)

(define-read-only (get-milestone-plan (proposal-id uint))
  (map-get? proposal-milestones { proposal-id: proposal-id })
)

(define-read-only (get-progress-report (proposal-id uint) (milestone-index uint))
  (map-get? progress-reports { proposal-id: proposal-id, milestone-index: milestone-index })
)

(define-read-only (get-milestone-vote (proposal-id uint) (milestone-index uint) (voter principal))
  (map-get? milestone-votes { proposal-id: proposal-id, milestone-index: milestone-index, voter: voter })
)

(define-read-only (get-milestone-progress (proposal-id uint))
  (let
    (
      (plan (map-get? proposal-milestones { proposal-id: proposal-id }))
    )
    (if (is-some plan)
      (let
        (
          (plan-data (unwrap-panic plan))
        )
        (some {
          total-milestones: (get total-milestones plan-data),
          completed-milestones: (get completed-milestones plan-data),
          progress-percentage: (/ (* (get completed-milestones plan-data) u100) (get total-milestones plan-data)),
          released-funds: (get released-funds plan-data),
          total-budget: (get total-budget plan-data)
        })
      )
      none
    )
  )
)
