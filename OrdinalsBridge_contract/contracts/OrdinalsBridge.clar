
;; title: OrdinalsBridge
;; version: 1.0.0
;; summary: Cross-chain AMM liquidity pool for Bitcoin Ordinals and Stacks NFT tokens
;; description: A decentralized bridge that enables liquidity provision and trading between Bitcoin Ordinals and Stacks NFTs

;; traits
(define-trait sip009-nft-trait
  (
    (get-last-token-id () (response uint uint))
    (get-token-uri (uint) (response (optional (string-ascii 256)) uint))
    (get-owner (uint) (response (optional principal) uint))
    (transfer (uint principal principal) (response bool uint))
  )
)

;; token definitions
(define-fungible-token bridge-token u1000000000000)

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-listing-not-found (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-pool-not-found (err u105))
(define-constant err-insufficient-liquidity (err u106))
(define-constant err-slippage-too-high (err u107))
(define-constant err-invalid-token-id (err u108))
(define-constant err-transfer-failed (err u109))

;; data vars
(define-data-var next-listing-id uint u1)
(define-data-var next-pool-id uint u1)
(define-data-var protocol-fee-rate uint u25) ;; 0.25% = 25/10000
(define-data-var total-volume uint u0)

;; data maps
;; NFT listings for cross-chain trading
(define-map nft-listings
  { listing-id: uint }
  {
    seller: principal,
    nft-contract: principal,
    token-id: uint,
    price: uint,
    chain-type: (string-ascii 10), ;; "stacks" or "bitcoin"
    ordinal-id: (optional (string-ascii 64)), ;; for Bitcoin ordinals
    active: bool
  }
)

;; Liquidity pools
(define-map liquidity-pools
  { pool-id: uint }
  {
    token-a-contract: principal,
    token-a-reserves: uint,
    token-b-contract: principal,
    token-b-reserves: uint,
    lp-token-supply: uint,
    created-by: principal
  }
)

;; User liquidity positions
(define-map user-lp-positions
  { user: principal, pool-id: uint }
  { lp-tokens: uint }
)

;; Cross-chain bridge requests
(define-map bridge-requests
  { request-id: uint }
  {
    user: principal,
    source-chain: (string-ascii 10),
    target-chain: (string-ascii 10),
    asset-id: (string-ascii 64),
    amount: uint,
    status: (string-ascii 20), ;; "pending", "confirmed", "failed"
    created-at: uint
  }
)

;; User listings index
(define-map user-listings
  { user: principal, listing-id: uint }
  { exists: bool }
)

;; public functions

;; Create NFT listing for cross-chain trading
(define-public (create-nft-listing
  (nft-contract <sip009-nft-trait>)
  (token-id uint)
  (price uint)
  (chain-type (string-ascii 10))
  (ordinal-id (optional (string-ascii 64))))
  (let
    (
      (listing-id (var-get next-listing-id))
      (token-owner (unwrap! (contract-call? nft-contract get-owner token-id) err-invalid-token-id))
    )
    (asserts! (is-eq (some tx-sender) token-owner) err-not-token-owner)
    (asserts! (> price u0) err-invalid-amount)

    ;; Transfer NFT to contract for escrow
    (try! (contract-call? nft-contract transfer token-id tx-sender (as-contract tx-sender)))

    ;; Create listing
    (map-set nft-listings
      { listing-id: listing-id }
      {
        seller: tx-sender,
        nft-contract: (contract-of nft-contract),
        token-id: token-id,
        price: price,
        chain-type: chain-type,
        ordinal-id: ordinal-id,
        active: true
      }
    )

    ;; Index user listing
    (map-set user-listings
      { user: tx-sender, listing-id: listing-id }
      { exists: true }
    )

    ;; Increment listing ID
    (var-set next-listing-id (+ listing-id u1))

    (ok listing-id)
  )
)

;; Purchase NFT from listing
(define-public (purchase-nft (listing-id uint) (nft-contract <sip009-nft-trait>))
  (let
    (
      (listing (unwrap! (map-get? nft-listings { listing-id: listing-id }) err-listing-not-found))
      (price (get price listing))
      (seller (get seller listing))
      (token-id (get token-id listing))
      (protocol-fee (/ (* price (var-get protocol-fee-rate)) u10000))
      (seller-amount (- price protocol-fee))
    )
    (asserts! (get active listing) err-listing-not-found)
    (asserts! (>= (stx-get-balance tx-sender) price) err-insufficient-balance)

    ;; Transfer STX from buyer to seller and protocol
    (try! (stx-transfer? seller-amount tx-sender seller))
    (try! (stx-transfer? protocol-fee tx-sender contract-owner))

    ;; Transfer NFT from contract to buyer
    (try! (as-contract (contract-call? nft-contract transfer token-id tx-sender tx-sender)))

    ;; Deactivate listing
    (map-set nft-listings
      { listing-id: listing-id }
      (merge listing { active: false })
    )

    ;; Update volume
    (var-set total-volume (+ (var-get total-volume) price))

    (ok true)
  )
)

