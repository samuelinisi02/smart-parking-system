;; payment-contract
;; Smart contract to handle parking reservations and payments

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u201))
(define-constant ERR_RESERVATION_NOT_FOUND (err u202))
(define-constant ERR_RESERVATION_ALREADY_EXISTS (err u203))
(define-constant ERR_INVALID_AMOUNT (err u204))
(define-constant ERR_INVALID_PARAMETERS (err u205))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u206))
(define-constant ERR_TRANSFER_FAILED (err u207))
(define-constant ERR_RESERVATION_EXPIRED (err u208))
(define-constant ERR_CANCELLATION_NOT_ALLOWED (err u209))
(define-constant ERR_SPACE_UNAVAILABLE (err u210))
(define-constant ERR_TIME_CONFLICT (err u211))
(define-constant ERR_ALREADY_COMPLETED (err u212))

;; Transaction fee (0.01 STX)
(define-constant TRANSACTION_FEE u1000000)
;; Cancellation fee percentage (10%)
(define-constant CANCELLATION_FEE_RATE u1000) ;; 10% = 1000 basis points
;; Maximum cancellation time (1 hour = 3600 seconds)
(define-constant MAX_CANCELLATION_TIME u3600)

;; data vars
(define-data-var reservation-counter uint u0)
(define-data-var contract-paused bool false)
(define-data-var platform-revenue uint u0)
(define-data-var total-transactions uint u0)

;; data maps
;; Main reservations registry
(define-map reservations
  { reservation-id: uint }
  {
    user: principal,
    space-id: uint,
    start-time: uint,
    end-time: uint,
    duration-hours: uint,
    total-amount: uint,
    status: (string-ascii 20), ;; "active", "completed", "cancelled", "refunded"
    created-at: uint,
    completed-at: (optional uint),
    cancelled-at: (optional uint)
  }
)

;; Payment tracking
(define-map payments
  { reservation-id: uint }
  {
    amount-paid: uint,
    owner-share: uint,
    platform-share: uint,
    transaction-fee: uint,
    payment-method: (string-ascii 10), ;; "STX"
    payment-status: (string-ascii 20), ;; "pending", "completed", "refunded"
    processed-at: uint
  }
)

;; Escrow for pending transactions
(define-map escrow-funds
  { reservation-id: uint }
  {
    amount: uint,
    depositor: principal,
    locked-until: uint,
    release-conditions: (string-ascii 50)
  }
)

;; User transaction history
(define-map user-history
  { user: principal }
  {
    total-reservations: uint,
    total-spent: uint,
    successful-reservations: uint,
    cancelled-reservations: uint,
    last-reservation: (optional uint),
    user-rating: uint,
    join-date: uint
  }
)

;; Space occupancy tracking
(define-map space-occupancy
  { space-id: uint, date: uint, hour: uint }
  {
    occupied: bool,
    reservation-id: (optional uint),
    occupant: (optional principal)
  }
)

;; Revenue analytics
(define-map daily-revenue
  { date: uint }
  {
    total-revenue: uint,
    platform-revenue: uint,
    owner-revenue: uint,
    transaction-count: uint,
    unique-users: uint
  }
)

;; Refund requests
(define-map refund-requests
  { reservation-id: uint }
  {
    requested-by: principal,
    reason: (string-ascii 100),
    amount: uint,
    status: (string-ascii 20), ;; "pending", "approved", "rejected"
    requested-at: uint,
    processed-at: (optional uint)
  }
)

;; public functions

;; Make a parking reservation
(define-public (make-reservation
    (space-id uint)
    (start-time uint)
    (duration-hours uint)
  )
  (let
    (
      (reservation-id (+ (var-get reservation-counter) u1))
      (end-time (+ start-time (* duration-hours u3600)))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
      (space-info (unwrap! (contract-call? .parking-slot-registry get-parking-space space-id) ERR_SPACE_UNAVAILABLE))
      (hourly-rate (get price-per-hour space-info))
      (total-cost (+ (* hourly-rate duration-hours) TRANSACTION_FEE))
      (owner-share (* (* hourly-rate duration-hours) u9000))
      (platform-share (* (* hourly-rate duration-hours) u800))
    )
    (asserts! (not (var-get contract-paused)) (err u999))
    (asserts! (> duration-hours u0) ERR_INVALID_PARAMETERS)
    (asserts! (> start-time current-time) ERR_INVALID_PARAMETERS)
    (asserts! (get is-active space-info) ERR_SPACE_UNAVAILABLE)
    
    ;; Check for time conflicts
    (asserts! (is-time-slot-available space-id start-time end-time) ERR_TIME_CONFLICT)
    
    ;; Process payment
    (try! (stx-transfer? total-cost tx-sender (as-contract tx-sender)))
    
    ;; Create reservation
    (map-set reservations
      { reservation-id: reservation-id }
      {
        user: tx-sender,
        space-id: space-id,
        start-time: start-time,
        end-time: end-time,
        duration-hours: duration-hours,
        total-amount: total-cost,
        status: "active",
        created-at: current-time,
        completed-at: none,
        cancelled-at: none
      }
    )
    
    ;; Record payment details
    (map-set payments
      { reservation-id: reservation-id }
      {
        amount-paid: total-cost,
        owner-share: (/ owner-share u10000),
        platform-share: (/ platform-share u10000),
        transaction-fee: TRANSACTION_FEE,
        payment-method: "STX",
        payment-status: "completed",
        processed-at: current-time
      }
    )
    
    ;; Mark space as occupied
    (unwrap-panic (mark-space-occupied space-id start-time end-time reservation-id))
    
    ;; Update user history
    (unwrap-panic (update-user-history tx-sender total-cost "reservation"))
    
    ;; Update counters
    (var-set reservation-counter reservation-id)
    (var-set total-transactions (+ (var-get total-transactions) u1))
    
    ;; Distribute payments
    (unwrap-panic (distribute-payment space-id (/ owner-share u10000) (/ platform-share u10000)))
    
    (ok reservation-id)
  )
)

