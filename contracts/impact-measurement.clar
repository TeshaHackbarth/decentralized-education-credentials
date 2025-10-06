;; impact-measurement
;; Tracks charitable project outcomes and impact metrics through verified reporting

;; Constants
(define-constant ERR-UNAUTHORIZED u1)
(define-constant ERR-NOT-FOUND u2)
(define-constant ERR-ALREADY-EXISTS u3)
(define-constant ERR-INVALID-METRICS u4)
(define-constant ERR-INSUFFICIENT-FUNDS u5)
(define-constant ERR-VERIFICATION-FAILED u6)
(define-constant ERR-INVALID-BENEFICIARY u7)

;; Data Variables
(define-data-var contract-owner principal tx-sender)
(define-data-var next-project-id uint u1)
(define-data-var next-outcome-id uint u1)
(define-data-var total-funding-released uint u0)

;; Data Maps
(define-map educational-projects
    { project-id: uint }
    {
        organization: principal,
        project-name: (string-ascii 100),
        target-beneficiaries: uint,
        funding-goal: uint,
        funding-released: uint,
        start-date: uint,
        end-date: (optional uint),
        project-status: (string-ascii 20),
        impact-categories: (list 10 (string-ascii 50))
    }
)

(define-map outcome-metrics
    { outcome-id: uint }
    {
        project-id: uint,
        metric-type: (string-ascii 50),
        baseline-value: uint,
        target-value: uint,
        current-value: uint,
        measurement-date: uint,
        verification-status: (string-ascii 20),
        verifier: (optional principal),
        evidence-hash: (optional (buff 32))
    }
)

(define-map verified-beneficiaries
    { beneficiary-id: principal }
    {
        project-id: uint,
        enrollment-date: uint,
        completion-status: (string-ascii 20),
        progress-indicators: (list 20 uint),
        achievements: (list 10 (string-ascii 50)),
        verification-date: uint,
        verifier: principal
    }
)

(define-map impact-reports
    { project-id: uint, report-period: uint }
    {
        reporting-organization: principal,
        report-date: uint,
        beneficiaries-served: uint,
        completion-rate: uint,
        satisfaction-score: uint,
        key-outcomes: (list 15 (string-ascii 100)),
        challenges-faced: (list 10 (string-ascii 150)),
        report-hash: (buff 32),
        verification-status: (string-ascii 20)
    }
)

(define-map performance-milestones
    { project-id: uint, milestone-id: uint }
    {
        description: (string-ascii 200),
        target-date: uint,
        completion-date: (optional uint),
        success-criteria: (list 5 (string-ascii 100)),
        funding-release-amount: uint,
        milestone-status: (string-ascii 20),
        evidence-provided: (optional (buff 32))
    }
)

(define-map donor-impact-tracking
    { donor: principal }
    {
        total-donated: uint,
        projects-supported: (list 50 uint),
        impact-score: uint,
        last-donation-date: uint,
        verification-level: (string-ascii 20)
    }
)

(define-map aid-distribution-records
    { distribution-id: uint }
    {
        project-id: uint,
        beneficiary: principal,
        aid-type: (string-ascii 50),
        amount-or-quantity: uint,
        distribution-date: uint,
        distributor: principal,
        verification-hash: (buff 32),
        status: (string-ascii 20)
    }
)

;; Private Functions
(define-private (is-contract-owner)
    (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-project-organization (project-id uint) (organization principal))
    (match (map-get? educational-projects { project-id: project-id })
        project-data (is-eq (get organization project-data) organization)
        false
    )
)

(define-private (calculate-completion-rate (completed uint) (total uint))
    (if (> total u0)
        (/ (* completed u100) total)
        u0
    )
)

(define-private (update-impact-score (donor principal) (donation-amount uint))
    (let (
        (current-data (default-to 
            { total-donated: u0, projects-supported: (list), impact-score: u0, last-donation-date: u0, verification-level: "unverified" }
            (map-get? donor-impact-tracking { donor: donor })
        ))
        (new-total (+ (get total-donated current-data) donation-amount))
        (new-score (+ (get impact-score current-data) (/ donation-amount u100)))
    )
        (map-set donor-impact-tracking
            { donor: donor }
            (merge current-data {
                total-donated: new-total,
                impact-score: new-score,
                last-donation-date: stacks-block-height
            })
        )
        (ok true)
    )
)

(define-private (validate-outcome-metrics (target uint) (current uint))
    (and (> target u0) (<= current target))
)

;; Public Functions

