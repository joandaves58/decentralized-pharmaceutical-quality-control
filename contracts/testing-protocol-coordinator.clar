;; Testing Protocol Coordinator Smart Contract
;; Coordinates pharmaceutical testing protocols, laboratory operations, and quality results
;; Provides automated compliance monitoring and regulatory reporting

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u300))
(define-constant ERR-PROTOCOL-EXISTS (err u301))
(define-constant ERR-PROTOCOL-NOT-FOUND (err u302))
(define-constant ERR-INVALID-PARAMETERS (err u303))
(define-constant ERR-SAMPLE-NOT-FOUND (err u304))
(define-constant ERR-TEST-IN-PROGRESS (err u305))
(define-constant ERR-INVALID-RESULT (err u306))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MAX-PROTOCOLS u1000)
(define-constant MAX-SAMPLES-PER-BATCH u100)
(define-constant MIN-TEST-DURATION u60) ;; minutes
(define-constant MAX-TEST-DURATION u2880) ;; 48 hours in minutes

;; Data variables
(define-data-var next-protocol-id uint u1)
(define-data-var total-protocols uint u0)
(define-data-var total-samples-tested uint u0)
(define-data-var total-laboratories uint u0)

;; Testing protocol definitions
(define-map testing-protocols
  { protocol-id: (string-ascii 50) }
  {
    protocol-name: (string-ascii 200),
    test-method: (string-ascii 100),
    equipment-required: (string-ascii 200),
    duration-minutes: uint,
    acceptance-criteria: (string-ascii 500),
    regulatory-reference: (string-ascii 100),
    version: uint,
    status: (string-ascii 20),
    created-by: principal,
    created-date: uint,
    approved-by: principal,
    approved-date: uint
  }
)

;; Laboratory registry and capabilities
(define-map laboratory-registry
  { lab-id: (string-ascii 50) }
  {
    lab-name: (string-ascii 200),
    location: (string-ascii 200),
    accreditations: (list 10 (string-ascii 50)),
    capabilities: (list 20 (string-ascii 50)),
    capacity-per-day: uint,
    quality-rating: uint,
    compliance-score: uint,
    registered-by: principal,
    registration-date: uint,
    last-audit-date: uint
  }
)

;; Sample tracking and testing workflow
(define-map sample-testing
  { sample-id: (string-ascii 50) }
  {
    batch-id: (string-ascii 50),
    protocol-id: (string-ascii 50),
    lab-id: (string-ascii 50),
    sample-type: (string-ascii 100),
    collection-date: uint,
    testing-start-date: uint,
    testing-end-date: uint,
    technician: (string-ascii 100),
    status: (string-ascii 30),
    priority: uint,
    chain-of-custody: (list 10 principal)
  }
)

;; Test results and quality data
(define-map test-results
  { sample-id: (string-ascii 50), test-parameter: (string-ascii 100) }
  {
    measured-value: uint,
    unit-of-measure: (string-ascii 20),
    acceptance-min: uint,
    acceptance-max: uint,
    test-result: (string-ascii 20), ;; pass, fail, out-of-spec
    analyst: (string-ascii 100),
    analysis-date: uint,
    equipment-id: (string-ascii 50),
    method-reference: (string-ascii 100),
    uncertainty: uint
  }
)

;; Quality review and approval workflow
(define-map quality-reviews
  { review-id: uint }
  {
    sample-id: (string-ascii 50),
    reviewer: principal,
    review-date: uint,
    review-status: (string-ascii 20),
    comments: (string-ascii 500),
    deviation-report: (string-ascii 50),
    corrective-action: (string-ascii 300),
    approval-level: uint
  }
)

;; Compliance monitoring and audit trail
(define-map compliance-records
  { record-id: uint }
  {
    protocol-id: (string-ascii 50),
    compliance-type: (string-ascii 100),
    requirement: (string-ascii 300),
    compliance-status: (string-ascii 20),
    evidence-reference: (string-ascii 200),
    assessed-by: principal,
    assessment-date: uint,
    next-review-date: uint
  }
)

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-protocol-authorized (protocol-id (string-ascii 50)))
  (match (map-get? testing-protocols { protocol-id: protocol-id })
    protocol (or 
      (is-eq tx-sender (get created-by protocol))
      (is-eq tx-sender (get approved-by protocol))
      (is-contract-owner)
    )
    false
  )
)

