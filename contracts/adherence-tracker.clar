;; Prescription Adherence Tracker Contract
;; Enables patients to track medication adherence and set reminders

;; Error constants
(define-constant err-owner-only (err u200))
(define-constant err-not-authorized (err u201))
(define-constant err-reminder-not-found (err u202))
(define-constant err-invalid-frequency (err u203))
(define-constant err-prescription-not-found (err u204))
(define-constant err-already-logged-today (err u205))
(define-constant err-invalid-date (err u206))

;; Data variables
(define-data-var reminder-id-nonce uint u1)
(define-data-var adherence-log-id-nonce uint u1)

;; Reminder schedule for each prescription
(define-map medication-reminders
  uint ;; prescription-id
  {
    patient: principal,
    prescription-id: uint,
    reminder-frequency: uint, ;; times per day (1, 2, 3, 4)
    reminder-times: (list 4 uint), ;; block heights representing times of day
    start-date: uint,
    end-date: uint,
    active: bool,
    created-date: uint
  }
)

;; Daily adherence log entries
(define-map adherence-logs
  uint ;; log-id
  {
    log-id: uint,
    patient: principal,
    prescription-id: uint,
    medication-name: (string-ascii 100),
    scheduled-time: uint,
    actual-time: (optional uint),
    taken: bool,
    log-date: uint, ;; date as block height
    notes: (optional (string-ascii 200))
  }
)

;; Adherence statistics per prescription
(define-map adherence-stats
  uint ;; prescription-id
  {
    prescription-id: uint,
    patient: principal,
    total-scheduled: uint,
    total-taken: uint,
    adherence-rate: uint, ;; percentage (0-100)
    streak-current: uint,
    streak-best: uint,
    last-updated: uint
  }
)

;; Patient daily schedule mapping
(define-map daily-schedules
  {patient: principal, date: uint}
  {
    prescriptions: (list 10 uint),
    total-doses: uint,
    completed-doses: uint,
    completion-rate: uint
  }
)

;; Set up medication reminder schedule
(define-public (setup-medication-reminder
  (prescription-id uint)
  (frequency uint)
  (reminder-times (list 4 uint))
  (duration-days uint))
  (let
    (
      (current-time stacks-block-height)
      (end-date (+ current-time (* duration-days u144))) ;; ~144 blocks per day
      (reminder-key prescription-id)
    )
    (asserts! (and (>= frequency u1) (<= frequency u4)) err-invalid-frequency)
    (asserts! (is-eq (len reminder-times) frequency) err-invalid-frequency)
    (asserts! (> duration-days u0) err-invalid-date)
    
    ;; Store reminder schedule
    (map-set medication-reminders reminder-key
      {
        patient: tx-sender,
        prescription-id: prescription-id,
        reminder-frequency: frequency,
        reminder-times: reminder-times,
        start-date: current-time,
        end-date: end-date,
        active: true,
        created-date: current-time
      }
    )
    
    ;; Initialize adherence stats
    (map-set adherence-stats prescription-id
      {
        prescription-id: prescription-id,
        patient: tx-sender,
        total-scheduled: u0,
        total-taken: u0,
        adherence-rate: u0,
        streak-current: u0,
        streak-best: u0,
        last-updated: current-time
      }
    )
    (ok prescription-id)
  )
)

;; Log medication taken
(define-public (log-medication-taken
  (prescription-id uint)
  (medication-name (string-ascii 100))
  (scheduled-time uint)
  (notes (optional (string-ascii 200))))
  (let
    (
      (log-id (var-get adherence-log-id-nonce))
      (current-time stacks-block-height)
      (current-date (/ current-time u144)) ;; approximate date
      (reminder (unwrap! (map-get? medication-reminders prescription-id) err-reminder-not-found))
    )
    (asserts! (is-eq tx-sender (get patient reminder)) err-not-authorized)
    (asserts! (get active reminder) err-reminder-not-found)
    
    ;; Create adherence log entry
    (map-set adherence-logs log-id
      {
        log-id: log-id,
        patient: tx-sender,
        prescription-id: prescription-id,
        medication-name: medication-name,
        scheduled-time: scheduled-time,
        actual-time: (some current-time),
        taken: true,
        log-date: current-date,
        notes: notes
      }
    )
    
    (var-set adherence-log-id-nonce (+ log-id u1))
    (unwrap! (update-adherence-stats prescription-id true) err-prescription-not-found)
    (unwrap! (update-daily-schedule tx-sender current-date prescription-id true) err-prescription-not-found)
    (ok log-id)
  )
)

