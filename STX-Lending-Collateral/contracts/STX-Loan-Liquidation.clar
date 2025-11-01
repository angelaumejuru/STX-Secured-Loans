;; STX Collateralized Lending Protocol Smart Contract
;; 
;; A decentralized peer-to-peer lending platform that enables users to borrow stablecoins
;; by depositing STX tokens as collateral. The protocol ensures system stability through
;; over-collateralization requirements, maintains real-time price tracking via oracle feeds,
;; and implements automated liquidation for under-collateralized positions. Borrowers retain
;; ownership of their collateral while accessing liquidity, and the system includes robust
;; governance mechanisms for parameter adjustments and comprehensive position monitoring.

;; Transaction failure error codes
(define-constant ERR-UNAUTHORIZED-ACCESS u1)
(define-constant ERR-INSUFFICIENT-COLLATERAL-BALANCE u2)
(define-constant ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY u3)
(define-constant ERR-INADEQUATE-COLLATERAL-RATIO u4)
(define-constant ERR-BORROWER-ACCOUNT-NOT-FOUND u5)
(define-constant ERR-BORROWER-ACCOUNT-ALREADY-EXISTS u6)
(define-constant ERR-INVALID-TRANSACTION-AMOUNT u7)
(define-constant ERR-LIQUIDATION-CONDITIONS-NOT-MET u8)
(define-constant ERR-PROTOCOL-FEE-EXCEEDS-MAXIMUM u9)
(define-constant ERR-ZERO-AMOUNT-NOT-ALLOWED u10)

;; System-wide collateralization and risk parameters
(define-constant minimum-collateral-ratio u150)
(define-constant liquidation-threshold-ratio u130)
(define-constant maximum-uint-value u340282366920938463463374607431768211455)
(define-constant maximum-fee-percentage u10)
(define-constant initial-protocol-fee u1)

;; Administrative and system state variables
(define-data-var contract-administrator principal tx-sender)
(define-data-var aggregate-collateral-locked uint u0)
(define-data-var aggregate-debt-outstanding uint u0)
(define-data-var active-borrower-count uint u0)
(define-data-var current-protocol-fee-rate uint initial-protocol-fee)

;; Storage map for individual borrower lending positions
(define-map borrower-positions
  { borrower-address: principal }
  {
    deposited-collateral: uint,
    outstanding-debt: uint,
    position-last-modified: uint
  }
)

;; Oracle price feed storage for asset valuations
(define-map asset-price-oracle
  { asset-symbol: (string-ascii 32) }
  { price-in-usd-cents: uint }
)

;; Retrieves the complete lending position for a specific borrower address
(define-read-only (fetch-borrower-position (borrower-address principal))
  (map-get? borrower-positions { borrower-address: borrower-address })
)

;; Returns the current market price of STX in USD cents from the oracle
(define-read-only (fetch-stx-market-price)
  (default-to u100 
    (get price-in-usd-cents 
      (map-get? asset-price-oracle { asset-symbol: "STX" })))
)

;; Computes the collateralization ratio as a percentage for a borrower's position
(define-read-only (compute-position-collateral-ratio (borrower-address principal))
  (let (
    (borrower-position (fetch-borrower-position borrower-address))
  )
  (match borrower-position
    position-data
    (let (
      (total-collateral-value (* (get deposited-collateral position-data) (fetch-stx-market-price)))
      (total-debt-value (get outstanding-debt position-data))
    )
    (if (is-eq total-debt-value u0)
      u0
      (/ (* total-collateral-value u100) total-debt-value)))
    u0
  ))
)

;; Calculates the maximum borrowing capacity based on deposited collateral
(define-read-only (compute-maximum-borrowing-capacity (borrower-address principal))
  (let (
    (borrower-position (fetch-borrower-position borrower-address))
  )
  (match borrower-position
    position-data
    (let (
      (total-collateral-value (* (get deposited-collateral position-data) (fetch-stx-market-price)))
    )
    (/ (* total-collateral-value u100) minimum-collateral-ratio))
    u0
  ))
)

