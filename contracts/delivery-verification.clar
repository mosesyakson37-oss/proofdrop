;; ProofDrop - Blockchain Delivery Verification System
;; A decentralized delivery verification system with cryptographic proof submission

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-invalid-status (err u103))
(define-constant err-already-exists (err u104))
(define-constant err-insufficient-escrow (err u105))
(define-constant err-transfer-failed (err u106))
(define-constant err-invalid-proof (err u107))
(define-constant err-delivery-not-complete (err u108))
(define-constant err-already-confirmed (err u109))
(define-constant err-already-disputed (err u110))
(define-constant err-no-carrier-assigned (err u111))

;; Delivery status codes
(define-constant status-pending u0)
(define-constant status-carrier-assigned u1)
(define-constant status-in-transit u2)
(define-constant status-delivered u3)
(define-constant status-confirmed u4)
(define-constant status-disputed u5)
(define-constant status-cancelled u6)

;; Data Variables
(define-data-var package-counter uint u0)
(define-data-var platform-fee-percentage uint u2) ;; 2% platform fee
(define-data-var total-deliveries-completed uint u0)
(define-data-var total-escrow-held uint u0)

;; Data Maps

;; Main package delivery records
(define-map packages
  { package-id: uint }
  {
    sender: principal,
    recipient: principal,
    carrier: (optional principal),
    status: uint,
    escrow-amount: uint,
    delivery-metadata-hash: (string-ascii 256),
    proof-hash: (optional (string-ascii 256)),
    delivery-notes: (optional (string-utf8 500)),
    created-at: uint,
    assigned-at: (optional uint),
    delivered-at: (optional uint),
    confirmed-at: (optional uint),
    disputed-at: (optional uint),
    dispute-reason: (optional (string-utf8 500))
  }
)

;; Carrier reputation and statistics
(define-map carrier-stats
  { carrier: principal }
  {
    total-deliveries: uint,
    successful-deliveries: uint,
    disputed-deliveries: uint,
    total-earned: uint,
    is-active: bool
  }
)

;; Sender statistics
(define-map sender-stats
  { sender: principal }
  {
    total-packages-sent: uint,
    total-spent: uint,
    active-packages: uint
  }
)

;; Recipient delivery history
(define-map recipient-stats
  { recipient: principal }
  {
    total-packages-received: uint,
    total-confirmed: uint,
    total-disputed: uint
  }
)

;; Authorized carriers list
(define-map authorized-carriers
  { carrier: principal }
  { authorized: bool, authorized-at: uint }
)

;; Package tracking events
(define-map package-events
  { package-id: uint, event-index: uint }
  {
    event-type: (string-ascii 50),
    actor: principal,
    timestamp: uint,
    notes: (optional (string-utf8 256))
  }
)

;; Event counter per package
(define-map package-event-counter
  { package-id: uint }
  { count: uint }
)

;; Read-only functions

(define-read-only (get-package (package-id uint))
  (map-get? packages { package-id: package-id })
)

(define-read-only (get-carrier-stats (carrier principal))
  (map-get? carrier-stats { carrier: carrier })
)

(define-read-only (get-sender-stats (sender principal))
  (map-get? sender-stats { sender: sender })
)

(define-read-only (get-recipient-stats (recipient principal))
  (map-get? recipient-stats { recipient: recipient })
)

(define-read-only (is-carrier-authorized (carrier principal))
  (match (map-get? authorized-carriers { carrier: carrier })
    entry (get authorized entry)
    false
  )
)

(define-read-only (get-package-counter)
  (var-get package-counter)
)

(define-read-only (get-total-deliveries)
  (var-get total-deliveries-completed)
)

(define-read-only (get-platform-fee-percentage)
  (var-get platform-fee-percentage)
)

(define-read-only (get-total-escrow-held)
  (var-get total-escrow-held)
)

(define-read-only (get-package-event (package-id uint) (event-index uint))
  (map-get? package-events { package-id: package-id, event-index: event-index })
)

(define-read-only (get-package-event-count (package-id uint))
  (default-to { count: u0 } (map-get? package-event-counter { package-id: package-id }))
)

;; Private helper functions

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-private (add-package-event (package-id uint) (event-type (string-ascii 50)) (actor principal) (notes (optional (string-utf8 256))))
  (begin
    (let
      (
        (current-count (get count (get-package-event-count package-id)))
        (new-count (+ current-count u1))
      )
      (map-set package-events
        { package-id: package-id, event-index: current-count }
        {
          event-type: event-type,
          actor: actor,
          timestamp: stacks-block-height,
          notes: notes
        }
      )
      (map-set package-event-counter
        { package-id: package-id }
        { count: new-count }
      )
      true
    )
  )
)

;; Public functions