;; Cancel NFT listing
(define-public (cancel-nft-listing (listing-id uint) (nft-contract <sip009-nft-trait>))
  (let
    (
      (listing (unwrap! (map-get? nft-listings { listing-id: listing-id }) err-listing-not-found))
      (seller (get seller listing))
      (token-id (get token-id listing))
    )
    (asserts! (is-eq tx-sender seller) err-not-token-owner)
    (asserts! (get active listing) err-listing-not-found)

    ;; Return NFT to seller
    (try! (as-contract (contract-call? nft-contract transfer token-id tx-sender seller)))

    ;; Deactivate listing
    (map-set nft-listings
      { listing-id: listing-id }
      (merge listing { active: false })
    )

    (ok true)
  )
)

;; Create liquidity pool
(define-public (create-liquidity-pool
  (token-a-contract principal)
  (token-a-amount uint)
  (token-b-contract principal)
  (token-b-amount uint))
  (let
    (
      (pool-id (var-get next-pool-id))
      (initial-lp-tokens (geometric-mean token-a-amount token-b-amount)) ;; Simple geometric mean
    )
    (asserts! (> token-a-amount u0) err-invalid-amount)
    (asserts! (> token-b-amount u0) err-invalid-amount)

    ;; Create pool
    (map-set liquidity-pools
      { pool-id: pool-id }
      {
        token-a-contract: token-a-contract,
        token-a-reserves: token-a-amount,
        token-b-contract: token-b-contract,
        token-b-reserves: token-b-amount,
        lp-token-supply: initial-lp-tokens,
        created-by: tx-sender
      }
    )

    ;; Mint LP tokens to user
    (try! (ft-mint? bridge-token initial-lp-tokens tx-sender))

    ;; Record user LP position
    (map-set user-lp-positions
      { user: tx-sender, pool-id: pool-id }
      { lp-tokens: initial-lp-tokens }
    )

    ;; Increment pool ID
    (var-set next-pool-id (+ pool-id u1))

    (ok pool-id)
  )
)

;; Add liquidity to existing pool
(define-public (add-liquidity (pool-id uint) (token-a-amount uint) (max-token-b-amount uint))
  (let
    (
      (pool (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) err-pool-not-found))
      (token-a-reserves (get token-a-reserves pool))
      (token-b-reserves (get token-b-reserves pool))
      (lp-token-supply (get lp-token-supply pool))
      (token-b-amount (/ (* token-a-amount token-b-reserves) token-a-reserves))
      (lp-tokens-to-mint (/ (* token-a-amount lp-token-supply) token-a-reserves))
      (current-lp-position (default-to { lp-tokens: u0 }
        (map-get? user-lp-positions { user: tx-sender, pool-id: pool-id })))
    )
    (asserts! (> token-a-amount u0) err-invalid-amount)
    (asserts! (<= token-b-amount max-token-b-amount) err-slippage-too-high)

    ;; Update pool reserves
    (map-set liquidity-pools
      { pool-id: pool-id }
      (merge pool {
        token-a-reserves: (+ token-a-reserves token-a-amount),
        token-b-reserves: (+ token-b-reserves token-b-amount),
        lp-token-supply: (+ lp-token-supply lp-tokens-to-mint)
      })
    )

    ;; Mint LP tokens to user
    (try! (ft-mint? bridge-token lp-tokens-to-mint tx-sender))

    ;; Update user LP position
    (map-set user-lp-positions
      { user: tx-sender, pool-id: pool-id }
      { lp-tokens: (+ (get lp-tokens current-lp-position) lp-tokens-to-mint) }
    )

    (ok { token-b-amount: token-b-amount, lp-tokens: lp-tokens-to-mint })
  )
)

;; Remove liquidity from pool
(define-public (remove-liquidity (pool-id uint) (lp-tokens-to-burn uint))
  (let
    (
      (pool (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) err-pool-not-found))
      (user-position (unwrap! (map-get? user-lp-positions { user: tx-sender, pool-id: pool-id }) err-insufficient-liquidity))
      (user-lp-tokens (get lp-tokens user-position))
      (token-a-reserves (get token-a-reserves pool))
      (token-b-reserves (get token-b-reserves pool))
      (lp-token-supply (get lp-token-supply pool))
      (token-a-amount (/ (* lp-tokens-to-burn token-a-reserves) lp-token-supply))
      (token-b-amount (/ (* lp-tokens-to-burn token-b-reserves) lp-token-supply))
    )
    (asserts! (>= user-lp-tokens lp-tokens-to-burn) err-insufficient-liquidity)
    (asserts! (> lp-tokens-to-burn u0) err-invalid-amount)

    ;; Burn LP tokens
    (try! (ft-burn? bridge-token lp-tokens-to-burn tx-sender))

    ;; Update pool reserves
    (map-set liquidity-pools
      { pool-id: pool-id }
      (merge pool {
        token-a-reserves: (- token-a-reserves token-a-amount),
        token-b-reserves: (- token-b-reserves token-b-amount),
        lp-token-supply: (- lp-token-supply lp-tokens-to-burn)
      })
    )

    ;; Update user position
    (map-set user-lp-positions
      { user: tx-sender, pool-id: pool-id }
      { lp-tokens: (- user-lp-tokens lp-tokens-to-burn) }
    )

    (ok { token-a-amount: token-a-amount, token-b-amount: token-b-amount })
  )
)

