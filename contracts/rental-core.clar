;; Vehicle Sharing Ledger - Rental Core Contract
;; Handles booking sessions, token payments, penalties for late returns, and mileage-based fees

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-invalid-params (err u104))
(define-constant err-insufficient-payment (err u105))
(define-constant err-transfer-failed (err u106))
(define-constant err-already-exists (err u107))
(define-constant err-vehicle-unavailable (err u108))

;; Data Variables
(define-data-var next-vehicle-id uint u1)
(define-data-var next-booking-id uint u1)
(define-data-var platform-fee-percent uint u5) ;; 5% platform fee

;; Vehicle statuses: available, rented, maintenance
;; Booking statuses: pending, active, completed, cancelled, disputed

;; Data Maps
(define-map vehicles
  { vehicle-id: uint }
  {
    owner: principal,
    vehicle-type: (string-ascii 20),
    model: (string-ascii 50),
    hourly-rate: uint,
    mileage-rate: uint, ;; rate per mile/km
    deposit-required: uint,
    status: (string-ascii 20),
    total-bookings: uint
  }
)

(define-map bookings
  { booking-id: uint }
  {
    vehicle-id: uint,
    renter: principal,
    owner: principal,
    rental-hours: uint,
    start-time: uint,
    end-time: uint,
    start-odometer: uint,
    end-odometer: uint,
    base-payment: uint,
    mileage-payment: uint,
    penalty-amount: uint,
    total-paid: uint,
    deposit-amount: uint,
    status: (string-ascii 20)
  }
)

(define-map disputes
  { booking-id: uint }
  {
    raised-by: principal,
    reason: (string-ascii 200),
    resolved: bool,
    resolution: (string-ascii 200)
  }
)

;; Public Functions

;; Register a new vehicle for sharing
(define-public (register-vehicle 
    (vehicle-type (string-ascii 20))
    (model (string-ascii 50))
    (hourly-rate uint)
    (mileage-rate uint)
    (deposit-required uint))
  (let
    (
      (vehicle-id (var-get next-vehicle-id))
    )
    (asserts! (> hourly-rate u0) err-invalid-params)
    (asserts! (> deposit-required u0) err-invalid-params)
    (map-set vehicles
      { vehicle-id: vehicle-id }
      {
        owner: tx-sender,
        vehicle-type: vehicle-type,
        model: model,
        hourly-rate: hourly-rate,
        mileage-rate: mileage-rate,
        deposit-required: deposit-required,
        status: "available",
        total-bookings: u0
      }
    )
    (var-set next-vehicle-id (+ vehicle-id u1))
    (ok vehicle-id)
  )
)

;; Create a booking for a vehicle
(define-public (create-booking (vehicle-id uint) (rental-hours uint))
  (let
    (
      (vehicle (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) err-not-found))
      (booking-id (var-get next-booking-id))
      (base-payment (* (get hourly-rate vehicle) rental-hours))
      (deposit (get deposit-required vehicle))
      (total-required (+ base-payment deposit))
    )
    (asserts! (is-eq (get status vehicle) "available") err-vehicle-unavailable)
    (asserts! (> rental-hours u0) err-invalid-params)
    (asserts! (not (is-eq tx-sender (get owner vehicle))) err-unauthorized)
    
    ;; Transfer payment and deposit to contract
    (try! (stx-transfer? total-required tx-sender (as-contract tx-sender)))
    
    ;; Create booking
    (map-set bookings
      { booking-id: booking-id }
      {
        vehicle-id: vehicle-id,
        renter: tx-sender,
        owner: (get owner vehicle),
        rental-hours: rental-hours,
        start-time: u0,
        end-time: u0,
        start-odometer: u0,
        end-odometer: u0,
        base-payment: base-payment,
        mileage-payment: u0,
        penalty-amount: u0,
        total-paid: total-required,
        deposit-amount: deposit,
        status: "pending"
      }
    )
    
    ;; Update vehicle status
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle { status: "rented", total-bookings: (+ (get total-bookings vehicle) u1) })
    )
    
    (var-set next-booking-id (+ booking-id u1))
    (ok booking-id)
  )
)

;; Start a rental session
(define-public (start-rental (booking-id uint) (start-odometer uint))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner booking)) err-unauthorized)
    (asserts! (is-eq (get status booking) "pending") err-invalid-status)
    (asserts! (> start-odometer u0) err-invalid-params)
    
    (map-set bookings
      { booking-id: booking-id }
      (merge booking {
        start-time: stacks-block-height,
        start-odometer: start-odometer,
        status: "active"
      })
    )
    (ok true)
  )
)