;; Register a new package for delivery
(define-public (register-package (recipient principal) (delivery-metadata-hash (string-ascii 256)) (escrow-amount uint))
  (let
    (
      (new-package-id (+ (var-get package-counter) u1))
      (sender tx-sender)
    )
    ;; Transfer escrow to contract if amount > 0
    (if (> escrow-amount u0)
      (begin
        (try! (stx-transfer? escrow-amount sender (as-contract tx-sender)))
        (var-set total-escrow-held (+ (var-get total-escrow-held) escrow-amount))
      )
      true
    )
    
    ;; Create package record
    (map-set packages
      { package-id: new-package-id }
      {
        sender: sender,
        recipient: recipient,
        carrier: none,
        status: status-pending,
        escrow-amount: escrow-amount,
        delivery-metadata-hash: delivery-metadata-hash,
        proof-hash: none,
        delivery-notes: none,
        created-at: stacks-block-height,
        assigned-at: none,
        delivered-at: none,
        confirmed-at: none,
        disputed-at: none,
        dispute-reason: none
      }
    )
    
    ;; Update sender stats
    (map-set sender-stats
      { sender: sender }
      (merge
        (default-to
          { total-packages-sent: u0, total-spent: u0, active-packages: u0 }
          (map-get? sender-stats { sender: sender })
        )
        {
          total-packages-sent: (+ u1 (default-to u0 (get total-packages-sent (map-get? sender-stats { sender: sender })))),
          active-packages: (+ u1 (default-to u0 (get active-packages (map-get? sender-stats { sender: sender }))))
        }
      )
    )
    
    ;; Add event
    (add-package-event new-package-id "package-registered" sender (some u"Package registered for delivery"))
    
    ;; Increment counter
    (var-set package-counter new-package-id)
    
    (ok new-package-id)
  )
)

;; Authorize a carrier
(define-public (authorize-carrier (carrier principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-carriers
      { carrier: carrier }
      { authorized: true, authorized-at: stacks-block-height }
    )
    ;; Initialize carrier stats if not exists
    (if (is-none (map-get? carrier-stats { carrier: carrier }))
      (map-set carrier-stats
        { carrier: carrier }
        {
          total-deliveries: u0,
          successful-deliveries: u0,
          disputed-deliveries: u0,
          total-earned: u0,
          is-active: true
        }
      )
      true
    )
    (ok true)
  )
)

