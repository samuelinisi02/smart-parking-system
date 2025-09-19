;; parking-slot-registry
;; Smart contract to register and manage parking spaces on the blockchain

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u101))
(define-constant ERR_SPACE_NOT_FOUND (err u102))
(define-constant ERR_SPACE_ALREADY_EXISTS (err u103))
(define-constant ERR_INVALID_PRICE (err u104))
(define-constant ERR_INVALID_PARAMETERS (err u105))
(define-constant ERR_SPACE_NOT_AVAILABLE (err u106))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u107))
(define-constant ERR_TRANSFER_FAILED (err u108))

;; Minimum registration fee (0.1 STX)
(define-constant REGISTRATION_FEE u10000000)

;; data vars
(define-data-var space-counter uint u0)
(define-data-var contract-paused bool false)
(define-data-var platform-fee-rate uint u200) ;; 2% = 200 basis points

;; data maps
;; Main parking space registry
(define-map parking-spaces
  { space-id: uint }
  {
    owner: principal,
    location: (string-ascii 256),
    price-per-hour: uint,
    availability-hours: uint,
    availability-days: uint,
    is-active: bool,
    total-reservations: uint,
    total-earnings: uint,
    created-at: uint,
    last-updated: uint
  }
)

;; Space availability tracking
(define-map space-availability
  { space-id: uint, date: uint }
  {
    available-hours: (list 24 bool),
    reserved-hours: uint,
    maintenance-mode: bool
  }
)

;; Owner statistics
(define-map owner-stats
  { owner: principal }
  {
    total-spaces: uint,
    active-spaces: uint,
    total-earnings: uint,
    registration-date: uint
  }
)

;; Space verification status
(define-map space-verification
  { space-id: uint }
  {
    verified: bool,
    verifier: (optional principal),
    verification-date: (optional uint),
    verification-score: uint
  }
)

;; Revenue sharing configuration per space
(define-map space-revenue-config
  { space-id: uint }
  {
    owner-percentage: uint,
    platform-percentage: uint,
    custom-fee-rate: (optional uint)
  }
)

;; public functions

;; Register a new parking space
(define-public (register-parking-space
    (location (string-ascii 256))
    (price-per-hour uint)
    (availability-hours uint)
    (availability-days uint)
  )
  (let
    (
      (space-id (+ (var-get space-counter) u1))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (> price-per-hour u0) ERR_INVALID_PRICE)
    (asserts! (and (> availability-hours u0) (<= availability-hours u24)) ERR_INVALID_PARAMETERS)
    (asserts! (and (> availability-days u0) (<= availability-days u31)) ERR_INVALID_PARAMETERS)
    
    ;; Check if payment for registration fee is sufficient
    (try! (stx-transfer? REGISTRATION_FEE tx-sender CONTRACT_OWNER))
    
    ;; Create parking space entry
    (map-set parking-spaces
      { space-id: space-id }
      {
        owner: tx-sender,
        location: location,
        price-per-hour: price-per-hour,
        availability-hours: availability-hours,
        availability-days: availability-days,
        is-active: true,
        total-reservations: u0,
        total-earnings: u0,
        created-at: current-time,
        last-updated: current-time
      }
    )
    
    ;; Initialize space verification
    (map-set space-verification
      { space-id: space-id }
      {
        verified: false,
        verifier: none,
        verification-date: none,
        verification-score: u0
      }
    )
    
    ;; Set default revenue configuration
    (map-set space-revenue-config
      { space-id: space-id }
      {
        owner-percentage: u9000, ;; 90%
        platform-percentage: u800, ;; 8%
        custom-fee-rate: none
      }
    )
    
    ;; Update owner statistics
    (match (map-get? owner-stats { owner: tx-sender })
      existing-stats
        (map-set owner-stats
          { owner: tx-sender }
          {
            total-spaces: (+ (get total-spaces existing-stats) u1),
            active-spaces: (+ (get active-spaces existing-stats) u1),
            total-earnings: (get total-earnings existing-stats),
            registration-date: (get registration-date existing-stats)
          }
        )
      (map-set owner-stats
        { owner: tx-sender }
        {
          total-spaces: u1,
          active-spaces: u1,
          total-earnings: u0,
          registration-date: current-time
        }
      )
    )
    
    ;; Update counter
    (var-set space-counter space-id)
    (ok space-id)
  )
)

