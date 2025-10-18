;; Batch Release Manager Smart Contract
;; Manages pharmaceutical batch release decisions, quality certification, and compliance
;; Provides automated batch assessment and regulatory documentation

;; Error constants
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-BATCH-EXISTS (err u401))
(define-constant ERR-BATCH-NOT-FOUND (err u402))
(define-constant ERR-INVALID-PARAMETERS (err u403))
(define-constant ERR-BATCH-ALREADY-RELEASED (err u404))
(define-constant ERR-INSUFFICIENT-TESTING (err u405))
(define-constant ERR-QUALITY-FAILURE (err u406))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant MIN-QUALITY-SCORE u70)
(define-constant MIN-TESTS-REQUIRED u3)
(define-constant MAX-BATCHES u10000)
(define-constant COMPLIANCE-THRESHOLD u95)

;; Data variables
(define-data-var total-batches uint u0)
(define-data-var total-releases uint u0)
(define-data-var total-rejections uint u0)
(define-data-var average-quality-score uint u0)

;; Batch registration and information
(define-map batch-registry
  { batch-id: (string-ascii 50) }
  {
    product-name: (string-ascii 200),
    batch-size: uint,
    manufacturing-date: uint,
    expiry-date: uint,
    manufacturing-site: (string-ascii 100),
    batch-status: (string-ascii 30),
    quality-officer: principal,
    registered-date: uint,
    priority-level: uint,
    regulatory-status: (string-ascii 50)
  }
)

;; Quality assessment and test results compilation
(define-map quality-assessments
  { batch-id: (string-ascii 50) }
  {
    overall-quality-score: uint,
    tests-completed: uint,
    tests-passed: uint,
    tests-failed: uint,
    critical-tests-passed: bool,
    assessment-date: uint,
    assessed-by: principal,
    assessment-status: (string-ascii 30),
    deviation-count: uint,
    corrective-actions: (string-ascii 500)
  }
)

;; Batch release decisions and approvals
(define-map release-decisions
  { batch-id: (string-ascii 50) }
  {
    release-decision: (string-ascii 20), ;; approved, rejected, hold
    decision-date: uint,
    decision-maker: principal,
    release-notes: (string-ascii 500),
    conditions: (string-ascii 300),
    regulatory-approval: bool,
    certificate-number: (string-ascii 100),
    valid-until: uint,
    distribution-authorized: bool
  }
)

;; Quality review workflow and approvals
(define-map quality-approvals
  { approval-id: uint }
  {
    batch-id: (string-ascii 50),
    approval-type: (string-ascii 50), ;; technical, regulatory, final
    approver: principal,
    approval-date: uint,
    approval-status: (string-ascii 20),
    comments: (string-ascii 500),
    escalation-required: bool,
    next-approver: principal
  }
)

;; Compliance documentation and certificates
(define-map compliance-certificates
  { certificate-id: (string-ascii 50) }
  {
    batch-id: (string-ascii 50),
    certificate-type: (string-ascii 100),
    issuing-authority: (string-ascii 100),
    certificate-data: (string-ascii 500),
    issue-date: uint,
    validity-period: uint,
    compliance-score: uint,
    audit-trail: (string-ascii 200)
  }
)

;; Deviation and CAPA (Corrective and Preventive Action) tracking
(define-map deviation-records
  { deviation-id: uint }
  {
    batch-id: (string-ascii 50),
    deviation-type: (string-ascii 100),
    severity: uint,
    description: (string-ascii 500),
    root-cause: (string-ascii 300),
    corrective-action: (string-ascii 300),
    preventive-action: (string-ascii 300),
    status: (string-ascii 30),
    reported-by: principal,
    report-date: uint,
    closure-date: uint
  }
)

;; Batch tracking and supply chain information
(define-map batch-tracking
  { batch-id: (string-ascii 50) }
  {
    raw-material-lots: (list 20 (string-ascii 50)),
    equipment-used: (list 10 (string-ascii 50)),
    operators: (list 5 principal),
    environmental-conditions: (string-ascii 200),
    process-parameters: (string-ascii 300),
    yield-percentage: uint,
    waste-generated: uint,
    energy-consumed: uint
  }
)

;; Private functions
(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-batch-authorized (batch-id (string-ascii 50)))
  (match (map-get? batch-registry { batch-id: batch-id })
    batch (or
      (is-eq tx-sender (get quality-officer batch))
      (is-contract-owner)
    )
    false
  )
)

(define-private (calculate-overall-score (tests-passed uint) (total-tests uint) (critical-passed bool))
  (if (and (> total-tests u0) critical-passed)
    (/ (* tests-passed u100) total-tests)
    u0
  )
)

(define-private (meets-release-criteria (quality-score uint) (tests-completed uint) (critical-passed bool))
  (and
    (>= quality-score MIN-QUALITY-SCORE)
    (>= tests-completed MIN-TESTS-REQUIRED)
    critical-passed
  )
)

