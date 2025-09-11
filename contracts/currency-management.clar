;; Currency Management Contract
;; Manages decentralized currency issuance, supply control, and monetary policy

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u401))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_INSUFFICIENT_BALANCE (err u402))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u404))
(define-constant ERR_PROPOSAL_EXPIRED (err u405))
(define-constant ERR_ALREADY_VOTED (err u409))
(define-constant ERR_INSUFFICIENT_STAKE (err u406))
(define-constant ERR_RESERVE_SHORTAGE (err u407))
(define-constant ERR_MINTING_PAUSED (err u408))

;; Governance constants
(define-constant MIN_STAKE_FOR_PROPOSAL u1000000) ;; 1M micro-tokens
(define-constant PROPOSAL_DURATION u1008) ;; ~1 week in blocks
(define-constant QUORUM_THRESHOLD u30) ;; 30% participation required
(define-constant MAJORITY_THRESHOLD u60) ;; 60% approval required

;; Monetary policy constants
(define-constant MAX_MINT_RATE u5) ;; 5% max inflation per period
(define-constant MIN_RESERVE_RATIO u20) ;; 20% minimum reserve backing
(define-constant STABILITY_FEE_RATE u2) ;; 2% annual stability fee

;; Data Variables
(define-data-var total-supply uint u0)
(define-data-var next-proposal-id uint u1)
(define-data-var governance-token-supply uint u100000000) ;; 100M governance tokens
(define-data-var reserve-balance uint u0)
(define-data-var minting-paused bool false)
(define-data-var base-interest-rate uint u5) ;; 5% base rate

;; Token definitions
(define-fungible-token decentralized-currency)
(define-fungible-token governance-token)

;; Data Maps
(define-map user-balances
  { user: principal }
  {
    currency-balance: uint,
    governance-balance: uint,
    staked-amount: uint,
    last-stake-block: uint,
    voting-power: uint
  }
)

(define-map governance-proposals
  { proposal-id: uint }
  {
    proposer: principal,
    proposal-type: (string-ascii 30),
    title: (string-utf8 150),
    description: (string-utf8 800),
    target-value: uint,
    current-value: uint,
    votes-for: uint,
    votes-against: uint,
    total-votes: uint,
    start-block: uint,
    end-block: uint,
    executed: bool,
    min-participation: uint
  }
)

(define-map proposal-votes
  { proposal-id: uint, voter: principal }
  {
    vote: bool, ;; true = for, false = against
    voting-power: uint,
    timestamp: uint
  }
)

(define-map monetary-policy
  { policy-type: (string-ascii 30) }
  {
    current-rate: uint,
    target-rate: uint,
    adjustment-factor: uint,
    last-updated: uint,
    update-frequency: uint
  }
)

(define-map collateral-assets
  { asset-id: uint }
  {
    asset-type: (string-ascii 50),
    total-locked: uint,
    liquidation-ratio: uint,
    stability-fee: uint,
    is-active: bool
  }
)

(define-map user-collateral
  { user: principal, asset-id: uint }
  {
    collateral-amount: uint,
    currency-minted: uint,
    liquidation-price: uint,
    last-fee-payment: uint
  }
)

(define-map oracle-feeds
  { feed-id: (string-ascii 20) }
  {
    price: uint,
    last-updated: uint,
    update-frequency: uint,
    oracle-address: principal,
    is-active: bool
  }
)

;; Private Functions
(define-private (calculate-voting-power (stake-amount uint) (stake-duration uint))
  (let 
    (
      (time-multiplier (if (> stake-duration u4320) ;; ~30 days
                        (if (> stake-duration u2160) u15 u12) ;; ~15 days = 1.5x, else 1.2x
                        u10)) ;; base 1.0x
    )
    (/ (* stake-amount time-multiplier) u10)
  )
)

(define-private (is-proposal-active (proposal-data {proposer: principal, proposal-type: (string-ascii 30), title: (string-utf8 150), description: (string-utf8 800), target-value: uint, current-value: uint, votes-for: uint, votes-against: uint, total-votes: uint, start-block: uint, end-block: uint, executed: bool, min-participation: uint}))
  (and 
    (>= block-height (get start-block proposal-data))
    (<= block-height (get end-block proposal-data))
    (not (get executed proposal-data))
  )
)

(define-private (calculate-quorum (proposal-data {proposer: principal, proposal-type: (string-ascii 30), title: (string-utf8 150), description: (string-utf8 800), target-value: uint, current-value: uint, votes-for: uint, votes-against: uint, total-votes: uint, start-block: uint, end-block: uint, executed: bool, min-participation: uint}))
  (let 
    (
      (participation-rate (/ (* (get total-votes proposal-data) u100) (var-get governance-token-supply)))
    )
    (>= participation-rate (get min-participation proposal-data))
  )
)