;; Update parking space details
(define-public (update-parking-space
    (space-id uint)
    (new-price-per-hour uint)
    (new-availability-hours uint)
    (new-availability-days uint)
    (is-active bool)
  )
  (let
    (
      (space-data (unwrap! (map-get? parking-spaces { space-id: space-id }) ERR_SPACE_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (is-eq (get owner space-data) tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (> new-price-per-hour u0) ERR_INVALID_PRICE)
    (asserts! (and (> new-availability-hours u0) (<= new-availability-hours u24)) ERR_INVALID_PARAMETERS)
    (asserts! (and (> new-availability-days u0) (<= new-availability-days u31)) ERR_INVALID_PARAMETERS)
    
    ;; Update space data
    (map-set parking-spaces
      { space-id: space-id }
      {
        owner: (get owner space-data),
        location: (get location space-data),
        price-per-hour: new-price-per-hour,
        availability-hours: new-availability-hours,
        availability-days: new-availability-days,
        is-active: is-active,
        total-reservations: (get total-reservations space-data),
        total-earnings: (get total-earnings space-data),
        created-at: (get created-at space-data),
        last-updated: current-time
      }
    )
    
    ;; Update owner stats if space status changed
    (if (not (is-eq (get is-active space-data) is-active))
      (let
        (
          (owner-data (unwrap-panic (map-get? owner-stats { owner: tx-sender })))
          (active-change (if is-active 1 -1))
        )
        (map-set owner-stats
          { owner: tx-sender }
          {
            total-spaces: (get total-spaces owner-data),
            active-spaces: (if is-active 
              (+ (get active-spaces owner-data) u1)
              (- (get active-spaces owner-data) u1)
            ),
            total-earnings: (get total-earnings owner-data),
            registration-date: (get registration-date owner-data)
          }
        )
      )
      true
    )
    (ok true)
  )
)

;; Verify a parking space (admin function)
(define-public (verify-space (space-id uint) (verification-score uint))
  (let
    (
      (space-data (unwrap! (map-get? parking-spaces { space-id: space-id }) ERR_SPACE_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (<= verification-score u100) ERR_INVALID_PARAMETERS)
    
    (map-set space-verification
      { space-id: space-id }
      {
        verified: (>= verification-score u70),
        verifier: (some tx-sender),
        verification-date: (some current-time),
        verification-score: verification-score
      }
    )
    (ok true)
  )
)

;; Update space earnings (called by payment contract)
(define-public (update-space-earnings (space-id uint) (amount uint))
  (let
    (
      (space-data (unwrap! (map-get? parking-spaces { space-id: space-id }) ERR_SPACE_NOT_FOUND))
      (owner-data (unwrap-panic (map-get? owner-stats { owner: (get owner space-data) })))
    )
    ;; Only allow payment contract to call this
    ;; In production, you would check the contract-caller
    
    ;; Update space earnings
    (map-set parking-spaces
      { space-id: space-id }
      (merge space-data {
        total-earnings: (+ (get total-earnings space-data) amount),
        total-reservations: (+ (get total-reservations space-data) u1)
      })
    )
    
    ;; Update owner earnings
    (map-set owner-stats
      { owner: (get owner space-data) }
      (merge owner-data {
        total-earnings: (+ (get total-earnings owner-data) amount)
      })
    )
    (ok true)
  )
)

;; Set space availability for a specific date
(define-public (set-space-availability
    (space-id uint)
    (date uint)
    (available-hours (list 24 bool))
  )
  (let
    (
      (space-data (unwrap! (map-get? parking-spaces { space-id: space-id }) ERR_SPACE_NOT_FOUND))
    )
    (asserts! (is-eq (get owner space-data) tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (get is-active space-data) ERR_SPACE_NOT_AVAILABLE)
    
    (map-set space-availability
      { space-id: space-id, date: date }
      {
        available-hours: available-hours,
        reserved-hours: u0,
        maintenance-mode: false
      }
    )
    (ok true)
  )
)

;; Toggle contract pause (admin function)
(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; read only functions

;; Get parking space details
(define-read-only (get-parking-space (space-id uint))
  (map-get? parking-spaces { space-id: space-id })
)

;; Get space verification status
(define-read-only (get-space-verification (space-id uint))
  (map-get? space-verification { space-id: space-id })
)

;; Get owner statistics
(define-read-only (get-owner-stats (owner principal))
  (map-get? owner-stats { owner: owner })
)

;; Get space availability for a date
(define-read-only (get-space-availability (space-id uint) (date uint))
  (map-get? space-availability { space-id: space-id, date: date })
)

;; Get current space counter
(define-read-only (get-space-counter)
  (var-get space-counter)
)

;; Check if contract is paused
(define-read-only (is-contract-paused)
  (var-get contract-paused)
)

;; Get revenue configuration for a space
(define-read-only (get-space-revenue-config (space-id uint))
  (map-get? space-revenue-config { space-id: space-id })
)

;; Check if space is available for booking
(define-read-only (is-space-available-for-booking (space-id uint))
  (match (map-get? parking-spaces { space-id: space-id })
    space-data (and (get is-active space-data) (not (var-get contract-paused)))
    false
  )
)

;; Get platform fee rate
(define-read-only (get-platform-fee-rate)
  (var-get platform-fee-rate)
)

;; private functions
;; (none needed for this contract)