;; Revoke carrier authorization
(define-public (revoke-carrier (carrier principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (map-set authorized-carriers
      { carrier: carrier }
      { authorized: false, authorized-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Assign carrier to package
(define-public (assign-carrier (package-id uint) (carrier principal))
  (let
    (
      (package (unwrap! (map-get? packages { package-id: package-id }) err-not-found))
      (sender (get sender package))
    )
    ;; Only sender or contract owner can assign carrier
    (asserts! (or (is-eq tx-sender sender) (is-eq tx-sender contract-owner)) err-unauthorized)
    (asserts! (is-eq (get status package) status-pending) err-invalid-status)
    (asserts! (is-carrier-authorized carrier) err-unauthorized)
    
    ;; Update package
    (map-set packages
      { package-id: package-id }
      (merge package {
        carrier: (some carrier),
        status: status-carrier-assigned,
        assigned-at: (some stacks-block-height)
      })
    )
    
    ;; Add event
    (add-package-event package-id "carrier-assigned" tx-sender (some u"Carrier assigned to package"))
    
    (ok true)
  )
)

;; Carrier marks package as in-transit
(define-public (mark-in-transit (package-id uint))
  (let
    (
      (package (unwrap! (map-get? packages { package-id: package-id }) err-not-found))
      (carrier (unwrap! (get carrier package) err-no-carrier-assigned))
    )
    (asserts! (is-eq tx-sender carrier) err-unauthorized)
    (asserts! (is-eq (get status package) status-carrier-assigned) err-invalid-status)
    
    ;; Update package status
    (map-set packages
      { package-id: package-id }
      (merge package { status: status-in-transit })
    )
    
    ;; Add event
    (add-package-event package-id "in-transit" tx-sender (some u"Package is in transit"))
    
    (ok true)
  )
)

;; Submit delivery proof
(define-public (submit-delivery-proof (package-id uint) (proof-hash (string-ascii 256)) (delivery-notes (string-utf8 500)))
  (let
    (
      (package (unwrap! (map-get? packages { package-id: package-id }) err-not-found))
      (carrier (unwrap! (get carrier package) err-no-carrier-assigned))
    )
    (asserts! (is-eq tx-sender carrier) err-unauthorized)
    (asserts! (or (is-eq (get status package) status-carrier-assigned) (is-eq (get status package) status-in-transit)) err-invalid-status)
    
    ;; Update package with delivery proof
    (map-set packages
      { package-id: package-id }
      (merge package {
        status: status-delivered,
        proof-hash: (some proof-hash),
        delivery-notes: (some delivery-notes),
        delivered-at: (some stacks-block-height)
      })
    )
    
    ;; Update carrier stats
    (map-set carrier-stats
      { carrier: carrier }
      (merge
        (default-to
          { total-deliveries: u0, successful-deliveries: u0, disputed-deliveries: u0, total-earned: u0, is-active: true }
          (map-get? carrier-stats { carrier: carrier })
        )
        { total-deliveries: (+ u1 (get total-deliveries (unwrap! (map-get? carrier-stats { carrier: carrier }) err-not-found))) }
      )
    )
    
    ;; Add event
    (add-package-event package-id "delivery-proof-submitted" tx-sender (some u"Delivery proof submitted by carrier"))
    
    (ok true)
  )
)

;; Recipient confirms delivery
(define-public (confirm-delivery (package-id uint))
  (let
    (
      (package (unwrap! (map-get? packages { package-id: package-id }) err-not-found))
      (recipient (get recipient package))
      (carrier (unwrap! (get carrier package) err-no-carrier-assigned))
      (sender (get sender package))
      (escrow-amount (get escrow-amount package))
    )
    (asserts! (is-eq tx-sender recipient) err-unauthorized)
    (asserts! (is-eq (get status package) status-delivered) err-invalid-status)
    
    ;; Update package status
    (map-set packages
      { package-id: package-id }
      (merge package {
        status: status-confirmed,
        confirmed-at: (some stacks-block-height)
      })
    )
    
    ;; Release escrow to carrier if amount > 0
    (if (> escrow-amount u0)
      (let
        (
          (platform-fee (calculate-platform-fee escrow-amount))
          (carrier-payment (- escrow-amount platform-fee))
        )
        (try! (as-contract (stx-transfer? carrier-payment tx-sender carrier)))
        (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
        (var-set total-escrow-held (- (var-get total-escrow-held) escrow-amount))
        
        ;; Update carrier earnings
        (map-set carrier-stats
          { carrier: carrier }
          (merge
            (unwrap! (map-get? carrier-stats { carrier: carrier }) err-not-found)
            {
              successful-deliveries: (+ u1 (get successful-deliveries (unwrap! (map-get? carrier-stats { carrier: carrier }) err-not-found))),
              total-earned: (+ carrier-payment (get total-earned (unwrap! (map-get? carrier-stats { carrier: carrier }) err-not-found)))
            }
          )
        )
      )
      true
    )
    
    ;; Update recipient stats
    (map-set recipient-stats
      { recipient: recipient }
      (merge
        (default-to
          { total-packages-received: u0, total-confirmed: u0, total-disputed: u0 }
          (map-get? recipient-stats { recipient: recipient })
        )
        {
          total-packages-received: (+ u1 (default-to u0 (get total-packages-received (map-get? recipient-stats { recipient: recipient })))),
          total-confirmed: (+ u1 (default-to u0 (get total-confirmed (map-get? recipient-stats { recipient: recipient }))))
        }
      )
    )
    
    ;; Update sender stats
    (map-set sender-stats
      { sender: sender }
      (merge
        (unwrap! (map-get? sender-stats { sender: sender }) err-not-found)
        {
          total-spent: (+ escrow-amount (get total-spent (unwrap! (map-get? sender-stats { sender: sender }) err-not-found))),
          active-packages: (- (get active-packages (unwrap! (map-get? sender-stats { sender: sender }) err-not-found)) u1)
        }
      )
    )
    
    ;; Increment total deliveries
    (var-set total-deliveries-completed (+ (var-get total-deliveries-completed) u1))
    
    ;; Add event
    (add-package-event package-id "delivery-confirmed" tx-sender (some u"Delivery confirmed by recipient"))
    
    (ok true)
  )
)

;; Recipient disputes delivery
(define-public (dispute-delivery (package-id uint) (dispute-reason (string-utf8 500)))
  (let
    (
      (package (unwrap! (map-get? packages { package-id: package-id }) err-not-found))
      (recipient (get recipient package))
      (carrier (unwrap! (get carrier package) err-no-carrier-assigned))
    )
    (asserts! (is-eq tx-sender recipient) err-unauthorized)
    (asserts! (is-eq (get status package) status-delivered) err-invalid-status)
    
    ;; Update package with dispute
    (map-set packages
      { package-id: package-id }
      (merge package {
        status: status-disputed,
        disputed-at: (some stacks-block-height),
        dispute-reason: (some dispute-reason)
      })
    )
    
    ;; Update carrier stats
    (map-set carrier-stats
      { carrier: carrier }
      (merge
        (unwrap! (map-get? carrier-stats { carrier: carrier }) err-not-found)
        { disputed-deliveries: (+ u1 (get disputed-deliveries (unwrap! (map-get? carrier-stats { carrier: carrier }) err-not-found))) }
      )
    )
    
    ;; Update recipient stats
    (map-set recipient-stats
      { recipient: recipient }
      (merge
        (default-to
          { total-packages-received: u0, total-confirmed: u0, total-disputed: u0 }
          (map-get? recipient-stats { recipient: recipient })
        )
        {
          total-packages-received: (+ u1 (default-to u0 (get total-packages-received (map-get? recipient-stats { recipient: recipient })))),
          total-disputed: (+ u1 (default-to u0 (get total-disputed (map-get? recipient-stats { recipient: recipient }))))
        }
      )
    )
    
    ;; Add event
    (add-package-event package-id "delivery-disputed" tx-sender (some u"Delivery disputed by recipient"))
    
    (ok true)
  )
)

;; Resolve dispute (contract owner only)
(define-public (resolve-dispute (package-id uint) (release-to-carrier bool))
  (let
    (
      (package (unwrap! (map-get? packages { package-id: package-id }) err-not-found))
      (carrier (unwrap! (get carrier package) err-no-carrier-assigned))
      (sender (get sender package))
      (escrow-amount (get escrow-amount package))
    )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (is-eq (get status package) status-disputed) err-invalid-status)
    
    ;; Update package status to confirmed
    (map-set packages
      { package-id: package-id }
      (merge package {
        status: status-confirmed,
        confirmed-at: (some stacks-block-height)
      })
    )
    
    ;; Handle escrow based on resolution
    (if (> escrow-amount u0)
      (if release-to-carrier
        (let
          (
            (platform-fee (calculate-platform-fee escrow-amount))
            (carrier-payment (- escrow-amount platform-fee))
          )
          (try! (as-contract (stx-transfer? carrier-payment tx-sender carrier)))
          (try! (as-contract (stx-transfer? platform-fee tx-sender contract-owner)))
          (var-set total-escrow-held (- (var-get total-escrow-held) escrow-amount))
          
          ;; Update carrier earnings
          (map-set carrier-stats
            { carrier: carrier }
            (merge
              (unwrap! (map-get? carrier-stats { carrier: carrier }) err-not-found)
              { total-earned: (+ carrier-payment (get total-earned (unwrap! (map-get? carrier-stats { carrier: carrier }) err-not-found))) }
            )
          )
        )
        (begin
          ;; Return escrow to sender
          (try! (as-contract (stx-transfer? escrow-amount tx-sender sender)))
          (var-set total-escrow-held (- (var-get total-escrow-held) escrow-amount))
        )
      )
      true
    )
    
    ;; Add event
    (add-package-event package-id "dispute-resolved" tx-sender 
      (if release-to-carrier 
        (some u"Dispute resolved in favor of carrier")
        (some u"Dispute resolved in favor of sender")
      )
    )
    
    (ok true)
  )
)

;; Cancel package (only if not yet delivered)
(define-public (cancel-package (package-id uint))
  (let
    (
      (package (unwrap! (map-get? packages { package-id: package-id }) err-not-found))
      (sender (get sender package))
      (escrow-amount (get escrow-amount package))
    )
    (asserts! (is-eq tx-sender sender) err-unauthorized)
    (asserts! (or (is-eq (get status package) status-pending) (is-eq (get status package) status-carrier-assigned)) err-invalid-status)
    
    ;; Update package status
    (map-set packages
      { package-id: package-id }
      (merge package { status: status-cancelled })
    )
    
    ;; Return escrow if exists
    (if (> escrow-amount u0)
      (begin
        (try! (as-contract (stx-transfer? escrow-amount tx-sender sender)))
        (var-set total-escrow-held (- (var-get total-escrow-held) escrow-amount))
      )
      true
    )
    
    ;; Update sender stats
    (map-set sender-stats
      { sender: sender }
      (merge
        (unwrap! (map-get? sender-stats { sender: sender }) err-not-found)
        { active-packages: (- (get active-packages (unwrap! (map-get? sender-stats { sender: sender }) err-not-found)) u1) }
      )
    )
    
    ;; Add event
    (add-package-event package-id "package-cancelled" tx-sender (some u"Package cancelled by sender"))
    
    (ok true)
  )
)

;; Update platform fee (owner only)
(define-public (set-platform-fee (new-fee-percentage uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= new-fee-percentage u10) err-invalid-status) ;; Max 10% fee
    (var-set platform-fee-percentage new-fee-percentage)
    (ok true)
  )
)

;; title: delivery-verification
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

