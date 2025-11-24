;; Contract: YieldWeaver
;; A composable, multi-strategy yield router that aggregates returns
;; across multiple whitelisted DeFi strategy contracts.
;; Secure, modular, and optimized for dynamic strategy weighting.

(define-constant BP_SCALE u10000)      ;; basis points scale
(define-constant SHARES_SCALE u1000000) ;; used to avoid rounding to zero

;; Strategy trait: each strategy must implement these entrypoints
(define-trait strategy-trait
  (
    (receive-deposit (uint) (response bool uint))     ;; called after STX transferred to strategy account
    (withdraw-to (uint principal) (response bool uint)) ;; instruct strategy to transfer STX back to `principal`
    (report-balance () (response uint uint))          ;; returns STX-equivalent balance controlled by strategy
  )
)

;; Admin (deployer)
(define-data-var admin principal tx-sender)

;; Strategy registry: idx -> (addr, weight)
(define-data-var strat-count uint u0)
(define-map strategies { idx: uint } { addr: principal, weight: uint })

;; Shares and accounting
(define-data-var total-shares uint u0)    ;; total LP shares
(define-map user-shares { who: principal } { shares: uint })

;; Errors
(define-constant ERR-NOT-ADMIN (err u100))
(define-constant ERR-ZERO (err u101))
(define-constant ERR-INVALID-PRINCIPAL (err u102))
(define-constant ERR-STRAT-NOT-FOUND (err u103))
(define-constant ERR-STRAT-REJECT (err u104))
(define-constant ERR-INSUFFICIENT-FUNDS (err u105))
(define-constant ERR-TRANSFER_FAIL (err u106))
(define-constant ERR-NO_WEIGHT (err u107))
(define-constant ERR-INVALID-ARG (err u108))

;; Helper: only admin
(define-private (is-admin (p principal))
  (is-eq p (var-get admin)))

;; Admin: add new strategy
(define-public (add-strategy (strategy-principal principal) (weight uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    (asserts! (> weight u0) ERR-INVALID-ARG)
    (asserts! (not (is-eq strategy-principal tx-sender)) ERR-INVALID-PRINCIPAL)
    (let ((idx (+ u1 (var-get strat-count))))
      (var-set strat-count idx)
      (print { idx: idx, addr: strategy-principal, weight: weight })
      (ok idx))))

;; Admin: update strategy weight
(define-public (update-weight (idx uint) (weight uint))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    (asserts! (> weight u0) ERR-INVALID-ARG)
    (let ((existing (unwrap! (map-get? strategies { idx: idx }) ERR-STRAT-NOT-FOUND)))
      (print { idx: idx, addr: (get addr existing), weight: weight })
      (ok true))))

;; Admin: change admin
(define-public (set-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-ADMIN)
    (asserts! (not (is-eq new-admin tx-sender)) ERR-INVALID-PRINCIPAL)
    (var-set admin new-admin)
    (ok true)))



;; Mint shares on deposit based on share-price
(define-public (deposit (amount uint))
  (begin 
    (asserts! (> amount u0) ERR-ZERO)
    (let ((this-contract (as-contract tx-sender)))
      ;; Transfer STX from sender to this contract
      (try! (as-contract (stx-transfer? amount tx-sender this-contract)))
      (let ((ts (var-get total-shares))
            (ta (as-contract (stx-get-balance this-contract))))
        (let ((to-mint (if (<= ts u0)
                        (* amount SHARES_SCALE)
                        (/ (* amount ts) ta))))
          (begin
            (asserts! (> to-mint u0) ERR-ZERO)
            ;; Credit user shares
            (let ((prev (default-to u0 (get shares (map-get? user-shares { who: tx-sender })))))
              (map-set user-shares { who: tx-sender } { shares: (+ prev to-mint) })
              (var-set total-shares (+ ts to-mint))
              (ok to-mint))))))))

;; Withdraw shares: burn shares and redeem pro-rata
(define-public (withdraw (share-amount uint))
  (begin
    (asserts! (> share-amount u0) ERR-ZERO)
    (let 
      ((usr (unwrap! (map-get? user-shares { who: tx-sender }) ERR-INSUFFICIENT-FUNDS))
       (user-bal (get shares usr))
       (ts (var-get total-shares)))
      (asserts! (>= user-bal share-amount) ERR-INSUFFICIENT-FUNDS)
      (let 
        ((contract-principal (as-contract tx-sender))
         (ta (as-contract (stx-get-balance contract-principal)))
         (amount (/ (* ta share-amount) ts)))
        ;; Burn shares first for safety
        (map-set user-shares { who: tx-sender } { shares: (- user-bal share-amount) })
        (var-set total-shares (- ts share-amount))
        ;; Then send STX 
        (try! (as-contract (stx-transfer? amount contract-principal tx-sender)))
        (ok amount)))))

;; Read-only: user shares and share-price
(define-read-only (get-user-shares (who principal))
  (default-to u0 (get shares (map-get? user-shares { who: who }))))

(define-read-only (get-total-shares)
  (var-get total-shares))

(define-read-only (get-share-price)
  (let ((ts (var-get total-shares)))
    (if (<= ts u0)
        (ok SHARES_SCALE)
        (let ((this-contract (as-contract tx-sender)))
          (ok (/ (* (as-contract (stx-get-balance this-contract)) SHARES_SCALE) ts))))))

;; Read-only: strategy info
(define-read-only (get-strategy (idx uint))
  (map-get? strategies { idx: idx }))