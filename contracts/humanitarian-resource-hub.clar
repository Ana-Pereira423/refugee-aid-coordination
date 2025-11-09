;; title: humanitarian-resource-hub
;; version: 1.0.0
;; summary: Refugee assistance coordination with privacy protection and resource management
;; description: Manages refugee registration, needs assessment, aid distribution,
;;              skill matching, and transparent impact reporting

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-REFUGEE-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-REGISTERED (err u102))
(define-constant ERR-RESOURCE-NOT-FOUND (err u103))
(define-constant ERR-INVALID-STATUS (err u104))
(define-constant ERR-INSUFFICIENT-RESOURCES (err u105))
(define-constant ERR-ALLOCATION-NOT-FOUND (err u106))
(define-constant ERR-ALREADY-DISTRIBUTED (err u107))
(define-constant ERR-INVALID-AMOUNT (err u108))
(define-constant ERR-SKILL-NOT-FOUND (err u109))
(define-constant ERR-MATCH-NOT-FOUND (err u110))

;; Status constants
(define-constant STATUS-PENDING u0)
(define-constant STATUS-VERIFIED u1)
(define-constant STATUS-ACTIVE u2)
(define-constant STATUS-INTEGRATED u3)
(define-constant STATUS-INACTIVE u4)

;; Need priority levels
(define-constant PRIORITY-CRITICAL u1)
(define-constant PRIORITY-HIGH u2)
(define-constant PRIORITY-MEDIUM u3)
(define-constant PRIORITY-LOW u4)

;; Resource types
(define-constant RESOURCE-HOUSING u1)
(define-constant RESOURCE-MEDICAL u2)
(define-constant RESOURCE-FOOD u3)
(define-constant RESOURCE-EDUCATION u4)
(define-constant RESOURCE-EMPLOYMENT u5)
(define-constant RESOURCE-LEGAL u6)

;; data vars
(define-data-var refugee-counter uint u0)
(define-data-var allocation-counter uint u0)
(define-data-var skill-counter uint u0)
(define-data-var match-counter uint u0)
(define-data-var total-aid-distributed uint u0)

;; data maps
(define-map refugees
  { refugee-id: uint }
  {
    identity-hash: (buff 32),
    registered-by: principal,
    status: uint,
    family-size: uint,
    registered-at: uint,
    last-updated: uint,
    verification-status: uint
  }
)

(define-map needs-assessment
  { refugee-id: uint }
  {
    housing-priority: uint,
    medical-priority: uint,
    food-priority: uint,
    education-priority: uint,
    employment-priority: uint,
    legal-priority: uint,
    notes-hash: (buff 32),
    assessed-at: uint
  }
)

(define-map resource-allocations
  { allocation-id: uint }
  {
    refugee-id: uint,
    resource-type: uint,
    amount: uint,
    allocated-by: principal,
    allocated-at: uint,
    distributed: bool,
    distributed-at: uint,
    notes: (string-utf8 200)
  }
)

(define-map refugee-skills
  { skill-id: uint }
  {
    refugee-id: uint,
    skill-category: (string-utf8 100),
    experience-years: uint,
    proficiency-level: uint,
    verified: bool,
    added-at: uint
  }
)

(define-map employment-matches
  { match-id: uint }
  {
    refugee-id: uint,
    employer-hash: (buff 32),
    position: (string-utf8 100),
    matched-at: uint,
    accepted: bool,
    completed: bool
  }
)

(define-map aid-organizations
  { organization: principal }
  {
    authorized: bool,
    name: (string-utf8 100),
    registration-date: uint
  }
)

(define-map refugee-total-aid
  { refugee-id: uint }
  { total-received: uint }
)

;; private functions
(define-private (is-authorized (caller principal))
  (or
    (is-eq caller CONTRACT-OWNER)
    (default-to false (get authorized (map-get? aid-organizations { organization: caller })))
  )
)

(define-private (is-refugee-owner (refugee-id uint) (caller principal))
  (let ((refugee (unwrap! (map-get? refugees { refugee-id: refugee-id }) false)))
    (is-eq caller (get registered-by refugee))
  )
)

;; public functions
(define-public (register-refugee
  (identity-hash (buff 32))
  (family-size uint)
)
  (let (
    (refugee-id (+ (var-get refugee-counter) u1))
  )
    (asserts! (> family-size u0) ERR-INVALID-AMOUNT)
    
    (map-set refugees
      { refugee-id: refugee-id }
      {
        identity-hash: identity-hash,
        registered-by: tx-sender,
        status: STATUS-PENDING,
        family-size: family-size,
        registered-at: stacks-block-height,
        last-updated: stacks-block-height,
        verification-status: STATUS-PENDING
      }
    )
    
    (map-set refugee-total-aid
      { refugee-id: refugee-id }
      { total-received: u0 }
    )
    
    (var-set refugee-counter refugee-id)
    (ok refugee-id)
  )
)