(define-private (update-monetary-policy (policy-type (string-ascii 30)) (new-rate uint))
  (let 
    (
      (current-policy (default-to 
        { current-rate: u5, target-rate: u5, adjustment-factor: u10, last-updated: u0, update-frequency: u144 }
        (map-get? monetary-policy { policy-type: policy-type })
      ))
    )
    (map-set monetary-policy { policy-type: policy-type }
      (merge current-policy
        {
          target-rate: new-rate,
          last-updated: block-height
        }
      )
    )
    (ok true)
  )
)

;; Public Functions

;; Initialize governance token distribution
(define-public (initialize-governance (recipients (list 100 principal)) (amounts (list 100 uint)))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (len recipients) (len amounts)) ERR_INVALID_INPUT)
    
    ;; Distribute governance tokens (simplified implementation)
    (try! (ft-mint? governance-token (fold + amounts u0) CONTRACT_OWNER))
    (ok true)
  )
)

;; Stake governance tokens
(define-public (stake-governance-tokens (amount uint))
  (let 
    (
      (user-data (default-to 
        { currency-balance: u0, governance-balance: u0, staked-amount: u0, last-stake-block: u0, voting-power: u0 }
        (map-get? user-balances { user: tx-sender })
      ))
      (current-balance (ft-get-balance governance-token tx-sender))
    )
    (asserts! (>= current-balance amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (> amount u0) ERR_INVALID_INPUT)
    
    ;; Transfer tokens to contract for staking
    (try! (ft-transfer? governance-token amount tx-sender (as-contract tx-sender)))
    
    ;; Update user staking data
    (let 
      (
        (new-stake (+ (get staked-amount user-data) amount))
        (stake-duration (if (> (get last-stake-block user-data) u0)
                         (- block-height (get last-stake-block user-data))
                         u0))
        (new-voting-power (calculate-voting-power new-stake stake-duration))
      )
      (map-set user-balances { user: tx-sender }
        (merge user-data
          {
            staked-amount: new-stake,
            last-stake-block: block-height,
            voting-power: new-voting-power
          }
        )
      )
    )
    (ok true)
  )
)

;; Create governance proposal
(define-public (create-proposal
  (proposal-type (string-ascii 30))
  (title (string-utf8 150))
  (description (string-utf8 800))
  (target-value uint)
)
  (let 
    (
      (proposal-id (var-get next-proposal-id))
      (user-data (unwrap! (map-get? user-balances { user: tx-sender }) ERR_INSUFFICIENT_STAKE))
    )
    (asserts! (>= (get staked-amount user-data) MIN_STAKE_FOR_PROPOSAL) ERR_INSUFFICIENT_STAKE)
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)
    
    (map-set governance-proposals { proposal-id: proposal-id }
      {
        proposer: tx-sender,
        proposal-type: proposal-type,
        title: title,
        description: description,
        target-value: target-value,
        current-value: u0,
        votes-for: u0,
        votes-against: u0,
        total-votes: u0,
        start-block: block-height,
        end-block: (+ block-height PROPOSAL_DURATION),
        executed: false,
        min-participation: QUORUM_THRESHOLD
      }
    )
    
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Vote on governance proposal
(define-public (vote-on-proposal (proposal-id uint) (vote bool))
  (let 
    (
      (proposal-data (unwrap! (map-get? governance-proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
      (user-data (unwrap! (map-get? user-balances { user: tx-sender }) ERR_INSUFFICIENT_STAKE))
      (voting-power (get voting-power user-data))
    )
    (asserts! (is-proposal-active proposal-data) ERR_PROPOSAL_EXPIRED)
    (asserts! (> voting-power u0) ERR_INSUFFICIENT_STAKE)
    (asserts! (is-none (map-get? proposal-votes { proposal-id: proposal-id, voter: tx-sender })) ERR_ALREADY_VOTED)
    
    ;; Record vote
    (map-set proposal-votes { proposal-id: proposal-id, voter: tx-sender }
      {
        vote: vote,
        voting-power: voting-power,
        timestamp: block-height
      }
    )
    
    ;; Update proposal vote counts
    (map-set governance-proposals { proposal-id: proposal-id }
      (merge proposal-data
        {
          votes-for: (if vote (+ (get votes-for proposal-data) voting-power) (get votes-for proposal-data)),
          votes-against: (if (not vote) (+ (get votes-against proposal-data) voting-power) (get votes-against proposal-data)),
          total-votes: (+ (get total-votes proposal-data) voting-power)
        }
      )
    )
    (ok true)
  )
)

;; Execute approved proposal
(define-public (execute-proposal (proposal-id uint))
  (let 
    (
      (proposal-data (unwrap! (map-get? governance-proposals { proposal-id: proposal-id }) ERR_PROPOSAL_NOT_FOUND))
    )
    (asserts! (> block-height (get end-block proposal-data)) ERR_PROPOSAL_EXPIRED)
    (asserts! (not (get executed proposal-data)) ERR_INVALID_INPUT)
    (asserts! (calculate-quorum proposal-data) ERR_INVALID_INPUT)
    
    ;; Check if proposal passed
    (let 
      (
        (approval-rate (/ (* (get votes-for proposal-data) u100) (get total-votes proposal-data)))
      )
      (asserts! (>= approval-rate MAJORITY_THRESHOLD) ERR_INVALID_INPUT)
      
      ;; Execute based on proposal type
      (if (is-eq (get proposal-type proposal-data) "interest-rate")
        (begin
          (unwrap-panic (update-monetary-policy "base-rate" (get target-value proposal-data)))
          true
        )
        (if (is-eq (get proposal-type proposal-data) "mint-rate")
          (begin
            (var-set base-interest-rate (get target-value proposal-data))
            true
          )
          true
        )
      )
      
      ;; Mark as executed
      (map-set governance-proposals { proposal-id: proposal-id }
        (merge proposal-data { executed: true })
      )
    )
    (ok true)
  )
)

;; Mint currency against collateral
(define-public (mint-currency (asset-id uint) (collateral-amount uint) (currency-amount uint))
  (let 
    (
      (asset-data (unwrap! (map-get? collateral-assets { asset-id: asset-id }) ERR_INVALID_INPUT))
      (user-collateral-data (default-to 
        { collateral-amount: u0, currency-minted: u0, liquidation-price: u0, last-fee-payment: u0 }
        (map-get? user-collateral { user: tx-sender, asset-id: asset-id })
      ))
    )
    (asserts! (not (var-get minting-paused)) ERR_MINTING_PAUSED)
    (asserts! (get is-active asset-data) ERR_INVALID_INPUT)
    (asserts! (> collateral-amount u0) ERR_INVALID_INPUT)
    
    ;; Check collateralization ratio (simplified)
    (let 
      (
        (total-collateral (+ (get collateral-amount user-collateral-data) collateral-amount))
        (total-debt (+ (get currency-minted user-collateral-data) currency-amount))
        (collateral-ratio (/ (* total-collateral u100) total-debt))
      )
      (asserts! (>= collateral-ratio (get liquidation-ratio asset-data)) ERR_INSUFFICIENT_BALANCE)
      
      ;; Update user collateral position
      (map-set user-collateral { user: tx-sender, asset-id: asset-id }
        (merge user-collateral-data
          {
            collateral-amount: total-collateral,
            currency-minted: total-debt,
            last-fee-payment: block-height
          }
        )
      )
      
      ;; Mint currency tokens
      (try! (ft-mint? decentralized-currency currency-amount tx-sender))
      (var-set total-supply (+ (var-get total-supply) currency-amount))
    )
    (ok true)
  )
)

;; Burn currency to repay debt
(define-public (burn-currency (asset-id uint) (currency-amount uint))
  (let 
    (
      (user-collateral-data (unwrap! (map-get? user-collateral { user: tx-sender, asset-id: asset-id }) ERR_INVALID_INPUT))
      (current-balance (ft-get-balance decentralized-currency tx-sender))
    )
    (asserts! (>= current-balance currency-amount) ERR_INSUFFICIENT_BALANCE)
    (asserts! (>= (get currency-minted user-collateral-data) currency-amount) ERR_INVALID_INPUT)
    
    ;; Burn currency tokens
    (try! (ft-burn? decentralized-currency currency-amount tx-sender))
    (var-set total-supply (- (var-get total-supply) currency-amount))
    
    ;; Update user debt position
    (map-set user-collateral { user: tx-sender, asset-id: asset-id }
      (merge user-collateral-data
        {
          currency-minted: (- (get currency-minted user-collateral-data) currency-amount)
        }
      )
    )
    (ok true)
  )
)

;; Emergency pause minting
(define-public (toggle-minting-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set minting-paused (not (var-get minting-paused)))
    (ok (var-get minting-paused))
  )
)

;; Read-only Functions

;; Get user balance info
(define-read-only (get-user-balance (user principal))
  (map-get? user-balances { user: user })
)

;; Get proposal info
(define-read-only (get-proposal (proposal-id uint))
  (map-get? governance-proposals { proposal-id: proposal-id })
)

;; Get vote info
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? proposal-votes { proposal-id: proposal-id, voter: voter })
)

;; Get monetary policy
(define-read-only (get-monetary-policy (policy-type (string-ascii 30)))
  (map-get? monetary-policy { policy-type: policy-type })
)

;; Get collateral info
(define-read-only (get-user-collateral (user principal) (asset-id uint))
  (map-get? user-collateral { user: user, asset-id: asset-id })
)

;; Get total supply
(define-read-only (get-total-supply)
  (var-get total-supply)
)

;; Get governance token supply
(define-read-only (get-governance-token-supply)
  (var-get governance-token-supply)
)

;; Check if minting is paused
(define-read-only (is-minting-paused)
  (var-get minting-paused)
)

;; Get next proposal ID
(define-read-only (get-next-proposal-id)
  (var-get next-proposal-id)
)