;; Swap tokens in pool (simplified AMM)
(define-public (swap-tokens (pool-id uint) (token-in-amount uint) (min-token-out-amount uint) (token-a-to-b bool))
  (let
    (
      (pool (unwrap! (map-get? liquidity-pools { pool-id: pool-id }) err-pool-not-found))
      (token-a-reserves (get token-a-reserves pool))
      (token-b-reserves (get token-b-reserves pool))
      (fee-rate (var-get protocol-fee-rate))
      (fee-amount (/ (* token-in-amount fee-rate) u10000))
      (token-in-after-fee (- token-in-amount fee-amount))
    )
    (if token-a-to-b
      ;; Swap A to B
      (let
        (
          (token-out-amount (/ (* token-in-after-fee token-b-reserves) (+ token-a-reserves token-in-after-fee)))
        )
        (asserts! (>= token-out-amount min-token-out-amount) err-slippage-too-high)

        ;; Update reserves
        (map-set liquidity-pools
          { pool-id: pool-id }
          (merge pool {
            token-a-reserves: (+ token-a-reserves token-in-amount),
            token-b-reserves: (- token-b-reserves token-out-amount)
          })
        )

        ;; Update volume
        (var-set total-volume (+ (var-get total-volume) token-in-amount))

        (ok token-out-amount)
      )
      ;; Swap B to A
      (let
        (
          (token-out-amount (/ (* token-in-after-fee token-a-reserves) (+ token-b-reserves token-in-after-fee)))
        )
        (asserts! (>= token-out-amount min-token-out-amount) err-slippage-too-high)

        ;; Update reserves
        (map-set liquidity-pools
          { pool-id: pool-id }
          (merge pool {
            token-a-reserves: (- token-a-reserves token-out-amount),
            token-b-reserves: (+ token-b-reserves token-in-amount)
          })
        )

        ;; Update volume
        (var-set total-volume (+ (var-get total-volume) token-in-amount))

        (ok token-out-amount)
      )
    )
  )
)

;; Admin function to set protocol fee
(define-public (set-protocol-fee (new-fee-rate uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee-rate u1000) err-invalid-amount) ;; Max 10%
    (var-set protocol-fee-rate new-fee-rate)
    (ok true)
  )
)

;; read only functions

;; Get NFT listing details
(define-read-only (get-nft-listing (listing-id uint))
  (map-get? nft-listings { listing-id: listing-id })
)

;; Get liquidity pool details
(define-read-only (get-liquidity-pool (pool-id uint))
  (map-get? liquidity-pools { pool-id: pool-id })
)

;; Get user LP position
(define-read-only (get-user-lp-position (user principal) (pool-id uint))
  (map-get? user-lp-positions { user: user, pool-id: pool-id })
)

;; Get protocol statistics
(define-read-only (get-protocol-stats)
  {
    total-volume: (var-get total-volume),
    protocol-fee-rate: (var-get protocol-fee-rate),
    next-listing-id: (var-get next-listing-id),
    next-pool-id: (var-get next-pool-id)
  }
)

;; Calculate swap output amount
(define-read-only (get-swap-output (pool-id uint) (token-in-amount uint) (token-a-to-b bool))
  (match (map-get? liquidity-pools { pool-id: pool-id })
    pool
    (let
      (
        (token-a-reserves (get token-a-reserves pool))
        (token-b-reserves (get token-b-reserves pool))
        (fee-rate (var-get protocol-fee-rate))
        (fee-amount (/ (* token-in-amount fee-rate) u10000))
        (token-in-after-fee (- token-in-amount fee-amount))
      )
      (if token-a-to-b
        (some (/ (* token-in-after-fee token-b-reserves) (+ token-a-reserves token-in-after-fee)))
        (some (/ (* token-in-after-fee token-a-reserves) (+ token-b-reserves token-in-after-fee)))
      )
    )
    none
  )
)

;; Get contract owner
(define-read-only (get-contract-owner)
  contract-owner
)

;; private functions

;; Simple approximation for geometric mean calculation
(define-private (geometric-mean (a uint) (b uint))
  (/ (+ a b) u2)
)