(define-public (submit-needs-assessment
  (refugee-id uint)
  (housing-priority uint)
  (medical-priority uint)
  (food-priority uint)
  (education-priority uint)
  (employment-priority uint)
  (legal-priority uint)
  (notes-hash (buff 32))
)
  (let (
    (refugee (unwrap! (map-get? refugees { refugee-id: refugee-id }) ERR-REFUGEE-NOT-FOUND))
  )
    (asserts! (or (is-authorized tx-sender) (is-refugee-owner refugee-id tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (<= housing-priority PRIORITY-LOW) ERR-INVALID-STATUS)
    
    (map-set needs-assessment
      { refugee-id: refugee-id }
      {
        housing-priority: housing-priority,
        medical-priority: medical-priority,
        food-priority: food-priority,
        education-priority: education-priority,
        employment-priority: employment-priority,
        legal-priority: legal-priority,
        notes-hash: notes-hash,
        assessed-at: stacks-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (verify-refugee (refugee-id uint) (approve bool))
  (let (
    (refugee (unwrap! (map-get? refugees { refugee-id: refugee-id }) ERR-REFUGEE-NOT-FOUND))
  )
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set refugees
      { refugee-id: refugee-id }
      (merge refugee {
        verification-status: (if approve STATUS-VERIFIED STATUS-INACTIVE),
        status: (if approve STATUS-ACTIVE STATUS-INACTIVE),
        last-updated: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (allocate-resource
  (refugee-id uint)
  (resource-type uint)
  (amount uint)
  (notes (string-utf8 200))
)
  (let (
    (refugee (unwrap! (map-get? refugees { refugee-id: refugee-id }) ERR-REFUGEE-NOT-FOUND))
    (allocation-id (+ (var-get allocation-counter) u1))
  )
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status refugee) STATUS-ACTIVE) ERR-INVALID-STATUS)
    (asserts! (<= resource-type RESOURCE-LEGAL) ERR-RESOURCE-NOT-FOUND)
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    
    (map-set resource-allocations
      { allocation-id: allocation-id }
      {
        refugee-id: refugee-id,
        resource-type: resource-type,
        amount: amount,
        allocated-by: tx-sender,
        allocated-at: stacks-block-height,
        distributed: false,
        distributed-at: u0,
        notes: notes
      }
    )
    
    (var-set allocation-counter allocation-id)
    (ok allocation-id)
  )
)

(define-public (mark-resource-distributed (allocation-id uint))
  (let (
    (allocation (unwrap! (map-get? resource-allocations { allocation-id: allocation-id }) ERR-ALLOCATION-NOT-FOUND))
    (refugee-aid (unwrap! (map-get? refugee-total-aid { refugee-id: (get refugee-id allocation) }) ERR-REFUGEE-NOT-FOUND))
  )
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get distributed allocation)) ERR-ALREADY-DISTRIBUTED)
    
    (map-set resource-allocations
      { allocation-id: allocation-id }
      (merge allocation {
        distributed: true,
        distributed-at: stacks-block-height
      })
    )
    
    (map-set refugee-total-aid
      { refugee-id: (get refugee-id allocation) }
      { total-received: (+ (get total-received refugee-aid) (get amount allocation)) }
    )
    
    (var-set total-aid-distributed (+ (var-get total-aid-distributed) (get amount allocation)))
    
    (ok true)
  )
)

(define-public (add-refugee-skill
  (refugee-id uint)
  (skill-category (string-utf8 100))
  (experience-years uint)
  (proficiency-level uint)
)
  (let (
    (refugee (unwrap! (map-get? refugees { refugee-id: refugee-id }) ERR-REFUGEE-NOT-FOUND))
    (skill-id (+ (var-get skill-counter) u1))
  )
    (asserts! (or (is-authorized tx-sender) (is-refugee-owner refugee-id tx-sender)) ERR-NOT-AUTHORIZED)
    (asserts! (<= proficiency-level u5) ERR-INVALID-STATUS)
    
    (map-set refugee-skills
      { skill-id: skill-id }
      {
        refugee-id: refugee-id,
        skill-category: skill-category,
        experience-years: experience-years,
        proficiency-level: proficiency-level,
        verified: false,
        added-at: stacks-block-height
      }
    )
    
    (var-set skill-counter skill-id)
    (ok skill-id)
  )
)

(define-public (verify-skill (skill-id uint) (approve bool))
  (let (
    (skill (unwrap! (map-get? refugee-skills { skill-id: skill-id }) ERR-SKILL-NOT-FOUND))
  )
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set refugee-skills
      { skill-id: skill-id }
      (merge skill { verified: approve })
    )
    
    (ok true)
  )
)

(define-public (create-employment-match
  (refugee-id uint)
  (employer-hash (buff 32))
  (position (string-utf8 100))
)
  (let (
    (refugee (unwrap! (map-get? refugees { refugee-id: refugee-id }) ERR-REFUGEE-NOT-FOUND))
    (match-id (+ (var-get match-counter) u1))
  )
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status refugee) STATUS-ACTIVE) ERR-INVALID-STATUS)
    
    (map-set employment-matches
      { match-id: match-id }
      {
        refugee-id: refugee-id,
        employer-hash: employer-hash,
        position: position,
        matched-at: stacks-block-height,
        accepted: false,
        completed: false
      }
    )
    
    (var-set match-counter match-id)
    (ok match-id)
  )
)