;; Evaluates whether a borrower's position meets liquidation criteria
(define-read-only (check-position-liquidation-eligibility (borrower-address principal))
  (let (
    (collateral-ratio (compute-position-collateral-ratio borrower-address))
  )
  (and 
    (> collateral-ratio u0)
    (< collateral-ratio liquidation-threshold-ratio)
  ))
)

;; Calculates the health factor representing distance from liquidation threshold
(define-read-only (compute-position-health-factor (borrower-address principal))
  (let (
    (collateral-ratio (compute-position-collateral-ratio borrower-address))
  )
  (if (is-eq collateral-ratio u0)
    u0
    (/ (* collateral-ratio u100) liquidation-threshold-ratio)
  ))
)

;; Creates a new lending position for the transaction sender
(define-public (initialize-borrower-account)
  (let (
    (new-borrower-address tx-sender)
  )
  (asserts! (is-none (fetch-borrower-position new-borrower-address)) 
            (err ERR-BORROWER-ACCOUNT-ALREADY-EXISTS))
  
  (map-set borrower-positions
    { borrower-address: new-borrower-address }
    {
      deposited-collateral: u0,
      outstanding-debt: u0,
      position-last-modified: block-height
    }
  )
  
  (var-set active-borrower-count 
           (+ (var-get active-borrower-count) u1))
  (ok true))
)