;; Complete a rental and calculate final charges
(define-public (complete-rental (booking-id uint) (end-odometer uint))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
      (vehicle (unwrap! (map-get? vehicles { vehicle-id: (get vehicle-id booking) }) err-not-found))
      (miles-driven (if (> end-odometer (get start-odometer booking))
                       (- end-odometer (get start-odometer booking))
                       u0))
      (mileage-fee (* miles-driven (get mileage-rate vehicle)))
      (blocks-elapsed (- stacks-block-height (get start-time booking)))
      (hours-elapsed (/ blocks-elapsed u10)) ;; Assuming ~10 blocks per hour
      (late-hours (if (> hours-elapsed (get rental-hours booking))
                     (- hours-elapsed (get rental-hours booking))
                     u0))
      (penalty (if (> late-hours u0)
                  (* late-hours (* (get hourly-rate vehicle) u2)) ;; 2x rate for late hours
                  u0))
      (total-charges (+ mileage-fee penalty))
      (platform-fee (/ (* (get base-payment booking) (var-get platform-fee-percent)) u100))
      (owner-payment (- (get base-payment booking) platform-fee))
      (final-charges (+ owner-payment mileage-fee))
      (deposit-refund (if (>= (get deposit-amount booking) (+ penalty total-charges))
                         (- (get deposit-amount booking) penalty)
                         u0))
    )
    (asserts! (or (is-eq tx-sender (get owner booking)) (is-eq tx-sender (get renter booking))) err-unauthorized)
    (asserts! (is-eq (get status booking) "active") err-invalid-status)
    (asserts! (>= end-odometer (get start-odometer booking)) err-invalid-params)
    
    ;; Transfer payment to owner
    (try! (as-contract (stx-transfer? final-charges tx-sender (get owner booking))))
    
    ;; Refund remaining deposit to renter
    (if (> deposit-refund u0)
      (try! (as-contract (stx-transfer? deposit-refund tx-sender (get renter booking))))
      true
    )
    
    ;; Update booking
    (map-set bookings
      { booking-id: booking-id }
      (merge booking {
        end-time: stacks-block-height,
        end-odometer: end-odometer,
        mileage-payment: mileage-fee,
        penalty-amount: penalty,
        status: "completed"
      })
    )
    
    ;; Update vehicle status
    (map-set vehicles
      { vehicle-id: (get vehicle-id booking) }
      (merge vehicle { status: "available" })
    )
    
    (ok { total-charges: total-charges, deposit-refund: deposit-refund })
  )
)

;; Cancel a booking (only before it starts)
(define-public (cancel-booking (booking-id uint))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
      (vehicle (unwrap! (map-get? vehicles { vehicle-id: (get vehicle-id booking) }) err-not-found))
      (cancellation-fee (/ (get base-payment booking) u10)) ;; 10% cancellation fee
      (refund-amount (- (get total-paid booking) cancellation-fee))
    )
    (asserts! (is-eq tx-sender (get renter booking)) err-unauthorized)
    (asserts! (is-eq (get status booking) "pending") err-invalid-status)
    
    ;; Refund minus cancellation fee
    (try! (as-contract (stx-transfer? refund-amount tx-sender (get renter booking))))
    
    ;; Send cancellation fee to owner
    (try! (as-contract (stx-transfer? cancellation-fee tx-sender (get owner booking))))
    
    ;; Update booking status
    (map-set bookings
      { booking-id: booking-id }
      (merge booking { status: "cancelled" })
    )
    
    ;; Update vehicle status
    (map-set vehicles
      { vehicle-id: (get vehicle-id booking) }
      (merge vehicle { status: "available" })
    )
    
    (ok refund-amount)
  )
)

;; Raise a dispute
(define-public (raise-dispute (booking-id uint) (reason (string-ascii 200)))
  (let
    (
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
    )
    (asserts! (or (is-eq tx-sender (get owner booking)) (is-eq tx-sender (get renter booking))) err-unauthorized)
    (asserts! (is-none (map-get? disputes { booking-id: booking-id })) err-already-exists)
    
    (map-set disputes
      { booking-id: booking-id }
      {
        raised-by: tx-sender,
        reason: reason,
        resolved: false,
        resolution: ""
      }
    )
    
    (map-set bookings
      { booking-id: booking-id }
      (merge booking { status: "disputed" })
    )
    
    (ok true)
  )
)

;; Resolve dispute (owner only)
(define-public (resolve-dispute (booking-id uint) (resolution (string-ascii 200)) (refund-to-renter uint))
  (let
    (
      (dispute (unwrap! (map-get? disputes { booking-id: booking-id }) err-not-found))
      (booking (unwrap! (map-get? bookings { booking-id: booking-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (get resolved dispute)) err-invalid-status)
    
    ;; Process refund if specified
    (if (> refund-to-renter u0)
      (try! (as-contract (stx-transfer? refund-to-renter tx-sender (get renter booking))))
      true
    )
    
    (map-set disputes
      { booking-id: booking-id }
      (merge dispute {
        resolved: true,
        resolution: resolution
      })
    )
    
    (ok true)
  )
)

;; Update vehicle status (owner only)
(define-public (update-vehicle-status (vehicle-id uint) (new-status (string-ascii 20)))
  (let
    (
      (vehicle (unwrap! (map-get? vehicles { vehicle-id: vehicle-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner vehicle)) err-unauthorized)
    
    (map-set vehicles
      { vehicle-id: vehicle-id }
      (merge vehicle { status: new-status })
    )
    (ok true)
  )
)

;; Read-only Functions

(define-read-only (get-vehicle (vehicle-id uint))
  (map-get? vehicles { vehicle-id: vehicle-id })
)

(define-read-only (get-booking (booking-id uint))
  (map-get? bookings { booking-id: booking-id })
)

(define-read-only (get-dispute (booking-id uint))
  (map-get? disputes { booking-id: booking-id })
)

(define-read-only (get-next-vehicle-id)
  (ok (var-get next-vehicle-id))
)

(define-read-only (get-next-booking-id)
  (ok (var-get next-booking-id))
)

(define-read-only (get-platform-fee)
  (ok (var-get platform-fee-percent))
)

