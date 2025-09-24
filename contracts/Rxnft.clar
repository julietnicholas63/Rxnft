(define-non-fungible-token prescription-nft uint)

(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-token-owner (err u101))
(define-constant err-token-not-found (err u102))
(define-constant err-not-authorized (err u103))
(define-constant err-already-filled (err u104))
(define-constant err-prescription-expired (err u105))
(define-constant err-invalid-refills (err u106))
(define-constant err-insurance-not-found (err u107))
(define-constant err-coverage-insufficient (err u108))
(define-constant err-claim-already-processed (err u109))
(define-constant err-invalid-copayment (err u110))
(define-constant err-claim-not-found (err u111))
(define-constant err-insurance-expired (err u112))
(define-constant err-drug-interaction (err u113))
(define-constant err-analytics-not-found (err u114))
(define-constant err-invalid-severity (err u115))

(define-data-var token-id-nonce uint u1)
(define-data-var claim-id-nonce uint u1)
(define-data-var analytics-id-nonce uint u1)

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
(define-map authorized-insurers principal bool)

(define-map insurance-policies
  principal
  {
    policy-holder: principal,
    insurer: principal,
    coverage-percentage: uint,
    deductible: uint,
    copayment: uint,
    annual-limit: uint,
    used-amount: uint,
    policy-start: uint,
    policy-end: uint,
    active: bool
  }
)

(define-map medication-coverage
  {insurer: principal, medication: (string-ascii 100)}
  {
    covered: bool,
    coverage-percentage: uint,
    max-quantity: uint,
    requires-preauth: bool
  }
)

(define-map insurance-claims
  uint
  {
    claim-id: uint,
    prescription-id: uint,
    policy-holder: principal,
    insurer: principal,
    pharmacy: principal,
    total-cost: uint,
    covered-amount: uint,
    copayment-amount: uint,
    claim-date: uint,
    processed: bool,
    approved: bool,
    processed-date: (optional uint)
  }
)

(define-map preauthorizations
  {prescription-id: uint, insurer: principal}
  {
    authorized: bool,
    auth-date: uint,
    expiry-date: uint,
    notes: (string-ascii 200)
  }
)

;; Drug interaction tracking
(define-map drug-interactions
  {drug-a: (string-ascii 100), drug-b: (string-ascii 100)}
  {
    severity: uint, ;; 1=mild, 2=moderate, 3=severe
    description: (string-ascii 200),
    reported-date: uint,
    reporter: principal
  }
)

;; Patient medication history
(define-map patient-medication-history
  {patient: principal, medication: (string-ascii 100)}
  {
    first-prescribed: uint,
    last-prescribed: uint,
    total-prescriptions: uint,
    active-prescriptions: uint,
    adverse-reactions: (list 5 (string-ascii 100))
  }
)

;; Prescription analytics
(define-map prescription-analytics
  uint
  {
    analytics-id: uint,
    patient: principal,
    medication: (string-ascii 100),
    prescribing-doctor: principal,
    prescription-date: uint,
    interaction-flags: (list 10 (string-ascii 100)),
    safety-score: uint, ;; 1-100, higher is safer
    notes: (string-ascii 300)
  }
)

;; Doctor prescription patterns
(define-map doctor-prescription-stats
  principal
  {
    total-prescriptions: uint,
    unique-medications: uint,
    interaction-warnings: uint,
    safety-rating: uint,
    last-updated: uint
  }
)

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

(define-public (add-authorized-insurer (insurer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-set authorized-insurers insurer true))
  )
)

