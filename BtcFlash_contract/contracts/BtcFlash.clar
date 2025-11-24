;; title: BtcFlash
;; version: 1.0.0
;; summary: A specialized AMM liquidity pool for trustless, zero-collateral sBTC flash loans
;; description: Enables atomic flash loans with automatic fee collection and liquidity management

;; traits
(define-trait flash-loan-callback
  (
    (execute-flash-loan (uint principal) (response bool uint))
  )
)

;; token definitions
;; Assuming sBTC is a SIP-010 fungible token

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-insufficient-liquidity (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-flash-loan-not-repaid (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-pool-paused (err u105))
(define-constant err-invalid-fee (err u106))
(define-constant err-slippage-exceeded (err u107))
(define-constant err-reentrancy (err u108))

;; Fee is 0.09% (9 basis points) - represented as 9/10000
(define-constant flash-loan-fee-numerator u9)
(define-constant flash-loan-fee-denominator u10000)

;; Minimum fee to prevent division by zero issues
(define-constant min-loan-amount u1000)

;; data vars
(define-data-var pool-paused bool false)
(define-data-var total-liquidity uint u0)
(define-data-var total-fees-collected uint u0)
(define-data-var flash-loan-in-progress bool false)

;; data maps
(define-map liquidity-providers
  principal
  {
    amount: uint,
    shares: uint,
    last-deposit-block: uint
  }
)

(define-map authorized-flash-borrowers principal bool)

;; Flash loan record for tracking
(define-map flash-loan-records
  uint
  {
    borrower: principal,
    amount: uint,
    fee: uint,
    block-height: uint,
    repaid: bool
  }
)

(define-data-var loan-counter uint u0)

;; public functions

;; Add liquidity to the pool
;; Returns the number of shares minted
(define-public (add-liquidity (amount uint))
  (let
    (
      (sender tx-sender)
      (current-liquidity (var-get total-liquidity))
      (provider-data (default-to
        {amount: u0, shares: u0, last-deposit-block: u0}
        (map-get? liquidity-providers sender)))
      (shares-to-mint (if (is-eq current-liquidity u0)
        amount
        (/ (* amount current-liquidity) current-liquidity)))
    )
    (asserts! (> amount u0) err-invalid-amount)
    (asserts! (not (var-get pool-paused)) err-pool-paused)

    ;; Update provider data
    (map-set liquidity-providers sender
      {
        amount: (+ (get amount provider-data) amount),
        shares: (+ (get shares provider-data) shares-to-mint),
        last-deposit-block: stacks-block-height
      })

    ;; Update total liquidity
    (var-set total-liquidity (+ current-liquidity amount))

    (ok shares-to-mint)
  )
)

;; Remove liquidity from the pool
;; Returns the amount of sBTC withdrawn
(define-public (remove-liquidity (shares uint))
  (let
    (
      (sender tx-sender)
      (current-liquidity (var-get total-liquidity))
      (provider-data (unwrap! (map-get? liquidity-providers sender) err-unauthorized))
      (provider-shares (get shares provider-data))
      (amount-to-withdraw (/ (* shares current-liquidity) current-liquidity))
    )
    (asserts! (> shares u0) err-invalid-amount)
    (asserts! (<= shares provider-shares) err-insufficient-liquidity)
    (asserts! (not (var-get pool-paused)) err-pool-paused)
    (asserts! (not (var-get flash-loan-in-progress)) err-reentrancy)

    ;; Update provider data
    (if (is-eq shares provider-shares)
      ;; Remove provider completely if withdrawing all shares
      (map-delete liquidity-providers sender)
      ;; Otherwise update with remaining shares
      (map-set liquidity-providers sender
        {
          amount: (- (get amount provider-data) amount-to-withdraw),
          shares: (- provider-shares shares),
          last-deposit-block: (get last-deposit-block provider-data)
        })
    )

    ;; Update total liquidity
    (var-set total-liquidity (- current-liquidity amount-to-withdraw))

    (ok amount-to-withdraw)
  )
)

;; Execute a flash loan
;; The borrower must implement the flash-loan-callback trait
;; The loan must be repaid within the same transaction
(define-public (flash-loan (amount uint) (borrower <flash-loan-callback>))
  (let
    (
      (sender tx-sender)
      (current-liquidity (var-get total-liquidity))
      (fee (calculate-flash-loan-fee amount))
      (amount-to-repay (+ amount fee))
      (loan-id (var-get loan-counter))
      (initial-balance current-liquidity)
    )
    (asserts! (>= amount min-loan-amount) err-invalid-amount)
    (asserts! (<= amount current-liquidity) err-insufficient-liquidity)
    (asserts! (not (var-get pool-paused)) err-pool-paused)
    (asserts! (not (var-get flash-loan-in-progress)) err-reentrancy)

    ;; Set reentrancy guard
    (var-set flash-loan-in-progress true)

    ;; Record the flash loan
    (map-set flash-loan-records loan-id
      {
        borrower: sender,
        amount: amount,
        fee: fee,
        block-height: stacks-block-height,
        repaid: false
      })

    ;; Increment loan counter
    (var-set loan-counter (+ loan-id u1))

    ;; Temporarily reduce liquidity
    (var-set total-liquidity (- current-liquidity amount))

    ;; Execute the borrower's callback
    (match (contract-call? borrower execute-flash-loan amount (as-contract tx-sender))
      success (begin
        ;; Verify repayment: check that liquidity increased by at least amount + fee
        (asserts! (>= (var-get total-liquidity) (+ initial-balance fee)) err-flash-loan-not-repaid)

        ;; Update fee counter
        (var-set total-fees-collected (+ (var-get total-fees-collected) fee))

        ;; Mark loan as repaid
        (map-set flash-loan-records loan-id
          (merge (unwrap-panic (map-get? flash-loan-records loan-id))
            {repaid: true}))

        ;; Clear reentrancy guard
        (var-set flash-loan-in-progress false)

        (ok {loan-id: loan-id, amount: amount, fee: fee})
      )
      error (begin
        ;; Restore liquidity on failure
        (var-set total-liquidity initial-balance)
        (var-set flash-loan-in-progress false)
        (err error)
      )
    )
  )
)

;; Repay flash loan (called by borrower contract)
(define-public (repay-flash-loan (amount uint))
  (let
    (
      (current-liquidity (var-get total-liquidity))
    )
    (asserts! (var-get flash-loan-in-progress) err-unauthorized)

    ;; Add the repaid amount back to liquidity
    (var-set total-liquidity (+ current-liquidity amount))

    (ok true)
  )
)

;; Authorize a borrower for flash loans
(define-public (authorize-borrower (borrower principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-flash-borrowers borrower true))
  )
)