;; Cancel a reservation
(define-public (cancel-reservation (reservation-id uint))
  (let
    (
      (reservation-data (unwrap! (map-get? reservations { reservation-id: reservation-id }) ERR_RESERVATION_NOT_FOUND))
      (payment-data (unwrap! (map-get? payments { reservation-id: reservation-id }) ERR_RESERVATION_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
      (time-until-start (- (get start-time reservation-data) current-time))
      (cancellation-fee (if (< time-until-start MAX_CANCELLATION_TIME)
        (/ (* (get total-amount reservation-data) CANCELLATION_FEE_RATE) u10000)
        u0
      ))
      (refund-amount (- (get total-amount reservation-data) cancellation-fee))
    )
    (asserts! (is-eq (get user reservation-data) tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status reservation-data) "active") ERR_CANCELLATION_NOT_ALLOWED)
    (asserts! (> (get start-time reservation-data) current-time) ERR_RESERVATION_EXPIRED)
    
    ;; Update reservation status
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation-data {
        status: "cancelled",
        cancelled-at: (some current-time)
      })
    )
    
    ;; Update payment status
    (map-set payments
      { reservation-id: reservation-id }
      (merge payment-data {
        payment-status: "refunded"
      })
    )
    
    ;; Free up the space
    (unwrap-panic (free-space-occupancy (get space-id reservation-data) (get start-time reservation-data) (get end-time reservation-data)))
    
    ;; Process refund
    (if (> refund-amount u0)
      (try! (as-contract (stx-transfer? refund-amount tx-sender (get user reservation-data))))
      true
    )
    
    ;; Update platform revenue with cancellation fee
    (if (> cancellation-fee u0)
      (var-set platform-revenue (+ (var-get platform-revenue) cancellation-fee))
      true
    )
    
    ;; Update user history
    (unwrap-panic (update-user-history tx-sender u0 "cancellation"))
    
    (ok { refund-amount: refund-amount, cancellation-fee: cancellation-fee })
  )
)

;; Complete a reservation (called when parking time ends)
(define-public (complete-reservation (reservation-id uint))
  (let
    (
      (reservation-data (unwrap! (map-get? reservations { reservation-id: reservation-id }) ERR_RESERVATION_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (>= current-time (get end-time reservation-data)) ERR_INVALID_PARAMETERS)
    (asserts! (is-eq (get status reservation-data) "active") ERR_ALREADY_COMPLETED)
    
    ;; Update reservation status
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation-data {
        status: "completed",
        completed-at: (some current-time)
      })
    )
    
    ;; Update space earnings in registry contract
    (try! (contract-call? .parking-slot-registry update-space-earnings 
      (get space-id reservation-data) 
      (get total-amount reservation-data)
    ))
    
    ;; Update user history
    (unwrap-panic (update-user-history (get user reservation-data) u0 "completion"))
    
    (ok true)
  )
)

;; Process refund request
(define-public (request-refund (reservation-id uint) (reason (string-ascii 100)))
  (let
    (
      (reservation-data (unwrap! (map-get? reservations { reservation-id: reservation-id }) ERR_RESERVATION_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (is-eq (get user reservation-data) tx-sender) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status reservation-data) "active") ERR_INVALID_PARAMETERS)
    
    (map-set refund-requests
      { reservation-id: reservation-id }
      {
        requested-by: tx-sender,
        reason: reason,
        amount: (get total-amount reservation-data),
        status: "pending",
        requested-at: current-time,
        processed-at: none
      }
    )
    (ok true)
  )
)

;; Admin: Process refund request
(define-public (process-refund-request (reservation-id uint) (approve bool))
  (let
    (
      (refund-request (unwrap! (map-get? refund-requests { reservation-id: reservation-id }) ERR_RESERVATION_NOT_FOUND))
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status refund-request) "pending") ERR_INVALID_PARAMETERS)
    
    (map-set refund-requests
      { reservation-id: reservation-id }
      (merge refund-request {
        status: (if approve "approved" "rejected"),
        processed-at: (some current-time)
      })
    )
    
    ;; Process refund if approved
    (if approve
      (unwrap-panic (as-contract (stx-transfer? (get amount refund-request) tx-sender (get requested-by refund-request))))
      true
    )
    (ok approve)
  )
)