(define-private (validate-test-duration (duration uint))
  (and
    (>= duration MIN-TEST-DURATION)
    (<= duration MAX-TEST-DURATION)
  )
)

(define-private (calculate-quality-score (pass-count uint) (total-count uint))
  (if (> total-count u0)
    (/ (* pass-count u100) total-count)
    u0
  )
)

(define-private (increment-protocol-count)
  (var-set total-protocols (+ (var-get total-protocols) u1))
)

(define-private (increment-sample-count)
  (var-set total-samples-tested (+ (var-get total-samples-tested) u1))
)

(define-private (increment-lab-count)
  (var-set total-laboratories (+ (var-get total-laboratories) u1))
)

;; Public functions

;; Register new testing protocol
(define-public (register-testing-protocol
  (protocol-id (string-ascii 50))
  (protocol-name (string-ascii 200))
  (test-method (string-ascii 100))
  (equipment-required (string-ascii 200))
  (duration-minutes uint)
  (acceptance-criteria (string-ascii 500))
  (regulatory-reference (string-ascii 100))
  )
  (begin
    (asserts! (> (len protocol-id) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> (len protocol-name) u0) ERR-INVALID-PARAMETERS)
    (asserts! (validate-test-duration duration-minutes) ERR-INVALID-PARAMETERS)
    (asserts! (is-none (map-get? testing-protocols { protocol-id: protocol-id })) ERR-PROTOCOL-EXISTS)
    (asserts! (< (var-get total-protocols) MAX-PROTOCOLS) ERR-INVALID-PARAMETERS)
    
    (map-set testing-protocols
      { protocol-id: protocol-id }
      {
        protocol-name: protocol-name,
        test-method: test-method,
        equipment-required: equipment-required,
        duration-minutes: duration-minutes,
        acceptance-criteria: acceptance-criteria,
        regulatory-reference: regulatory-reference,
        version: u1,
        status: "draft",
        created-by: tx-sender,
        created-date: block-height,
        approved-by: tx-sender,
        approved-date: u0
      }
    )
    
    (increment-protocol-count)
    (ok protocol-id)
  )
)

;; Register laboratory
(define-public (register-laboratory
  (lab-id (string-ascii 50))
  (lab-name (string-ascii 200))
  (location (string-ascii 200))
  (accreditations (list 10 (string-ascii 50)))
  (capabilities (list 20 (string-ascii 50)))
  (capacity-per-day uint)
  )
  (begin
    (asserts! (> (len lab-id) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> (len lab-name) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> capacity-per-day u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-none (map-get? laboratory-registry { lab-id: lab-id })) ERR-PROTOCOL-EXISTS)
    
    (map-set laboratory-registry
      { lab-id: lab-id }
      {
        lab-name: lab-name,
        location: location,
        accreditations: accreditations,
        capabilities: capabilities,
        capacity-per-day: capacity-per-day,
        quality-rating: u95,
        compliance-score: u100,
        registered-by: tx-sender,
        registration-date: block-height,
        last-audit-date: block-height
      }
    )
    
    (increment-lab-count)
    (ok lab-id)
  )
)

;; Initiate sample testing
(define-public (initiate-sample-testing
  (sample-id (string-ascii 50))
  (batch-id (string-ascii 50))
  (protocol-id (string-ascii 50))
  (lab-id (string-ascii 50))
  (sample-type (string-ascii 100))
  (priority uint)
  )
  (begin
    (asserts! (> (len sample-id) u0) ERR-INVALID-PARAMETERS)
    (asserts! (is-some (map-get? testing-protocols { protocol-id: protocol-id })) ERR-PROTOCOL-NOT-FOUND)
    (asserts! (is-some (map-get? laboratory-registry { lab-id: lab-id })) ERR-PROTOCOL-NOT-FOUND)
    (asserts! (<= priority u5) ERR-INVALID-PARAMETERS)
    (asserts! (is-none (map-get? sample-testing { sample-id: sample-id })) ERR-PROTOCOL-EXISTS)
    
    (map-set sample-testing
      { sample-id: sample-id }
      {
        batch-id: batch-id,
        protocol-id: protocol-id,
        lab-id: lab-id,
        sample-type: sample-type,
        collection-date: block-height,
        testing-start-date: u0,
        testing-end-date: u0,
        technician: "",
        status: "collected",
        priority: priority,
        chain-of-custody: (list tx-sender)
      }
    )
    
    (increment-sample-count)
    (ok sample-id)
  )
)