;; Register a new educational project
(define-public (register-project
    (organization principal)
    (project-name (string-ascii 100))
    (target-beneficiaries uint)
    (funding-goal uint)
    (impact-categories (list 10 (string-ascii 50)))
)
    (let (
        (project-id (var-get next-project-id))
    )
        (asserts! (> target-beneficiaries u0) (err ERR-INVALID-METRICS))
        (asserts! (> funding-goal u0) (err ERR-INVALID-METRICS))
        (map-set educational-projects
            { project-id: project-id }
            {
                organization: organization,
                project-name: project-name,
                target-beneficiaries: target-beneficiaries,
                funding-goal: funding-goal,
                funding-released: u0,
                start-date: stacks-block-height,
                end-date: none,
                project-status: "active",
                impact-categories: impact-categories
            }
        )
        (var-set next-project-id (+ project-id u1))
        (print { event: "project-registered", project-id: project-id, organization: organization })
        (ok project-id)
    )
)

;; Track outcome metrics for a project
(define-public (track-outcome
    (project-id uint)
    (metric-type (string-ascii 50))
    (baseline-value uint)
    (target-value uint)
    (current-value uint)
)
    (let (
        (outcome-id (var-get next-outcome-id))
    )
        (asserts! (is-some (map-get? educational-projects { project-id: project-id })) (err ERR-NOT-FOUND))
        (asserts! (validate-outcome-metrics target-value current-value) (err ERR-INVALID-METRICS))
        (map-set outcome-metrics
            { outcome-id: outcome-id }
            {
                project-id: project-id,
                metric-type: metric-type,
                baseline-value: baseline-value,
                target-value: target-value,
                current-value: current-value,
                measurement-date: stacks-block-height,
                verification-status: "pending",
                verifier: none,
                evidence-hash: none
            }
        )
        (var-set next-outcome-id (+ outcome-id u1))
        (print { event: "outcome-tracked", outcome-id: outcome-id, project-id: project-id })
        (ok outcome-id)
    )
)

;; Verify a beneficiary for a project
(define-public (verify-beneficiary
    (beneficiary principal)
    (project-id uint)
    (achievements (list 10 (string-ascii 50)))
)
    (begin
        (asserts! (is-some (map-get? educational-projects { project-id: project-id })) (err ERR-NOT-FOUND))
        (asserts! (is-none (map-get? verified-beneficiaries { beneficiary-id: beneficiary })) (err ERR-ALREADY-EXISTS))
        (map-set verified-beneficiaries
            { beneficiary-id: beneficiary }
            {
                project-id: project-id,
                enrollment-date: stacks-block-height,
                completion-status: "enrolled",
                progress-indicators: (list),
                achievements: achievements,
                verification-date: stacks-block-height,
                verifier: tx-sender
            }
        )
        (print { event: "beneficiary-verified", beneficiary: beneficiary, project-id: project-id })
        (ok true)
    )
)

;; Generate impact report for a project
(define-public (generate-impact-report
    (project-id uint)
    (report-period uint)
    (beneficiaries-served uint)
    (completion-rate uint)
    (satisfaction-score uint)
    (key-outcomes (list 15 (string-ascii 100)))
    (challenges-faced (list 10 (string-ascii 150)))
    (report-hash (buff 32))
)
    (begin
        (asserts! (is-project-organization project-id tx-sender) (err ERR-UNAUTHORIZED))
        (asserts! (<= completion-rate u100) (err ERR-INVALID-METRICS))
        (asserts! (<= satisfaction-score u100) (err ERR-INVALID-METRICS))
        (map-set impact-reports
            { project-id: project-id, report-period: report-period }
            {
                reporting-organization: tx-sender,
                report-date: stacks-block-height,
                beneficiaries-served: beneficiaries-served,
                completion-rate: completion-rate,
                satisfaction-score: satisfaction-score,
                key-outcomes: key-outcomes,
                challenges-faced: challenges-faced,
                report-hash: report-hash,
                verification-status: "submitted"
            }
        )
        (print { event: "impact-report-generated", project-id: project-id, report-period: report-period })
        (ok true)
    )
)

;; Set performance milestone for funding release
(define-public (set-performance-milestone
    (project-id uint)
    (milestone-id uint)
    (description (string-ascii 200))
    (target-date uint)
    (success-criteria (list 5 (string-ascii 100)))
    (funding-release-amount uint)
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (asserts! (is-some (map-get? educational-projects { project-id: project-id })) (err ERR-NOT-FOUND))
        (map-set performance-milestones
            { project-id: project-id, milestone-id: milestone-id }
            {
                description: description,
                target-date: target-date,
                completion-date: none,
                success-criteria: success-criteria,
                funding-release-amount: funding-release-amount,
                milestone-status: "pending",
                evidence-provided: none
            }
        )
        (ok true)
    )
)

