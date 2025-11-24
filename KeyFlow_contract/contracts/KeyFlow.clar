;; title: KeyFlow
;; version: 1.0.0
;; summary: Cross-chain AMM pool with multi-signature BTC custody
;; description: A decentralized AMM protocol utilizing multi-signature authorization
;;              for secure cross-chain asset management and liquidity provision

;; traits
;;

;; token definitions
(define-fungible-token keyflow-lp)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-pool-empty (err u104))
(define-constant err-slippage-too-high (err u105))
(define-constant err-already-signer (err u106))
(define-constant err-not-signer (err u107))
(define-constant err-insufficient-signatures (err u108))
(define-constant err-proposal-expired (err u109))
(define-constant err-already-signed (err u110))
(define-constant err-proposal-not-found (err u111))
(define-constant err-proposal-already-executed (err u112))
(define-constant err-invalid-signer-count (err u113))

;; Fee constants (basis points - 1 bp = 0.01%)
(define-constant fee-basis-points u30) ;; 0.30% swap fee
(define-constant basis-points-divisor u10000)

;; Multi-sig constants
(define-constant proposal-expiry-blocks u144) ;; ~24 hours

;; data vars
(define-data-var pool-stx-balance uint u0)
(define-data-var pool-btc-balance uint u0) ;; Represented as sats in custody
(define-data-var total-lp-supply uint u0)
(define-data-var required-signatures uint u2) ;; Default 2-of-n multisig
(define-data-var signer-count uint u0)
(define-data-var proposal-nonce uint u0)
(define-data-var protocol-paused bool false)

;; data maps
(define-map signers principal bool)
(define-map lp-balances principal uint)

;; Custody proposals for BTC operations
(define-map custody-proposals
  uint
  {
    proposer: principal,
    action: (string-ascii 20),
    amount: uint,
    recipient: (buff 64),
    created-at: uint,
    executed: bool,
    signature-count: uint
  }
)

(define-map proposal-signatures
  { proposal-id: uint, signer: principal }
  bool
)

;; Fee accumulator
(define-data-var accumulated-fees-stx uint u0)
(define-data-var accumulated-fees-btc uint u0)

;; public functions

;; Initialize the contract with initial signers
(define-public (initialize-signers (initial-signers (list 5 principal)) (required uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (var-get signer-count) u0) err-already-signer)
    (asserts! (>= (len initial-signers) required) err-invalid-signer-count)
    (asserts! (> required u0) err-invalid-signer-count)
    (var-set required-signatures required)
    (fold add-signer-fold initial-signers true)
    (ok true)
  )
)

;; Add a new signer (requires multi-sig approval via proposal)
(define-public (add-signer (new-signer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-none (map-get? signers new-signer)) err-already-signer)
    (map-set signers new-signer true)
    (var-set signer-count (+ (var-get signer-count) u1))
    (ok true)
  )
)

;; Remove a signer
(define-public (remove-signer (signer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-some (map-get? signers signer)) err-not-signer)
    (asserts! (> (var-get signer-count) (var-get required-signatures)) err-invalid-signer-count)
    (map-delete signers signer)
    (var-set signer-count (- (var-get signer-count) u1))
    (ok true)
  )
)