;; Revoke borrower authorization
(define-public (revoke-borrower (borrower principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-flash-borrowers borrower))
  )
)

;; Pause the pool (emergency use)
(define-public (pause-pool)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (var-get pool-paused)) err-pool-paused)
    (var-set pool-paused true)
    (ok true)
  )
)

;; Unpause the pool
(define-public (unpause-pool)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (var-get pool-paused) err-pool-paused)
    (var-set pool-paused false)
    (ok true)
  )
)

;; read only functions

;; Get pool information
(define-read-only (get-pool-info)
  (ok {
    total-liquidity: (var-get total-liquidity),
    total-fees-collected: (var-get total-fees-collected),
    is-paused: (var-get pool-paused),
    flash-loan-in-progress: (var-get flash-loan-in-progress),
    loan-counter: (var-get loan-counter)
  })
)

;; Get liquidity provider information
(define-read-only (get-provider-info (provider principal))
  (ok (map-get? liquidity-providers provider))
)

;; Get flash loan record
(define-read-only (get-flash-loan-record (loan-id uint))
  (ok (map-get? flash-loan-records loan-id))
)

;; Check if borrower is authorized
(define-read-only (is-authorized-borrower (borrower principal))
  (ok (default-to false (map-get? authorized-flash-borrowers borrower)))
)

;; Calculate flash loan fee for a given amount
(define-read-only (calculate-flash-loan-fee (amount uint))
  (/ (* amount flash-loan-fee-numerator) flash-loan-fee-denominator)
)

;; Calculate the amount to repay (principal + fee)
(define-read-only (get-repayment-amount (amount uint))
  (ok (+ amount (calculate-flash-loan-fee amount)))
)

;; Get provider's share of total liquidity
(define-read-only (get-provider-share-value (provider principal))
  (let
    (
      (provider-data (map-get? liquidity-providers provider))
      (current-liquidity (var-get total-liquidity))
    )
    (match provider-data
      data (ok (/ (* (get shares data) current-liquidity) current-liquidity))
      (ok u0)
    )
  )
)

;; Check if pool has sufficient liquidity for a flash loan
(define-read-only (can-flash-loan (amount uint))
  (ok (and
    (>= (var-get total-liquidity) amount)
    (not (var-get pool-paused))
    (not (var-get flash-loan-in-progress))
  ))
)

;; private functions

;; Helper function to validate amounts
(define-private (is-valid-amount (amount uint))
  (> amount u0)
)
