(define-non-fungible-token prescription-nft uint)

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-token-not-found (err u102))
(define-constant err-not-authorized (err u103))
(define-constant err-already-filled (err u104))
(define-constant err-prescription-expired (err u105))
(define-constant err-invalid-refills (err u106))

(define-data-var token-id-nonce uint u1)

(define-map prescription-data
  uint
  {
    patient: principal,
    doctor: principal,
    medication: (string-ascii 100),
    dosage: (string-ascii 50),
    quantity: uint,
    refills-remaining: uint,
    issue-date: uint,
    expiry-date: uint,
    filled: bool,
    pharmacy: (optional principal)
  }
)

(define-map authorized-doctors principal bool)
(define-map authorized-pharmacies principal bool)

(define-public (add-authorized-doctor (doctor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-doctors doctor true))
  )
)

(define-public (add-authorized-pharmacy (pharmacy principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-pharmacies pharmacy true))
  )
)

(define-public (remove-authorized-doctor (doctor principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-doctors doctor))
  )
)

(define-public (remove-authorized-pharmacy (pharmacy principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-pharmacies pharmacy))
  )
)

(define-public (issue-prescription 
  (patient principal)
  (medication (string-ascii 100))
  (dosage (string-ascii 50))
  (quantity uint)
  (refills uint)
  (expiry-date uint))
  (let
    (
      (token-id (var-get token-id-nonce))
      (current-time stacks-block-height)
    )
    (asserts! (default-to false (map-get? authorized-doctors tx-sender)) err-not-authorized)
    (asserts! (> expiry-date current-time) err-prescription-expired)
    (try! (nft-mint? prescription-nft token-id patient))
    (map-set prescription-data token-id
      {
        patient: patient,
        doctor: tx-sender,
        medication: medication,
        dosage: dosage,
        quantity: quantity,
        refills-remaining: refills,
        issue-date: current-time,
        expiry-date: expiry-date,
        filled: false,
        pharmacy: none
      }
    )
    (var-set token-id-nonce (+ token-id u1))
    (ok token-id)
  )
)

(define-public (fill-prescription (token-id uint))
  (let
    (
      (prescription (unwrap! (map-get? prescription-data token-id) err-token-not-found))
      (current-time stacks-block-height)
    )
    (asserts! (default-to false (map-get? authorized-pharmacies tx-sender)) err-not-authorized)
    (asserts! (not (get filled prescription)) err-already-filled)
    (asserts! (> (get expiry-date prescription) current-time) err-prescription-expired)
    (map-set prescription-data token-id
      (merge prescription {
        filled: true,
        pharmacy: (some tx-sender)
      })
    )
    (ok true)
  )
)

(define-public (refill-prescription (token-id uint))
  (let
    (
      (prescription (unwrap! (map-get? prescription-data token-id) err-token-not-found))
      (current-time stacks-block-height)
      (current-refills (get refills-remaining prescription))
    )
    (asserts! (default-to false (map-get? authorized-pharmacies tx-sender)) err-not-authorized)
    (asserts! (get filled prescription) err-not-authorized)
    (asserts! (> current-refills u0) err-invalid-refills)
    (asserts! (> (get expiry-date prescription) current-time) err-prescription-expired)
    (map-set prescription-data token-id
      (merge prescription {
        refills-remaining: (- current-refills u1)
      })
    )
    (ok (- current-refills u1))
  )
)

(define-public (transfer-prescription (token-id uint) (sender principal) (recipient principal))
  (begin
    (asserts! (is-eq tx-sender sender) err-not-token-owner)
    (nft-transfer? prescription-nft token-id sender recipient)
  )
)

(define-public (cancel-prescription (token-id uint))
  (let
    (
      (prescription (unwrap! (map-get? prescription-data token-id) err-token-not-found))
    )
    (asserts! (is-eq tx-sender (get doctor prescription)) err-not-authorized)
    (asserts! (not (get filled prescription)) err-already-filled)
    (map-delete prescription-data token-id)
    (ok true)
  )
)

(define-read-only (get-prescription-data (token-id uint))
  (map-get? prescription-data token-id)
)

(define-read-only (get-prescription-owner (token-id uint))
  (nft-get-owner? prescription-nft token-id)
)

(define-read-only (is-authorized-doctor (doctor principal))
  (default-to false (map-get? authorized-doctors doctor))
)

(define-read-only (is-authorized-pharmacy (pharmacy principal))
  (default-to false (map-get? authorized-pharmacies pharmacy))
)

(define-read-only (get-last-token-id)
  (- (var-get token-id-nonce) u1)
)

(define-read-only (is-prescription-valid (token-id uint))
  (match (map-get? prescription-data token-id)
    prescription (and 
      (> (get expiry-date prescription) stacks-block-height)
      (not (get filled prescription))
    )
    false
  )
)

(define-read-only (can-refill (token-id uint))
  (match (map-get? prescription-data token-id)
    prescription (and
      (get filled prescription)
      (> (get refills-remaining prescription) u0)
      (> (get expiry-date prescription) stacks-block-height)
    )
    false
  )
)

(define-read-only (get-prescription-status (token-id uint))
  (match (map-get? prescription-data token-id)
    prescription 
      (if (> stacks-block-height (get expiry-date prescription))
        "expired"
        (if (get filled prescription)
          "filled"
          "active"
        )
      )
    "not-found"
  )
)