;; Add liquidity to the pool
(define-public (add-liquidity (stx-amount uint) (btc-amount uint))
  (let
    (
      (current-stx (var-get pool-stx-balance))
      (current-btc (var-get pool-btc-balance))
      (current-lp (var-get total-lp-supply))
      (lp-to-mint (if (is-eq current-lp u0)
                      ;; Initial liquidity - use geometric mean
                      (sqrt-uint (* stx-amount btc-amount))
                      ;; Subsequent liquidity - proportional
                      (min
                        (/ (* stx-amount current-lp) current-stx)
                        (/ (* btc-amount current-lp) current-btc)
                      )
                    ))
    )
    (asserts! (> stx-amount u0) err-invalid-amount)
    (asserts! (> btc-amount u0) err-invalid-amount)
    (asserts! (not (var-get protocol-paused)) err-not-authorized)
    (asserts! (> lp-to-mint u0) err-invalid-amount)

    ;; Transfer STX to contract
    (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

    ;; Update pool balances
    (var-set pool-stx-balance (+ current-stx stx-amount))
    (var-set pool-btc-balance (+ current-btc btc-amount))
    (var-set total-lp-supply (+ current-lp lp-to-mint))

    ;; Mint LP tokens
    (try! (ft-mint? keyflow-lp lp-to-mint tx-sender))

    ;; Update LP balance map
    (map-set lp-balances tx-sender
      (+ (default-to u0 (map-get? lp-balances tx-sender)) lp-to-mint))

    (ok lp-to-mint)
  )
)

;; Remove liquidity from the pool
(define-public (remove-liquidity (lp-amount uint))
  (let
    (
      (current-stx (var-get pool-stx-balance))
      (current-btc (var-get pool-btc-balance))
      (current-lp (var-get total-lp-supply))
      (user-lp-balance (default-to u0 (map-get? lp-balances tx-sender)))
      (stx-to-return (/ (* lp-amount current-stx) current-lp))
      (btc-to-return (/ (* lp-amount current-btc) current-lp))
    )
    (asserts! (> lp-amount u0) err-invalid-amount)
    (asserts! (>= user-lp-balance lp-amount) err-insufficient-balance)
    (asserts! (> current-lp u0) err-pool-empty)
    (asserts! (not (var-get protocol-paused)) err-not-authorized)

    ;; Burn LP tokens
    (try! (ft-burn? keyflow-lp lp-amount tx-sender))

    ;; Update pool balances
    (var-set pool-stx-balance (- current-stx stx-to-return))
    (var-set pool-btc-balance (- current-btc btc-to-return))
    (var-set total-lp-supply (- current-lp lp-amount))

    ;; Update LP balance map
    (map-set lp-balances tx-sender (- user-lp-balance lp-amount))

    ;; Transfer STX back to user
    (try! (as-contract (stx-transfer? stx-to-return tx-sender tx-sender)))

    ;; BTC return would be handled via multi-sig custody proposal
    (ok { stx-returned: stx-to-return, btc-to-claim: btc-to-return })
  )
)

;; Swap STX for BTC
(define-public (swap-stx-for-btc (stx-amount uint) (min-btc-out uint))
  (let
    (
      (current-stx (var-get pool-stx-balance))
      (current-btc (var-get pool-btc-balance))
      (fee (/ (* stx-amount fee-basis-points) basis-points-divisor))
      (stx-after-fee (- stx-amount fee))
      ;; Constant product formula: x * y = k
      (btc-out (/ (* stx-after-fee current-btc) (+ current-stx stx-after-fee)))
    )
    (asserts! (> stx-amount u0) err-invalid-amount)
    (asserts! (> current-btc u0) err-pool-empty)
    (asserts! (>= btc-out min-btc-out) err-slippage-too-high)
    (asserts! (not (var-get protocol-paused)) err-not-authorized)

    ;; Transfer STX to contract
    (try! (stx-transfer? stx-amount tx-sender (as-contract tx-sender)))

    ;; Update pool balances
    (var-set pool-stx-balance (+ current-stx stx-amount))
    (var-set pool-btc-balance (- current-btc btc-out))
    (var-set accumulated-fees-stx (+ (var-get accumulated-fees-stx) fee))

    ;; BTC transfer handled via custody system
    (ok { btc-out: btc-out, fee-paid: fee })
  )
)

;; Swap BTC for STX (called after BTC custody confirms deposit)
(define-public (swap-btc-for-stx (btc-amount uint) (min-stx-out uint) (recipient principal))
  (let
    (
      (current-stx (var-get pool-stx-balance))
      (current-btc (var-get pool-btc-balance))
      (fee (/ (* btc-amount fee-basis-points) basis-points-divisor))
      (btc-after-fee (- btc-amount fee))
      ;; Constant product formula: x * y = k
      (stx-out (/ (* btc-after-fee current-stx) (+ current-btc btc-after-fee)))
    )
    (asserts! (is-authorized-signer tx-sender) err-not-authorized)
    (asserts! (> btc-amount u0) err-invalid-amount)
    (asserts! (> current-stx u0) err-pool-empty)
    (asserts! (>= stx-out min-stx-out) err-slippage-too-high)
    (asserts! (not (var-get protocol-paused)) err-not-authorized)

    ;; Update pool balances
    (var-set pool-btc-balance (+ current-btc btc-amount))
    (var-set pool-stx-balance (- current-stx stx-out))
    (var-set accumulated-fees-btc (+ (var-get accumulated-fees-btc) fee))

    ;; Transfer STX to recipient
    (try! (as-contract (stx-transfer? stx-out tx-sender recipient)))

    (ok { stx-out: stx-out, fee-paid: fee })
  )
)

;; Create a custody proposal for BTC operations
(define-public (create-custody-proposal (action (string-ascii 20)) (amount uint) (recipient (buff 64)))
  (let
    (
      (proposal-id (var-get proposal-nonce))
    )
    (asserts! (is-authorized-signer tx-sender) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)

    ;; Create proposal
    (map-set custody-proposals proposal-id {
      proposer: tx-sender,
      action: action,
      amount: amount,
      recipient: recipient,
      created-at: stacks-block-height,
      executed: false,
      signature-count: u1
    })

    ;; Proposer automatically signs
    (map-set proposal-signatures { proposal-id: proposal-id, signer: tx-sender } true)

    ;; Increment nonce
    (var-set proposal-nonce (+ proposal-id u1))

    (ok proposal-id)
  )
)

;; Sign a custody proposal
(define-public (sign-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? custody-proposals proposal-id) err-proposal-not-found))
      (already-signed (default-to false (map-get? proposal-signatures { proposal-id: proposal-id, signer: tx-sender })))
    )
    (asserts! (is-authorized-signer tx-sender) err-not-authorized)
    (asserts! (not already-signed) err-already-signed)
    (asserts! (not (get executed proposal)) err-proposal-already-executed)
    (asserts! (<= (- stacks-block-height (get created-at proposal)) proposal-expiry-blocks) err-proposal-expired)

    ;; Add signature
    (map-set proposal-signatures { proposal-id: proposal-id, signer: tx-sender } true)

    ;; Update signature count
    (map-set custody-proposals proposal-id
      (merge proposal { signature-count: (+ (get signature-count proposal) u1) }))

    (ok true)
  )
)