;; Complete milestone and trigger funding release
(define-public (complete-milestone
    (project-id uint)
    (milestone-id uint)
    (evidence-hash (buff 32))
)
    (let (
        (milestone-data (unwrap! (map-get? performance-milestones { project-id: project-id, milestone-id: milestone-id }) (err ERR-NOT-FOUND)))
        (project-data (unwrap! (map-get? educational-projects { project-id: project-id }) (err ERR-NOT-FOUND)))
    )
        (asserts! (is-project-organization project-id tx-sender) (err ERR-UNAUTHORIZED))
        (asserts! (is-eq (get milestone-status milestone-data) "pending") (err ERR-INVALID-METRICS))
        
        ;; Update milestone status
        (map-set performance-milestones
            { project-id: project-id, milestone-id: milestone-id }
            (merge milestone-data {
                completion-date: (some stacks-block-height),
                milestone-status: "completed",
                evidence-provided: (some evidence-hash)
            })
        )
        
        ;; Update project funding released
        (let (
            (release-amount (get funding-release-amount milestone-data))
            (new-funding-released (+ (get funding-released project-data) release-amount))
        )
            (map-set educational-projects
                { project-id: project-id }
                (merge project-data { funding-released: new-funding-released })
            )
            (var-set total-funding-released (+ (var-get total-funding-released) release-amount))
        )
        
        (print { event: "milestone-completed", project-id: project-id, milestone-id: milestone-id })
        (ok true)
    )
)

;; Record aid distribution
(define-public (record-aid-distribution
    (distribution-id uint)
    (project-id uint)
    (beneficiary principal)
    (aid-type (string-ascii 50))
    (amount-or-quantity uint)
    (verification-hash (buff 32))
)
    (begin
        (asserts! (is-project-organization project-id tx-sender) (err ERR-UNAUTHORIZED))
        (asserts! (is-some (map-get? verified-beneficiaries { beneficiary-id: beneficiary })) (err ERR-INVALID-BENEFICIARY))
        (map-set aid-distribution-records
            { distribution-id: distribution-id }
            {
                project-id: project-id,
                beneficiary: beneficiary,
                aid-type: aid-type,
                amount-or-quantity: amount-or-quantity,
                distribution-date: stacks-block-height,
                distributor: tx-sender,
                verification-hash: verification-hash,
                status: "distributed"
            }
        )
        (print { event: "aid-distributed", distribution-id: distribution-id, beneficiary: beneficiary })
        (ok true)
    )
)

;; Track donor impact
(define-public (track-donor-impact
    (donor principal)
    (project-id uint)
    (donation-amount uint)
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (asserts! (is-some (map-get? educational-projects { project-id: project-id })) (err ERR-NOT-FOUND))
        (unwrap! (update-impact-score donor donation-amount) (err ERR-INVALID-METRICS))
        
        ;; Add project to donor's supported projects list
        (let (
            (donor-data (default-to 
                { total-donated: u0, projects-supported: (list), impact-score: u0, last-donation-date: u0, verification-level: "unverified" }
                (map-get? donor-impact-tracking { donor: donor })
            ))
            (updated-projects (unwrap! (as-max-len? (append (get projects-supported donor-data) project-id) u50) (err ERR-INVALID-METRICS)))
        )
            (map-set donor-impact-tracking
                { donor: donor }
                (merge donor-data { projects-supported: updated-projects })
            )
        )
        
        (print { event: "donor-impact-tracked", donor: donor, amount: donation-amount })
        (ok true)
    )
)

;; Read-only Functions

;; Get project details
(define-read-only (get-project-details (project-id uint))
    (map-get? educational-projects { project-id: project-id })
)

;; Get outcome metrics
(define-read-only (get-outcome-metrics (outcome-id uint))
    (map-get? outcome-metrics { outcome-id: outcome-id })
)

;; Get verified beneficiary info
(define-read-only (get-beneficiary-info (beneficiary principal))
    (map-get? verified-beneficiaries { beneficiary-id: beneficiary })
)

;; Get impact report
(define-read-only (get-impact-report (project-id uint) (report-period uint))
    (map-get? impact-reports { project-id: project-id, report-period: report-period })
)

;; Get performance milestone
(define-read-only (get-milestone (project-id uint) (milestone-id uint))
    (map-get? performance-milestones { project-id: project-id, milestone-id: milestone-id })
)

;; Get donor impact tracking
(define-read-only (get-donor-impact (donor principal))
    (map-get? donor-impact-tracking { donor: donor })
)

;; Get aid distribution record
(define-read-only (get-distribution-record (distribution-id uint))
    (map-get? aid-distribution-records { distribution-id: distribution-id })
)

;; Calculate project success rate
(define-read-only (calculate-project-success-rate (project-id uint))
    (match (map-get? educational-projects { project-id: project-id })
        project-data
        (let (
            (target (get target-beneficiaries project-data))
            ;; In a real implementation, this would count completed beneficiaries
            (completed u0)
        )
            (calculate-completion-rate completed target)
        )
        u0
    )
)

;; Get total funding released across all projects
(define-read-only (get-total-funding-released)
    (var-get total-funding-released)
)