;; Log missed medication
(define-public (log-medication-missed
  (prescription-id uint)
  (medication-name (string-ascii 100))
  (scheduled-time uint)
  (notes (optional (string-ascii 200))))
  (let
    (
      (log-id (var-get adherence-log-id-nonce))
      (current-time stacks-block-height)
      (current-date (/ current-time u144))
      (reminder (unwrap! (map-get? medication-reminders prescription-id) err-reminder-not-found))
    )
    (asserts! (is-eq tx-sender (get patient reminder)) err-not-authorized)
    
    ;; Create missed dose log entry
    (map-set adherence-logs log-id
      {
        log-id: log-id,
        patient: tx-sender,
        prescription-id: prescription-id,
        medication-name: medication-name,
        scheduled-time: scheduled-time,
        actual-time: none,
        taken: false,
        log-date: current-date,
        notes: notes
      }
    )
    
    (var-set adherence-log-id-nonce (+ log-id u1))
    (unwrap! (update-adherence-stats prescription-id false) err-prescription-not-found)
    (unwrap! (update-daily-schedule tx-sender current-date prescription-id false) err-prescription-not-found)
    (ok log-id)
  )
)

;; Update adherence statistics
(define-private (update-adherence-stats (prescription-id uint) (taken bool))
  (let
    (
      (current-time stacks-block-height)
      (existing-stats (unwrap! (map-get? adherence-stats prescription-id) err-prescription-not-found))
      (new-total-scheduled (+ (get total-scheduled existing-stats) u1))
      (new-total-taken (if taken (+ (get total-taken existing-stats) u1) (get total-taken existing-stats)))
      (new-adherence-rate (if (> new-total-scheduled u0) (/ (* new-total-taken u100) new-total-scheduled) u0))
      (current-streak (get streak-current existing-stats))
      (new-current-streak (if taken (+ current-streak u1) u0))
      (new-best-streak (if (> new-current-streak (get streak-best existing-stats)) 
                         new-current-streak 
                         (get streak-best existing-stats)))
    )
    (map-set adherence-stats prescription-id
      (merge existing-stats {
        total-scheduled: new-total-scheduled,
        total-taken: new-total-taken,
        adherence-rate: new-adherence-rate,
        streak-current: new-current-streak,
        streak-best: new-best-streak,
        last-updated: current-time
      })
    )
    (ok true)
  )
)

;; Update daily schedule completion
(define-private (update-daily-schedule (patient principal) (date uint) (prescription-id uint) (completed bool))
  (let
    (
      (schedule-key {patient: patient, date: date})
      (existing-schedule (default-to 
        {prescriptions: (list), total-doses: u0, completed-doses: u0, completion-rate: u0}
        (map-get? daily-schedules schedule-key)
      ))
      (new-completed (if completed (+ (get completed-doses existing-schedule) u1) (get completed-doses existing-schedule)))
      (new-total (+ (get total-doses existing-schedule) u1))
      (new-completion-rate (if (> new-total u0) (/ (* new-completed u100) new-total) u0))
      (updated-prescriptions (unwrap-panic (as-max-len? 
        (append (get prescriptions existing-schedule) prescription-id) u10)))
    )
    (map-set daily-schedules schedule-key
      {
        prescriptions: updated-prescriptions,
        total-doses: new-total,
        completed-doses: new-completed,
        completion-rate: new-completion-rate
      }
    )
    (ok true)
  )
)

;; Deactivate reminder schedule
(define-public (deactivate-reminder (prescription-id uint))
  (let
    (
      (reminder (unwrap! (map-get? medication-reminders prescription-id) err-reminder-not-found))
    )
    (asserts! (is-eq tx-sender (get patient reminder)) err-not-authorized)
    (map-set medication-reminders prescription-id
      (merge reminder {active: false})
    )
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-medication-reminder (prescription-id uint))
  (map-get? medication-reminders prescription-id)
)

(define-read-only (get-adherence-log (log-id uint))
  (map-get? adherence-logs log-id)
)

(define-read-only (get-adherence-stats (prescription-id uint))
  (map-get? adherence-stats prescription-id)
)

(define-read-only (get-daily-schedule (patient principal) (date uint))
  (map-get? daily-schedules {patient: patient, date: date})
)

(define-read-only (get-current-adherence-rate (prescription-id uint))
  (match (map-get? adherence-stats prescription-id)
    stats (get adherence-rate stats)
    u0
  )
)

(define-read-only (get-current-streak (prescription-id uint))
  (match (map-get? adherence-stats prescription-id)
    stats (get streak-current stats)
    u0
  )
)

(define-read-only (is-reminder-active (prescription-id uint))
  (match (map-get? medication-reminders prescription-id)
    reminder (and 
      (get active reminder)
      (> (get end-date reminder) stacks-block-height)
    )
    false
  )
)

(define-read-only (get-last-log-id)
  (- (var-get adherence-log-id-nonce) u1)
)