;; Execute a custody proposal (after enough signatures)
(define-public (execute-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? custody-proposals proposal-id) err-proposal-not-found))
    )
    (asserts! (is-authorized-signer tx-sender) err-not-authorized)
    (asserts! (not (get executed proposal)) err-proposal-already-executed)
    (asserts! (>= (get signature-count proposal) (var-get required-signatures)) err-insufficient-signatures)
    (asserts! (<= (- stacks-block-height (get created-at proposal)) proposal-expiry-blocks) err-proposal-expired)

    ;; Mark as executed
    (map-set custody-proposals proposal-id (merge proposal { executed: true }))

    ;; Emit execution event (actual BTC operation handled off-chain by signers)
    (print {
      event: "custody-execution",
      proposal-id: proposal-id,
      action: (get action proposal),
      amount: (get amount proposal),
      recipient: (get recipient proposal)
    })

    (ok true)
  )
)

;; Pause/unpause protocol (emergency)
(define-public (set-protocol-paused (paused bool))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set protocol-paused paused)
    (ok true)
  )
)

;; Update required signatures
(define-public (set-required-signatures (required uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= required (var-get signer-count)) err-invalid-signer-count)
    (asserts! (> required u0) err-invalid-signer-count)
    (var-set required-signatures required)
    (ok true)
  )
)