;; Record test results
(define-public (record-test-result
  (sample-id (string-ascii 50))
  (test-parameter (string-ascii 100))
  (measured-value uint)
  (unit-of-measure (string-ascii 20))
  (acceptance-min uint)
  (acceptance-max uint)
  (equipment-id (string-ascii 50))
  (analyst (string-ascii 100))
  )
  (begin
    (asserts! (is-some (map-get? sample-testing { sample-id: sample-id })) ERR-SAMPLE-NOT-FOUND)
    (asserts! (> (len test-parameter) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> (len analyst) u0) ERR-INVALID-PARAMETERS)
    
    (let 
      (
        (test-result (if (and (>= measured-value acceptance-min) (<= measured-value acceptance-max))
                       "pass"
                       "fail"
                     )
        )
      )
      
      (map-set test-results
        { sample-id: sample-id, test-parameter: test-parameter }
        {
          measured-value: measured-value,
          unit-of-measure: unit-of-measure,
          acceptance-min: acceptance-min,
          acceptance-max: acceptance-max,
          test-result: test-result,
          analyst: analyst,
          analysis-date: block-height,
          equipment-id: equipment-id,
          method-reference: "",
          uncertainty: u0
        }
      )
      
      (ok test-result)
    )
  )
)

;; Update sample status
(define-public (update-sample-status
  (sample-id (string-ascii 50))
  (new-status (string-ascii 30))
  (technician (string-ascii 100))
  )
  (begin
    (asserts! (is-some (map-get? sample-testing { sample-id: sample-id })) ERR-SAMPLE-NOT-FOUND)
    (asserts! (> (len new-status) u0) ERR-INVALID-PARAMETERS)
    
    (let ((sample-data (unwrap! (map-get? sample-testing { sample-id: sample-id }) ERR-SAMPLE-NOT-FOUND)))
      (map-set sample-testing
        { sample-id: sample-id }
        (merge sample-data {
          status: new-status,
          technician: technician,
          testing-start-date: (if (is-eq new-status "in-progress") block-height (get testing-start-date sample-data)),
          testing-end-date: (if (is-eq new-status "completed") block-height (get testing-end-date sample-data))
        })
      )
      (ok true)
    )
  )
)

;; Create quality review
(define-public (create-quality-review
  (sample-id (string-ascii 50))
  (review-status (string-ascii 20))
  (comments (string-ascii 500))
  (approval-level uint)
  )
  (begin
    (asserts! (is-some (map-get? sample-testing { sample-id: sample-id })) ERR-SAMPLE-NOT-FOUND)
    (asserts! (<= approval-level u3) ERR-INVALID-PARAMETERS)
    
    (let ((review-id (var-get total-samples-tested)))
      (map-set quality-reviews
        { review-id: review-id }
        {
          sample-id: sample-id,
          reviewer: tx-sender,
          review-date: block-height,
          review-status: review-status,
          comments: comments,
          deviation-report: "",
          corrective-action: "",
          approval-level: approval-level
        }
      )
      
      (ok review-id)
    )
  )
)

;; Read-only functions

;; Get testing protocol
(define-read-only (get-testing-protocol (protocol-id (string-ascii 50)))
  (map-get? testing-protocols { protocol-id: protocol-id })
)

;; Get laboratory information
(define-read-only (get-laboratory (lab-id (string-ascii 50)))
  (map-get? laboratory-registry { lab-id: lab-id })
)

;; Get sample testing information
(define-read-only (get-sample-testing (sample-id (string-ascii 50)))
  (map-get? sample-testing { sample-id: sample-id })
)

;; Get test result
(define-read-only (get-test-result (sample-id (string-ascii 50)) (test-parameter (string-ascii 100)))
  (map-get? test-results { sample-id: sample-id, test-parameter: test-parameter })
)

;; Get quality review
(define-read-only (get-quality-review (review-id uint))
  (map-get? quality-reviews { review-id: review-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-protocols: (var-get total-protocols),
    total-samples: (var-get total-samples-tested),
    total-laboratories: (var-get total-laboratories),
    contract-owner: CONTRACT-OWNER
  }
)