;; Toggle contract pause
(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; read only functions

;; Get reservation details
(define-read-only (get-reservation (reservation-id uint))
  (map-get? reservations { reservation-id: reservation-id })
)

;; Get payment details
(define-read-only (get-payment-info (reservation-id uint))
  (map-get? payments { reservation-id: reservation-id })
)

;; Get user history
(define-read-only (get-user-history (user principal))
  (map-get? user-history { user: user })
)

;; Check space occupancy
(define-read-only (is-space-occupied (space-id uint) (date uint) (hour uint))
  (match (map-get? space-occupancy { space-id: space-id, date: date, hour: hour })
    occupancy-data (get occupied occupancy-data)
    false
  )
)

;; Get daily revenue
(define-read-only (get-daily-revenue (date uint))
  (map-get? daily-revenue { date: date })
)

;; Get platform statistics
(define-read-only (get-platform-stats)
  {
    total-revenue: (var-get platform-revenue),
    total-transactions: (var-get total-transactions),
    reservation-counter: (var-get reservation-counter),
    contract-paused: (var-get contract-paused)
  }
)

;; Get refund request
(define-read-only (get-refund-request (reservation-id uint))
  (map-get? refund-requests { reservation-id: reservation-id })
)

;; Check if time slot is available
(define-read-only (is-time-slot-available (space-id uint) (start-time uint) (end-time uint))
  (let
    (
      (start-date (/ start-time u86400))
      (end-date (/ end-time u86400))
      (start-hour (/ (mod start-time u86400) u3600))
      (end-hour (/ (mod end-time u86400) u3600))
    )
    ;; Simplified check - in production you'd check each hour
    (not (is-space-occupied space-id start-date start-hour))
  )
)

;; private functions

;; Mark space as occupied
(define-private (mark-space-occupied (space-id uint) (start-time uint) (end-time uint) (reservation-id uint))
  (let
    (
      (date (/ start-time u86400))
      (hour (/ (mod start-time u86400) u3600))
    )
    (map-set space-occupancy
      { space-id: space-id, date: date, hour: hour }
      {
        occupied: true,
        reservation-id: (some reservation-id),
        occupant: (some tx-sender)
      }
    )
    (ok true)
  )
)

;; Free space occupancy
(define-private (free-space-occupancy (space-id uint) (start-time uint) (end-time uint))
  (let
    (
      (date (/ start-time u86400))
      (hour (/ (mod start-time u86400) u3600))
    )
    (map-set space-occupancy
      { space-id: space-id, date: date, hour: hour }
      {
        occupied: false,
        reservation-id: none,
        occupant: none
      }
    )
    (ok true)
  )
)

;; Update user history
(define-private (update-user-history (user principal) (amount uint) (action (string-ascii 20)))
  (let
    (
      (current-time (unwrap-panic (get-stacks-block-info? time (- stacks-block-height u1))))
    )
    (match (map-get? user-history { user: user })
      existing-history
        (map-set user-history
          { user: user }
          {
            total-reservations: (+ (get total-reservations existing-history) (if (is-eq action "reservation") u1 u0)),
            total-spent: (+ (get total-spent existing-history) amount),
            successful-reservations: (+ (get successful-reservations existing-history) (if (is-eq action "completion") u1 u0)),
            cancelled-reservations: (+ (get cancelled-reservations existing-history) (if (is-eq action "cancellation") u1 u0)),
            last-reservation: (if (is-eq action "reservation") (some (var-get reservation-counter)) (get last-reservation existing-history)),
            user-rating: (get user-rating existing-history),
            join-date: (get join-date existing-history)
          }
        )
      (map-set user-history
        { user: user }
        {
          total-reservations: (if (is-eq action "reservation") u1 u0),
          total-spent: amount,
          successful-reservations: (if (is-eq action "completion") u1 u0),
          cancelled-reservations: (if (is-eq action "cancellation") u1 u0),
          last-reservation: (if (is-eq action "reservation") (some (var-get reservation-counter)) none),
          user-rating: u100,
          join-date: current-time
        }
      )
    )
    (ok true)
  )
)

;; Distribute payment to space owner and platform
(define-private (distribute-payment (space-id uint) (owner-share uint) (platform-share uint))
  (let
    (
      (space-info (unwrap-panic (contract-call? .parking-slot-registry get-parking-space space-id)))
      (space-owner (get owner space-info))
    )
    ;; Transfer to space owner
    (try! (as-contract (stx-transfer? owner-share tx-sender space-owner)))
    ;; Update platform revenue
    (var-set platform-revenue (+ (var-get platform-revenue) platform-share))
    (ok true)
  )
)