(define-public (remove-authorized-insurer (insurer principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (ok (map-delete authorized-insurers insurer))
  )
)

(define-public (create-insurance-policy
  (policy-holder principal)
  (coverage-percentage uint)
  (deductible uint)
  (copayment uint)
  (annual-limit uint)
  (policy-start uint)
  (policy-end uint))
  (begin
    (asserts! (default-to false (map-get? authorized-insurers tx-sender)) err-not-authorized)
    (asserts! (<= coverage-percentage u100) err-invalid-copayment)
    (map-set insurance-policies policy-holder
      {
        policy-holder: policy-holder,
        insurer: tx-sender,
        coverage-percentage: coverage-percentage,
        deductible: deductible,
        copayment: copayment,
        annual-limit: annual-limit,
        used-amount: u0,
        policy-start: policy-start,
        policy-end: policy-end,
        active: true
      }
    )
    (ok true)
  )
)

(define-public (update-medication-coverage
  (medication (string-ascii 100))
  (covered bool)
  (coverage-percentage uint)
  (max-quantity uint)
  (requires-preauth bool))
  (begin
    (asserts! (default-to false (map-get? authorized-insurers tx-sender)) err-not-authorized)
    (asserts! (<= coverage-percentage u100) err-invalid-copayment)
    (map-set medication-coverage {insurer: tx-sender, medication: medication}
      {
        covered: covered,
        coverage-percentage: coverage-percentage,
        max-quantity: max-quantity,
        requires-preauth: requires-preauth
      }
    )
    (ok true)
  )
)

(define-public (request-preauthorization
  (prescription-id uint)
  (insurer principal)
  (notes (string-ascii 200)))
  (let
    (
      (prescription (unwrap! (map-get? prescription-data prescription-id) err-token-not-found))
      (current-time stacks-block-height)
    )
    (asserts! (is-eq tx-sender (get doctor prescription)) err-not-authorized)
    (asserts! (default-to false (map-get? authorized-insurers insurer)) err-insurance-not-found)
    (map-set preauthorizations {prescription-id: prescription-id, insurer: insurer}
      {
        authorized: false,
        auth-date: current-time,
        expiry-date: (+ current-time u1440),
        notes: notes
      }
    )
    (ok true)
  )
)

(define-public (approve-preauthorization
  (prescription-id uint)
  (requester principal)
  (expiry-date uint))
  (let
    (
      (current-time stacks-block-height)
      (preauth-key {prescription-id: prescription-id, insurer: tx-sender})
      (existing-preauth (unwrap! (map-get? preauthorizations preauth-key) err-not-authorized))
    )
    (asserts! (default-to false (map-get? authorized-insurers tx-sender)) err-not-authorized)
    (asserts! (> expiry-date current-time) err-insurance-expired)
    (map-set preauthorizations preauth-key
      (merge existing-preauth {
        authorized: true,
        expiry-date: expiry-date
      })
    )
    (ok true)
  )
)

(define-public (verify-insurance-coverage
  (prescription-id uint)
  (policy-holder principal)
  (total-cost uint))
  (let
    (
      (prescription (unwrap! (map-get? prescription-data prescription-id) err-token-not-found))
      (policy (unwrap! (map-get? insurance-policies policy-holder) err-insurance-not-found))
      (current-time stacks-block-height)
      (medication (get medication prescription))
      (coverage-key {insurer: (get insurer policy), medication: medication})
      (med-coverage (map-get? medication-coverage coverage-key))
    )
    (asserts! (get active policy) err-insurance-expired)
    (asserts! (and (>= current-time (get policy-start policy)) (<= current-time (get policy-end policy))) err-insurance-expired)
    (asserts! (is-some med-coverage) err-coverage-insufficient)
    (let
      (
        (coverage-info (unwrap-panic med-coverage))
        (coverage-percent (if (get covered coverage-info) (get coverage-percentage coverage-info) u0))
        (covered-amount (/ (* total-cost coverage-percent) u100))
        (remaining-limit (- (get annual-limit policy) (get used-amount policy)))
        (final-covered (if (> covered-amount remaining-limit) remaining-limit covered-amount))
        (copayment-amount (+ (get copayment policy) (- total-cost final-covered)))
      )
      (asserts! (> final-covered u0) err-coverage-insufficient)
      (ok {
        covered-amount: final-covered,
        copayment-amount: copayment-amount,
        requires-preauth: (get requires-preauth coverage-info)
      })
    )
  )
)

(define-public (submit-insurance-claim
  (prescription-id uint)
  (policy-holder principal)
  (total-cost uint)
  (covered-amount uint)
  (copayment-amount uint))
  (let
    (
      (claim-id (var-get claim-id-nonce))
      (prescription (unwrap! (map-get? prescription-data prescription-id) err-token-not-found))
      (policy (unwrap! (map-get? insurance-policies policy-holder) err-insurance-not-found))
      (current-time stacks-block-height)
    )
    (asserts! (default-to false (map-get? authorized-pharmacies tx-sender)) err-not-authorized)
    (asserts! (get filled prescription) err-not-authorized)
    (asserts! (is-eq policy-holder (get patient prescription)) err-not-authorized)
    (asserts! (is-eq (some tx-sender) (get pharmacy prescription)) err-not-authorized)
    (map-set insurance-claims claim-id
      {
        claim-id: claim-id,
        prescription-id: prescription-id,
        policy-holder: policy-holder,
        insurer: (get insurer policy),
        pharmacy: tx-sender,
        total-cost: total-cost,
        covered-amount: covered-amount,
        copayment-amount: copayment-amount,
        claim-date: current-time,
        processed: false,
        approved: false,
        processed-date: none
      }
    )
    (var-set claim-id-nonce (+ claim-id u1))
    (ok claim-id)
  )
)

(define-public (process-insurance-claim
  (claim-id uint)
  (approved bool))
  (let
    (
      (claim (unwrap! (map-get? insurance-claims claim-id) err-claim-not-found))
      (current-time stacks-block-height)
      (policy-holder (get policy-holder claim))
      (existing-policy (unwrap! (map-get? insurance-policies policy-holder) err-insurance-not-found))
    )
    (asserts! (is-eq tx-sender (get insurer claim)) err-not-authorized)
    (asserts! (not (get processed claim)) err-claim-already-processed)
    (map-set insurance-claims claim-id
      (merge claim {
        processed: true,
        approved: approved,
        processed-date: (some current-time)
      })
    )
    (if approved
      (map-set insurance-policies policy-holder
        (merge existing-policy {
          used-amount: (+ (get used-amount existing-policy) (get covered-amount claim))
        })
      )
      true
    )
    (ok approved)
  )
)

(define-public (deactivate-insurance-policy (policy-holder principal))
  (let
    (
      (policy (unwrap! (map-get? insurance-policies policy-holder) err-insurance-not-found))
    )
    (asserts! (is-eq tx-sender (get insurer policy)) err-not-authorized)
    (map-set insurance-policies policy-holder
      (merge policy {active: false})
    )
    (ok true)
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

;; Analytics and Drug Interaction Functions

(define-public (report-drug-interaction
  (drug-a (string-ascii 100))
  (drug-b (string-ascii 100))
  (severity uint)
  (description (string-ascii 200)))
  (let
    (
      (current-time stacks-block-height)
      (interaction-key {drug-a: drug-a, drug-b: drug-b})
      (reverse-key {drug-a: drug-b, drug-b: drug-a})
    )
    (asserts! (default-to false (map-get? authorized-doctors tx-sender)) err-not-authorized)
    (asserts! (and (>= severity u1) (<= severity u3)) err-invalid-severity)
    (map-set drug-interactions interaction-key
      {
        severity: severity,
        description: description,
        reported-date: current-time,
        reporter: tx-sender
      }
    )
    (map-set drug-interactions reverse-key
      {
        severity: severity,
        description: description,
        reported-date: current-time,
        reporter: tx-sender
      }
    )
    (ok true)
  )
)

(define-private (check-drug-interactions (patient principal) (new-medication (string-ascii 100)))
  (let
    (
      (current-meds (get-patient-active-medications patient))
      (interactions (filter-drug-interactions new-medication current-meds))
    )
    interactions
  )
)

(define-private (get-patient-active-medications (patient principal))
  (list "aspirin" "metformin" "lisinopril") ;; Simplified for demo
)

(define-private (filter-drug-interactions (medication (string-ascii 100)) (med-list (list 20 (string-ascii 100))))
  (fold check-single-interaction med-list (list))
)

(define-private (check-single-interaction (med (string-ascii 100)) (acc (list 10 (string-ascii 100))))
  (let
    (
      (interaction-key {drug-a: "new-med", drug-b: med}) ;; Simplified
    )
    (if (is-some (map-get? drug-interactions interaction-key))
      (unwrap-panic (as-max-len? (append acc med) u10))
      acc
    )
  )
)

(define-public (update-patient-medication-history
  (patient principal)
  (medication (string-ascii 100)))
  (let
    (
      (current-time stacks-block-height)
      (history-key {patient: patient, medication: medication})
      (existing-history (map-get? patient-medication-history history-key))
    )
    (asserts! (default-to false (map-get? authorized-doctors tx-sender)) err-not-authorized)
    (match existing-history
      history
        (map-set patient-medication-history history-key
          (merge history {
            last-prescribed: current-time,
            total-prescriptions: (+ (get total-prescriptions history) u1),
            active-prescriptions: (+ (get active-prescriptions history) u1)
          })
        )
      (map-set patient-medication-history history-key
        {
          first-prescribed: current-time,
          last-prescribed: current-time,
          total-prescriptions: u1,
          active-prescriptions: u1,
          adverse-reactions: (list)
        }
      )
    )
    (ok true)
  )
)

(define-public (create-prescription-analytics
  (patient principal)
  (medication (string-ascii 100))
  (prescribing-doctor principal))
  (let
    (
      (analytics-id (var-get analytics-id-nonce))
      (current-time stacks-block-height)
      (interactions (check-drug-interactions patient medication))
      (safety-score (calculate-safety-score interactions))
    )
    (asserts! (default-to false (map-get? authorized-doctors tx-sender)) err-not-authorized)
    (map-set prescription-analytics analytics-id
      {
        analytics-id: analytics-id,
        patient: patient,
        medication: medication,
        prescribing-doctor: prescribing-doctor,
        prescription-date: current-time,
        interaction-flags: interactions,
        safety-score: safety-score,
        notes: "Automated analysis generated"
      }
    )
    (var-set analytics-id-nonce (+ analytics-id u1))
    (unwrap! (update-doctor-stats prescribing-doctor interactions) err-analytics-not-found)
    (ok analytics-id)
  )
)

(define-private (calculate-safety-score (interactions (list 10 (string-ascii 100))))
  (let
    (
      (interaction-count (len interactions))
    )
    (if (is-eq interaction-count u0)
      u100
      (if (<= interaction-count u2)
        u75
        (if (<= interaction-count u5)
          u50
          u25
        )
      )
    )
  )
)

(define-private (update-doctor-stats (doctor principal) (interactions (list 10 (string-ascii 100))))
  (let
    (
      (current-time stacks-block-height)
      (existing-stats (map-get? doctor-prescription-stats doctor))
      (interaction-count (len interactions))
    )
    (match existing-stats
      stats
        (map-set doctor-prescription-stats doctor
          (merge stats {
            total-prescriptions: (+ (get total-prescriptions stats) u1),
            interaction-warnings: (+ (get interaction-warnings stats) interaction-count),
            last-updated: current-time
          })
        )
      (map-set doctor-prescription-stats doctor
        {
          total-prescriptions: u1,
          unique-medications: u1,
          interaction-warnings: interaction-count,
          safety-rating: u100,
          last-updated: current-time
        }
      )
    )
    (ok true)
  )
)

(define-public (add-adverse-reaction
  (patient principal)
  (medication (string-ascii 100))
  (reaction (string-ascii 100)))
  (let
    (
      (history-key {patient: patient, medication: medication})
      (existing-history (unwrap! (map-get? patient-medication-history history-key) err-analytics-not-found))
      (current-reactions (get adverse-reactions existing-history))
    )
    (asserts! (default-to false (map-get? authorized-doctors tx-sender)) err-not-authorized)
    (map-set patient-medication-history history-key
      (merge existing-history {
        adverse-reactions: (unwrap-panic (as-max-len? (append current-reactions reaction) u5))
      })
    )
    (ok true)
  )
)

;; Read-only functions for analytics

(define-read-only (get-drug-interaction (drug-a (string-ascii 100)) (drug-b (string-ascii 100)))
  (map-get? drug-interactions {drug-a: drug-a, drug-b: drug-b})
)

(define-read-only (get-patient-medication-history (patient principal) (medication (string-ascii 100)))
  (map-get? patient-medication-history {patient: patient, medication: medication})
)

(define-read-only (get-prescription-analytics (analytics-id uint))
  (map-get? prescription-analytics analytics-id)
)

(define-read-only (get-doctor-prescription-stats (doctor principal))
  (map-get? doctor-prescription-stats doctor)
)

(define-read-only (get-last-analytics-id)
  (- (var-get analytics-id-nonce) u1)
)

(define-read-only (check-medication-safety (patient principal) (medication (string-ascii 100)))
  (let
    (
      (interactions (check-drug-interactions patient medication))
      (safety-score (calculate-safety-score interactions))
    )
    {
      interaction-count: (len interactions),
      safety-score: safety-score,
      recommendation: (if (> safety-score u75) "safe" (if (> safety-score u50) "caution" "review-required"))
    }
  )
)