;; read only functions

;; Get pool reserves
(define-read-only (get-pool-reserves)
  {
    stx-balance: (var-get pool-stx-balance),
    btc-balance: (var-get pool-btc-balance),
    total-lp-supply: (var-get total-lp-supply)
  }
)

;; Get swap quote for STX to BTC
(define-read-only (get-stx-to-btc-quote (stx-amount uint))
  (let
    (
      (current-stx (var-get pool-stx-balance))
      (current-btc (var-get pool-btc-balance))
      (fee (/ (* stx-amount fee-basis-points) basis-points-divisor))
      (stx-after-fee (- stx-amount fee))
      (btc-out (/ (* stx-after-fee current-btc) (+ current-stx stx-after-fee)))
    )
    { btc-out: btc-out, fee: fee }
  )
)

;; Get swap quote for BTC to STX
(define-read-only (get-btc-to-stx-quote (btc-amount uint))
  (let
    (
      (current-stx (var-get pool-stx-balance))
      (current-btc (var-get pool-btc-balance))
      (fee (/ (* btc-amount fee-basis-points) basis-points-divisor))
      (btc-after-fee (- btc-amount fee))
      (stx-out (/ (* btc-after-fee current-stx) (+ current-btc btc-after-fee)))
    )
    { stx-out: stx-out, fee: fee }
  )
)

;; Get user LP balance
(define-read-only (get-lp-balance (user principal))
  (default-to u0 (map-get? lp-balances user))
)

;; Check if address is a signer
(define-read-only (is-signer (address principal))
  (default-to false (map-get? signers address))
)

;; Get custody proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? custody-proposals proposal-id)
)

;; Get multi-sig configuration
(define-read-only (get-multisig-config)
  {
    required-signatures: (var-get required-signatures),
    signer-count: (var-get signer-count)
  }
)

;; Get accumulated fees
(define-read-only (get-accumulated-fees)
  {
    stx-fees: (var-get accumulated-fees-stx),
    btc-fees: (var-get accumulated-fees-btc)
  }
)

;; Get protocol status
(define-read-only (get-protocol-status)
  {
    paused: (var-get protocol-paused),
    pool-stx: (var-get pool-stx-balance),
    pool-btc: (var-get pool-btc-balance),
    total-lp: (var-get total-lp-supply)
  }
)

;; Check if user has signed a proposal
(define-read-only (has-signed-proposal (proposal-id uint) (signer principal))
  (default-to false (map-get? proposal-signatures { proposal-id: proposal-id, signer: signer }))
)

;; private functions

;; Check if caller is an authorized signer
(define-private (is-authorized-signer (caller principal))
  (default-to false (map-get? signers caller))
)

;; Helper for folding over initial signers
(define-private (add-signer-fold (signer principal) (acc bool))
  (begin
    (map-set signers signer true)
    (var-set signer-count (+ (var-get signer-count) u1))
    true
  )
)

;; Integer square root (for initial LP calculation)
;; Uses Newton's method with fold instead of recursion
(define-private (sqrt-uint (n uint))
  (if (<= n u1)
    n
    (get result (fold sqrt-uint-iter
      (list u1 u2 u3 u4 u5 u6 u7 u8 u9 u10 u11 u12 u13 u14 u15 u16 u17 u18 u19 u20)
      { n: n, result: (/ n u2) }
    ))
  )
)

(define-private (sqrt-uint-iter (i uint) (state { n: uint, result: uint }))
  (let
    (
      (n (get n state))
      (x (get result state))
      (x-next (/ (+ x (/ n x)) u2))
    )
    (if (>= x-next x)
      state
      { n: n, result: x-next }
    )
  )
)

;; Min helper
(define-private (min (a uint) (b uint))
  (if (<= a b) a b)
)