(define-public (accept-employment-match (match-id uint))
  (let (
    (match (unwrap! (map-get? employment-matches { match-id: match-id }) ERR-MATCH-NOT-FOUND))
  )
    (asserts! (is-refugee-owner (get refugee-id match) tx-sender) ERR-NOT-AUTHORIZED)
    
    (map-set employment-matches
      { match-id: match-id }
      (merge match { accepted: true })
    )
    
    (ok true)
  )
)

(define-public (complete-employment-match (match-id uint))
  (let (
    (match (unwrap! (map-get? employment-matches { match-id: match-id }) ERR-MATCH-NOT-FOUND))
    (refugee (unwrap! (map-get? refugees { refugee-id: (get refugee-id match) }) ERR-REFUGEE-NOT-FOUND))
  )
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get accepted match) ERR-INVALID-STATUS)
    
    (map-set employment-matches
      { match-id: match-id }
      (merge match { completed: true })
    )
    
    (map-set refugees
      { refugee-id: (get refugee-id match) }
      (merge refugee {
        status: STATUS-INTEGRATED,
        last-updated: stacks-block-height
      })
    )
    
    (ok true)
  )
)

(define-public (register-aid-organization
  (organization principal)
  (name (string-utf8 100))
)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    (map-set aid-organizations
      { organization: organization }
      {
        authorized: true,
        name: name,
        registration-date: stacks-block-height
      }
    )
    
    (ok true)
  )
)

(define-public (update-refugee-status (refugee-id uint) (new-status uint))
  (let (
    (refugee (unwrap! (map-get? refugees { refugee-id: refugee-id }) ERR-REFUGEE-NOT-FOUND))
  )
    (asserts! (is-authorized tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= new-status STATUS-INACTIVE) ERR-INVALID-STATUS)
    
    (map-set refugees
      { refugee-id: refugee-id }
      (merge refugee {
        status: new-status,
        last-updated: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; read only functions
(define-read-only (get-refugee (refugee-id uint))
  (ok (map-get? refugees { refugee-id: refugee-id }))
)

(define-read-only (get-needs-assessment (refugee-id uint))
  (ok (map-get? needs-assessment { refugee-id: refugee-id }))
)

(define-read-only (get-allocation (allocation-id uint))
  (ok (map-get? resource-allocations { allocation-id: allocation-id }))
)

(define-read-only (get-skill (skill-id uint))
  (ok (map-get? refugee-skills { skill-id: skill-id }))
)

(define-read-only (get-employment-match (match-id uint))
  (ok (map-get? employment-matches { match-id: match-id }))
)

(define-read-only (get-refugee-total-aid (refugee-id uint))
  (ok (default-to { total-received: u0 } (map-get? refugee-total-aid { refugee-id: refugee-id })))
)

(define-read-only (get-refugee-count)
  (ok (var-get refugee-counter))
)

(define-read-only (get-allocation-count)
  (ok (var-get allocation-counter))
)

(define-read-only (get-total-aid-distributed)
  (ok (var-get total-aid-distributed))
)

(define-read-only (is-organization-authorized (organization principal))
  (ok (default-to false (get authorized (map-get? aid-organizations { organization: organization }))))
)

(define-read-only (get-skill-count)
  (ok (var-get skill-counter))
)

(define-read-only (get-match-count)
  (ok (var-get match-counter))
)