(define-private (increment-batch-count)
  (var-set total-batches (+ (var-get total-batches) u1))
)

(define-private (increment-release-count)
  (var-set total-releases (+ (var-get total-releases) u1))
)

(define-private (increment-rejection-count)
  (var-set total-rejections (+ (var-get total-rejections) u1))
)

(define-private (update-average-quality (new-score uint))
  (let ((current-avg (var-get average-quality-score))
        (total-count (var-get total-batches)))
    (if (> total-count u0)
      (var-set average-quality-score 
        (/ (+ (* current-avg (- total-count u1)) new-score) total-count))
      (var-set average-quality-score new-score)
    )
  )
)

;; Public functions

;; Register new batch for quality assessment
(define-public (register-batch
  (batch-id (string-ascii 50))
  (product-name (string-ascii 200))
  (batch-size uint)
  (manufacturing-date uint)
  (expiry-date uint)
  (manufacturing-site (string-ascii 100))
  (priority-level uint)
  )
  (begin
    (asserts! (> (len batch-id) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> (len product-name) u0) ERR-INVALID-PARAMETERS)
    (asserts! (> batch-size u0) ERR-INVALID-PARAMETERS)
    (asserts! (> expiry-date manufacturing-date) ERR-INVALID-PARAMETERS)
    (asserts! (<= priority-level u5) ERR-INVALID-PARAMETERS)
    (asserts! (is-none (map-get? batch-registry { batch-id: batch-id })) ERR-BATCH-EXISTS)
    (asserts! (< (var-get total-batches) MAX-BATCHES) ERR-INVALID-PARAMETERS)
    
    (map-set batch-registry
      { batch-id: batch-id }
      {
        product-name: product-name,
        batch-size: batch-size,
        manufacturing-date: manufacturing-date,
        expiry-date: expiry-date,
        manufacturing-site: manufacturing-site,
        batch-status: "registered",
        quality-officer: tx-sender,
        registered-date: block-height,
        priority-level: priority-level,
        regulatory-status: "pending"
      }
    )
    
    (increment-batch-count)
    (ok batch-id)
  )
)

;; Submit quality assessment for batch
(define-public (submit-quality-assessment
  (batch-id (string-ascii 50))
  (overall-quality-score uint)
  (tests-completed uint)
  (tests-passed uint)
  (tests-failed uint)
  (critical-tests-passed bool)
  (deviation-count uint)
  )
  (begin
    (asserts! (is-batch-authorized batch-id) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? batch-registry { batch-id: batch-id })) ERR-BATCH-NOT-FOUND)
    (asserts! (<= overall-quality-score u100) ERR-INVALID-PARAMETERS)
    (asserts! (is-eq tests-completed (+ tests-passed tests-failed)) ERR-INVALID-PARAMETERS)
    
    (map-set quality-assessments
      { batch-id: batch-id }
      {
        overall-quality-score: overall-quality-score,
        tests-completed: tests-completed,
        tests-passed: tests-passed,
        tests-failed: tests-failed,
        critical-tests-passed: critical-tests-passed,
        assessment-date: block-height,
        assessed-by: tx-sender,
        assessment-status: "completed",
        deviation-count: deviation-count,
        corrective-actions: ""
      }
    )
    
    (update-average-quality overall-quality-score)
    (ok overall-quality-score)
  )
)

;; Make batch release decision
(define-public (make-release-decision
  (batch-id (string-ascii 50))
  (release-decision (string-ascii 20))
  (release-notes (string-ascii 500))
  (conditions (string-ascii 300))
  (certificate-number (string-ascii 100))
  (valid-until uint)
  )
  (begin
    (asserts! (is-batch-authorized batch-id) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? batch-registry { batch-id: batch-id })) ERR-BATCH-NOT-FOUND)
    (asserts! (is-some (map-get? quality-assessments { batch-id: batch-id })) ERR-INSUFFICIENT-TESTING)
    
    ;; Check if batch already has a release decision
    (asserts! (is-none (map-get? release-decisions { batch-id: batch-id })) ERR-BATCH-ALREADY-RELEASED)
    
    (let (
      (assessment (unwrap! (map-get? quality-assessments { batch-id: batch-id }) ERR-BATCH-NOT-FOUND))
      (quality-score (get overall-quality-score assessment))
      (tests-completed (get tests-completed assessment))
      (critical-passed (get critical-tests-passed assessment))
      (approved (is-eq release-decision "approved"))
    )
      
      ;; Validate release criteria if approving
      (if approved
        (asserts! (meets-release-criteria quality-score tests-completed critical-passed) ERR-QUALITY-FAILURE)
        true
      )
      
      (map-set release-decisions
        { batch-id: batch-id }
        {
          release-decision: release-decision,
          decision-date: block-height,
          decision-maker: tx-sender,
          release-notes: release-notes,
          conditions: conditions,
          regulatory-approval: approved,
          certificate-number: certificate-number,
          valid-until: valid-until,
          distribution-authorized: approved
        }
      )
      
      ;; Update batch status
      (match (map-get? batch-registry { batch-id: batch-id })
        batch (map-set batch-registry
          { batch-id: batch-id }
          (merge batch {
            batch-status: release-decision,
            regulatory-status: (if approved "approved" "rejected")
          })
        )
        false
      )
      
      ;; Update statistics
      (if approved
        (increment-release-count)
        (increment-rejection-count)
      )
      
      (ok release-decision)
    )
  )
)