;; Deposits STX tokens as collateral into the sender's lending position
(define-public (deposit-collateral (deposit-amount uint))
  (let (
    (depositor-address tx-sender)
    (current-position (unwrap! (fetch-borrower-position depositor-address) 
                               (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (current-collateral-balance (get deposited-collateral current-position))
  )
  (asserts! (> deposit-amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  (asserts! (<= (+ current-collateral-balance deposit-amount) maximum-uint-value) 
            (err ERR-INVALID-TRANSACTION-AMOUNT))
  (asserts! (<= (+ (var-get aggregate-collateral-locked) deposit-amount) maximum-uint-value) 
            (err ERR-INVALID-TRANSACTION-AMOUNT))
  
  (try! (stx-transfer? deposit-amount depositor-address (as-contract tx-sender)))
  
  (map-set borrower-positions
    { borrower-address: depositor-address }
    {
      deposited-collateral: (+ current-collateral-balance deposit-amount),
      outstanding-debt: (get outstanding-debt current-position),
      position-last-modified: block-height
    }
  )
  
  (var-set aggregate-collateral-locked 
           (+ (var-get aggregate-collateral-locked) deposit-amount))
  (ok true))
)

;; Withdraws collateral while ensuring minimum collateralization requirements are met
(define-public (withdraw-collateral (withdrawal-amount uint))
  (let (
    (withdrawer-address tx-sender)
    (current-position (unwrap! (fetch-borrower-position withdrawer-address) 
                               (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (current-collateral-balance (get deposited-collateral current-position))
    (current-debt-balance (get outstanding-debt current-position))
  )
    (asserts! (> withdrawal-amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
    (asserts! (<= withdrawal-amount current-collateral-balance) 
              (err ERR-INSUFFICIENT-COLLATERAL-BALANCE))
    
    (let (
      (remaining-collateral (- current-collateral-balance withdrawal-amount))
      (remaining-collateral-value (* remaining-collateral (fetch-stx-market-price)))
      (updated-collateral-ratio (if (is-eq current-debt-balance u0)
                                    u0
                                    (/ (* remaining-collateral-value u100) current-debt-balance)))
    )
      (asserts! (or (is-eq current-debt-balance u0) 
                    (>= updated-collateral-ratio minimum-collateral-ratio)) 
                (err ERR-INADEQUATE-COLLATERAL-RATIO))
      
      (try! (as-contract (stx-transfer? withdrawal-amount 
                                       (as-contract tx-sender) 
                                       withdrawer-address)))
      
      (map-set borrower-positions
        { borrower-address: withdrawer-address }
        {
          deposited-collateral: remaining-collateral,
          outstanding-debt: current-debt-balance,
          position-last-modified: block-height
        }
      )
      
      (var-set aggregate-collateral-locked 
               (- (var-get aggregate-collateral-locked) withdrawal-amount))
      (ok true)
    ))
)

;; Issues a new loan to the borrower secured by their deposited collateral
(define-public (execute-borrow-transaction (requested-loan-amount uint))
  (let (
    (borrower-address tx-sender)
    (current-position (unwrap! (fetch-borrower-position borrower-address) 
                               (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (current-collateral-balance (get deposited-collateral current-position))
    (current-debt-balance (get outstanding-debt current-position))
  )
  (asserts! (> requested-loan-amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  (asserts! (<= (+ current-debt-balance requested-loan-amount) maximum-uint-value) 
            (err ERR-INVALID-TRANSACTION-AMOUNT))
  
  (let (
    (total-collateral-value (* current-collateral-balance (fetch-stx-market-price)))
    (maximum-borrowable-amount (/ (* total-collateral-value u100) minimum-collateral-ratio))
    (projected-total-debt (+ current-debt-balance requested-loan-amount))
  )
    (asserts! (<= projected-total-debt maximum-borrowable-amount) 
              (err ERR-INADEQUATE-COLLATERAL-RATIO))
    
    (asserts! (<= requested-loan-amount (stx-get-balance (as-contract tx-sender))) 
              (err ERR-INSUFFICIENT-PROTOCOL-LIQUIDITY))
    
    (try! (as-contract (stx-transfer? requested-loan-amount 
                                     (as-contract tx-sender) 
                                     borrower-address)))
    
    (map-set borrower-positions
      { borrower-address: borrower-address }
      {
        deposited-collateral: current-collateral-balance,
        outstanding-debt: projected-total-debt,
        position-last-modified: block-height
      }
    )
    
    (var-set aggregate-debt-outstanding 
             (+ (var-get aggregate-debt-outstanding) requested-loan-amount))
    (ok true)
  ))
)

;; Processes loan repayment with automatic protocol fee deduction
(define-public (execute-repayment-transaction (repayment-amount uint))
  (let (
    (borrower-address tx-sender)
    (current-position (unwrap! (fetch-borrower-position borrower-address) 
                               (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (current-debt-balance (get outstanding-debt current-position))
  )
  (asserts! (> repayment-amount u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
  
  (let (
    (effective-repayment-amount (if (> repayment-amount current-debt-balance) 
                              current-debt-balance 
                              repayment-amount))
    (calculated-fee-amount (/ (* effective-repayment-amount (var-get current-protocol-fee-rate)) u100))
    (net-principal-reduction (- effective-repayment-amount calculated-fee-amount))
  )
    (try! (stx-transfer? effective-repayment-amount borrower-address (as-contract tx-sender)))
    
    (map-set borrower-positions
      { borrower-address: borrower-address }
      {
        deposited-collateral: (get deposited-collateral current-position),
        outstanding-debt: (- current-debt-balance net-principal-reduction),
        position-last-modified: block-height
      }
    )
    
    (var-set aggregate-debt-outstanding 
             (- (var-get aggregate-debt-outstanding) net-principal-reduction))
    (ok true)
  ))
)

;; Executes liquidation of an under-collateralized position by repaying debt and seizing collateral
(define-public (execute-position-liquidation (target-borrower-address principal))
  (let (
    (liquidator-address tx-sender)
  )
  (asserts! (check-position-liquidation-eligibility target-borrower-address) 
            (err ERR-LIQUIDATION-CONDITIONS-NOT-MET))
  
  (let (
    (target-position (unwrap! (fetch-borrower-position target-borrower-address) 
                             (err ERR-BORROWER-ACCOUNT-NOT-FOUND)))
    (collateral-to-seize (get deposited-collateral target-position))
    (debt-to-cover (get outstanding-debt target-position))
  )
    (asserts! (> collateral-to-seize u0) (err ERR-INVALID-TRANSACTION-AMOUNT))
    (asserts! (> debt-to-cover u0) (err ERR-INVALID-TRANSACTION-AMOUNT))
    
    (let (
      (total-collateral-value (* collateral-to-seize (fetch-stx-market-price)))
      (verified-collateral-ratio (/ (* total-collateral-value u100) debt-to-cover))
    )
      (asserts! (< verified-collateral-ratio liquidation-threshold-ratio) 
                (err ERR-LIQUIDATION-CONDITIONS-NOT-MET))
      
      (try! (stx-transfer? debt-to-cover liquidator-address (as-contract tx-sender)))
      
      (try! (as-contract (stx-transfer? collateral-to-seize 
                                       (as-contract tx-sender) 
                                       liquidator-address)))
      
      (map-set borrower-positions
        { borrower-address: target-borrower-address }
        {
          deposited-collateral: u0,
          outstanding-debt: u0,
          position-last-modified: block-height
        }
      )
      
      (var-set aggregate-collateral-locked 
               (- (var-get aggregate-collateral-locked) collateral-to-seize))
      (var-set aggregate-debt-outstanding 
               (- (var-get aggregate-debt-outstanding) debt-to-cover))
      (ok true)
    )))
)

;; Updates the oracle price feed for a specified asset ticker symbol
(define-public (update-asset-price-feed (asset-symbol (string-ascii 32)) (updated-price uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-administrator)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    (asserts! (> updated-price u0) (err ERR-ZERO-AMOUNT-NOT-ALLOWED))
    (asserts! (> (len asset-symbol) u0) (err ERR-INVALID-TRANSACTION-AMOUNT))
    
    (map-set asset-price-oracle 
      { asset-symbol: asset-symbol } 
      { price-in-usd-cents: updated-price }
    )
    (ok true)
  )
)

;; Adjusts the protocol fee rate applied to all loan repayments
(define-public (modify-protocol-fee-rate (updated-fee-rate uint))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-administrator)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    (asserts! (<= updated-fee-rate maximum-fee-percentage) 
              (err ERR-PROTOCOL-FEE-EXCEEDS-MAXIMUM))
    
    (var-set current-protocol-fee-rate updated-fee-rate)
    (ok true))
)

;; Transfers administrative privileges to a new principal address
(define-public (transfer-administrative-control (new-administrator-address principal))
  (begin
    (asserts! (is-eq tx-sender (var-get contract-administrator)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    (asserts! (not (is-eq new-administrator-address 'SP000000000000000000002Q6VF78)) 
              (err ERR-UNAUTHORIZED-ACCESS))
    
    (var-set contract-administrator new-administrator-address)
    (ok true))
)

;; Retrieves comprehensive statistics and metrics for the entire protocol
(define-read-only (fetch-protocol-statistics)
  {
    total-collateral: (var-get aggregate-collateral-locked),
    total-debt: (var-get aggregate-debt-outstanding),
    active-borrowers: (var-get active-borrower-count),
    fee-rate: (var-get current-protocol-fee-rate),
    admin: (var-get contract-administrator),
    utilization-rate: (compute-protocol-utilization-rate),
    stx-price: (fetch-stx-market-price)
  }
)

;; Calculates the percentage of total collateral value currently borrowed against
(define-read-only (compute-protocol-utilization-rate)
  (let (
    (total-collateral-value (* (var-get aggregate-collateral-locked) (fetch-stx-market-price)))
    (total-debt-value (var-get aggregate-debt-outstanding))
  )
  (if (is-eq total-collateral-value u0)
    u0
    (/ (* total-debt-value u100) total-collateral-value)
  ))
)

;; Provides comprehensive details and risk metrics for a borrower's lending position
(define-read-only (fetch-comprehensive-position-details (borrower-address principal))
  (let (
    (borrower-position (fetch-borrower-position borrower-address))
  )
  (match borrower-position
    position-data
    {
      collateral: (get deposited-collateral position-data),
      debt: (get outstanding-debt position-data),
      last-activity: (get position-last-modified position-data),
      health-factor: (compute-position-health-factor borrower-address),
      collateral-ratio: (compute-position-collateral-ratio borrower-address),
      max-borrow: (compute-maximum-borrowing-capacity borrower-address),
      liquidatable: (check-position-liquidation-eligibility borrower-address)
    }
    {
      collateral: u0,
      debt: u0,
      last-activity: u0,
      health-factor: u0,
      collateral-ratio: u0,
      max-borrow: u0,
      liquidatable: false
    }
  ))
)