;; Create quality approval workflow
(define-public (create-quality-approval
  (batch-id (string-ascii 50))
  (approval-type (string-ascii 50))
  (approval-status (string-ascii 20))
  (comments (string-ascii 500))
  (escalation-required bool)
  )
  (begin
    (asserts! (is-batch-authorized batch-id) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? batch-registry { batch-id: batch-id })) ERR-BATCH-NOT-FOUND)
    
    (let ((approval-id (var-get total-batches)))
      (map-set quality-approvals
        { approval-id: approval-id }
        {
          batch-id: batch-id,
          approval-type: approval-type,
          approver: tx-sender,
          approval-date: block-height,
          approval-status: approval-status,
          comments: comments,
          escalation-required: escalation-required,
          next-approver: tx-sender
        }
      )
      
      (ok approval-id)
    )
  )
)

;; Issue compliance certificate
(define-public (issue-compliance-certificate
  (certificate-id (string-ascii 50))
  (batch-id (string-ascii 50))
  (certificate-type (string-ascii 100))
  (issuing-authority (string-ascii 100))
  (certificate-data (string-ascii 500))
  (validity-period uint)
  (compliance-score uint)
  )
  (begin
    (asserts! (is-batch-authorized batch-id) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? batch-registry { batch-id: batch-id })) ERR-BATCH-NOT-FOUND)
    (asserts! (<= compliance-score u100) ERR-INVALID-PARAMETERS)
    (asserts! (> validity-period u0) ERR-INVALID-PARAMETERS)
    
    (map-set compliance-certificates
      { certificate-id: certificate-id }
      {
        batch-id: batch-id,
        certificate-type: certificate-type,
        issuing-authority: issuing-authority,
        certificate-data: certificate-data,
        issue-date: block-height,
        validity-period: validity-period,
        compliance-score: compliance-score,
        audit-trail: ""
      }
    )
    
    (ok certificate-id)
  )
)

;; Record deviation and corrective action
(define-public (record-deviation
  (batch-id (string-ascii 50))
  (deviation-type (string-ascii 100))
  (severity uint)
  (description (string-ascii 500))
  (corrective-action (string-ascii 300))
  )
  (begin
    (asserts! (is-batch-authorized batch-id) ERR-NOT-AUTHORIZED)
    (asserts! (is-some (map-get? batch-registry { batch-id: batch-id })) ERR-BATCH-NOT-FOUND)
    (asserts! (<= severity u5) ERR-INVALID-PARAMETERS)
    
    (let ((deviation-id (var-get total-batches)))
      (map-set deviation-records
        { deviation-id: deviation-id }
        {
          batch-id: batch-id,
          deviation-type: deviation-type,
          severity: severity,
          description: description,
          root-cause: "",
          corrective-action: corrective-action,
          preventive-action: "",
          status: "open",
          reported-by: tx-sender,
          report-date: block-height,
          closure-date: u0
        }
      )
      
      (ok deviation-id)
    )
  )
)

;; Read-only functions

;; Get batch information
(define-read-only (get-batch (batch-id (string-ascii 50)))
  (map-get? batch-registry { batch-id: batch-id })
)

;; Get quality assessment
(define-read-only (get-quality-assessment (batch-id (string-ascii 50)))
  (map-get? quality-assessments { batch-id: batch-id })
)

;; Get release decision
(define-read-only (get-release-decision (batch-id (string-ascii 50)))
  (map-get? release-decisions { batch-id: batch-id })
)

;; Get quality approval
(define-read-only (get-quality-approval (approval-id uint))
  (map-get? quality-approvals { approval-id: approval-id })
)

;; Get compliance certificate
(define-read-only (get-compliance-certificate (certificate-id (string-ascii 50)))
  (map-get? compliance-certificates { certificate-id: certificate-id })
)

;; Get deviation record
(define-read-only (get-deviation-record (deviation-id uint))
  (map-get? deviation-records { deviation-id: deviation-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-batches: (var-get total-batches),
    total-releases: (var-get total-releases),
    total-rejections: (var-get total-rejections),
    average-quality-score: (var-get average-quality-score),
    contract-owner: CONTRACT-OWNER
  }
)
