;; verification-network
;; Coordinates credential verification between educational institutions and employers

;; Constants
(define-constant ERR-UNAUTHORIZED u1)
(define-constant ERR-NOT-FOUND u2)
(define-constant ERR-ALREADY-EXISTS u3)
(define-constant ERR-INVALID-VERIFIER u4)
(define-constant ERR-VERIFICATION-FAILED u5)
(define-constant ERR-FRAUD-DETECTED u6)
(define-constant ERR-INVALID-REQUEST u7)

;; Data Variables
(define-data-var contract-owner principal tx-sender)
(define-data-var next-verifier-id uint u1)
(define-data-var next-verification-id uint u1)
(define-data-var fraud-threshold uint u3)

;; Data Maps
(define-map registered-verifiers
    { verifier: principal }
    {
        organization-name: (string-ascii 100),
        verification-type: (string-ascii 30),
        reputation-score: uint,
        total-verifications: uint,
        successful-verifications: uint,
        registration-date: uint,
        status: (string-ascii 20),
        verifier-id: uint
    }
)

(define-map verification-requests
    { verification-id: uint }
    {
        requester: principal,
        credential-id: uint,
        credential-issuer: principal,
        verification-type: (string-ascii 30),
        request-date: uint,
        completion-date: (optional uint),
        result: (optional (string-ascii 20)),
        verifier: (optional principal),
        evidence-hash: (optional (buff 32)),
        status: (string-ascii 20)
    }
)

(define-map accreditation-standards
    { standard-id: (string-ascii 50) }
    {
        description: (string-ascii 200),
        requirements: (list 10 (string-ascii 100)),
        issuing-authority: principal,
        valid-from: uint,
        valid-until: (optional uint),
        status: (string-ascii 20)
    }
)

(define-map institution-accreditations
    { institution: principal }
    {
        accredited-standards: (list 20 (string-ascii 50)),
        accreditation-date: uint,
        expiry-date: (optional uint),
        accrediting-body: principal,
        status: (string-ascii 20)
    }
)

(define-map fraud-reports
    { report-id: uint }
    {
        reporter: principal,
        reported-credential: uint,
        reported-institution: principal,
        fraud-type: (string-ascii 50),
        evidence-description: (string-ascii 300),
        report-date: uint,
        investigation-status: (string-ascii 20),
        resolution: (optional (string-ascii 100))
    }
)

(define-map verification-network-nodes
    { node: principal }
    {
        node-type: (string-ascii 30),
        geographic-region: (string-ascii 50),
        specialization: (string-ascii 50),
        uptime-score: uint,
        last-active: uint,
        total-validations: uint,
        node-status: (string-ascii 20)
    }
)

(define-map institutional-authorities
    { institution: principal }
    {
        authority-level: uint,
        authorized-credentials: (list 50 (string-ascii 50)),
        authorization-date: uint,
        authorizing-body: principal,
        review-date: (optional uint),
        status: (string-ascii 20)
    }
)

;; Private Functions
(define-private (is-contract-owner)
    (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-registered-verifier (verifier principal))
    (match (map-get? registered-verifiers { verifier: verifier })
        verifier-data (is-eq (get status verifier-data) "active")
        false
    )
)

(define-private (calculate-reputation-score (successful uint) (total uint))
    (if (> total u0)
        (/ (* successful u100) total)
        u0
    )
)

(define-private (update-verifier-stats (verifier principal) (success bool))
    (match (map-get? registered-verifiers { verifier: verifier })
        verifier-data
        (let (
            (new-total (+ (get total-verifications verifier-data) u1))
            (new-successful (if success 
                (+ (get successful-verifications verifier-data) u1)
                (get successful-verifications verifier-data)
            ))
            (new-reputation (calculate-reputation-score new-successful new-total))
        )
            (map-set registered-verifiers
                { verifier: verifier }
                (merge verifier-data {
                    total-verifications: new-total,
                    successful-verifications: new-successful,
                    reputation-score: new-reputation
                })
            )
            (ok true)
        )
        (err ERR-NOT-FOUND)
    )
)

(define-private (check-fraud-indicators (credential-id uint) (issuer principal))
    ;; Simple fraud check - count reports against this credential/issuer
    (let (
        (fraud-count u0) ;; In a real implementation, this would count fraud reports
    )
        (< fraud-count (var-get fraud-threshold))
    )
)

;; Public Functions

;; Register a new verifier in the network
(define-public (register-verifier
    (verifier principal)
    (organization-name (string-ascii 100))
    (verification-type (string-ascii 30))
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (asserts! (is-none (map-get? registered-verifiers { verifier: verifier })) (err ERR-ALREADY-EXISTS))
        (let (
            (verifier-id (var-get next-verifier-id))
        )
            (map-set registered-verifiers
                { verifier: verifier }
                {
                    organization-name: organization-name,
                    verification-type: verification-type,
                    reputation-score: u100,
                    total-verifications: u0,
                    successful-verifications: u0,
                    registration-date: stacks-block-height,
                    status: "active",
                    verifier-id: verifier-id
                }
            )
            (var-set next-verifier-id (+ verifier-id u1))
            (ok verifier-id)
        )
    )
)

;; Submit a credential verification request
(define-public (request-verification
    (credential-id uint)
    (credential-issuer principal)
    (verification-type (string-ascii 30))
)
    (let (
        (verification-id (var-get next-verification-id))
    )
        (asserts! (check-fraud-indicators credential-id credential-issuer) (err ERR-FRAUD-DETECTED))
        (map-set verification-requests
            { verification-id: verification-id }
            {
                requester: tx-sender,
                credential-id: credential-id,
                credential-issuer: credential-issuer,
                verification-type: verification-type,
                request-date: stacks-block-height,
                completion-date: none,
                result: none,
                verifier: none,
                evidence-hash: none,
                status: "pending"
            }
        )
        (var-set next-verification-id (+ verification-id u1))
        (print { event: "verification-requested", verification-id: verification-id, credential-id: credential-id })
        (ok verification-id)
    )
)

;; Complete a verification process
(define-public (complete-verification
    (verification-id uint)
    (result (string-ascii 20))
    (evidence-hash (buff 32))
)
    (let (
        (verification-data (unwrap! (map-get? verification-requests { verification-id: verification-id }) (err ERR-NOT-FOUND)))
    )
        (asserts! (is-registered-verifier tx-sender) (err ERR-INVALID-VERIFIER))
        (asserts! (is-eq (get status verification-data) "pending") (err ERR-INVALID-REQUEST))
        
        (map-set verification-requests
            { verification-id: verification-id }
            (merge verification-data {
                completion-date: (some stacks-block-height),
                result: (some result),
                verifier: (some tx-sender),
                evidence-hash: (some evidence-hash),
                status: "completed"
            })
        )
        
        (unwrap! (update-verifier-stats tx-sender (is-eq result "verified")) (err ERR-VERIFICATION-FAILED))
        
        (print { event: "verification-completed", verification-id: verification-id, result: result })
        (ok true)
    )
)

;; Register accreditation standard
(define-public (register-standard
    (standard-id (string-ascii 50))
    (description (string-ascii 200))
    (requirements (list 10 (string-ascii 100)))
    (valid-until (optional uint))
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (asserts! (is-none (map-get? accreditation-standards { standard-id: standard-id })) (err ERR-ALREADY-EXISTS))
        (map-set accreditation-standards
            { standard-id: standard-id }
            {
                description: description,
                requirements: requirements,
                issuing-authority: tx-sender,
                valid-from: stacks-block-height,
                valid-until: valid-until,
                status: "active"
            }
        )
        (ok true)
    )
)

;; Accredit an institution
(define-public (accredit-institution
    (institution principal)
    (standards (list 20 (string-ascii 50)))
    (expiry-date (optional uint))
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (map-set institution-accreditations
            { institution: institution }
            {
                accredited-standards: standards,
                accreditation-date: stacks-block-height,
                expiry-date: expiry-date,
                accrediting-body: tx-sender,
                status: "active"
            }
        )
        (print { event: "institution-accredited", institution: institution })
        (ok true)
    )
)

;; Report potential fraud
(define-public (report-fraud
    (credential-id uint)
    (institution principal)
    (fraud-type (string-ascii 50))
    (evidence-description (string-ascii 300))
)
    (let (
        (report-id (var-get next-verification-id)) ;; Reusing counter for simplicity
    )
        (map-set fraud-reports
            { report-id: report-id }
            {
                reporter: tx-sender,
                reported-credential: credential-id,
                reported-institution: institution,
                fraud-type: fraud-type,
                evidence-description: evidence-description,
                report-date: stacks-block-height,
                investigation-status: "open",
                resolution: none
            }
        )
        (var-set next-verification-id (+ report-id u1))
        (print { event: "fraud-reported", report-id: report-id, credential-id: credential-id })
        (ok report-id)
    )
)

;; Add verification network node
(define-public (add-network-node
    (node principal)
    (node-type (string-ascii 30))
    (geographic-region (string-ascii 50))
    (specialization (string-ascii 50))
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (map-set verification-network-nodes
            { node: node }
            {
                node-type: node-type,
                geographic-region: geographic-region,
                specialization: specialization,
                uptime-score: u100,
                last-active: stacks-block-height,
                total-validations: u0,
                node-status: "active"
            }
        )
        (ok true)
    )
)

;; Set institutional authority
(define-public (set-institutional-authority
    (institution principal)
    (authority-level uint)
    (authorized-credentials (list 50 (string-ascii 50)))
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (map-set institutional-authorities
            { institution: institution }
            {
                authority-level: authority-level,
                authorized-credentials: authorized-credentials,
                authorization-date: stacks-block-height,
                authorizing-body: tx-sender,
                review-date: none,
                status: "active"
            }
        )
        (ok true)
    )
)

;; Read-only Functions

;; Get verifier information
(define-read-only (get-verifier-info (verifier principal))
    (map-get? registered-verifiers { verifier: verifier })
)

;; Get verification request details
(define-read-only (get-verification-request (verification-id uint))
    (map-get? verification-requests { verification-id: verification-id })
)

;; Get accreditation standard
(define-read-only (get-accreditation-standard (standard-id (string-ascii 50)))
    (map-get? accreditation-standards { standard-id: standard-id })
)

;; Get institution accreditation
(define-read-only (get-institution-accreditation (institution principal))
    (map-get? institution-accreditations { institution: institution })
)

;; Get fraud report
(define-read-only (get-fraud-report (report-id uint))
    (map-get? fraud-reports { report-id: report-id })
)

;; Get network node info
(define-read-only (get-network-node (node principal))
    (map-get? verification-network-nodes { node: node })
)

;; Get institutional authority
(define-read-only (get-institutional-authority (institution principal))
    (map-get? institutional-authorities { institution: institution })
)

;; Check if institution is authorized for specific credential type
(define-read-only (is-authorized-for-credential 
    (institution principal) 
    (credential-type (string-ascii 50))
)
    (match (map-get? institutional-authorities { institution: institution })
        authority-data
        (and 
            (is-eq (get status authority-data) "active")
            (is-some (index-of (get authorized-credentials authority-data) credential-type))
        )
        false
    )
)

;; Validate credential through network
(define-read-only (validate-credential-network
    (credential-id uint)
    (issuer principal)
    (credential-type (string-ascii 50))
)
    (and
        (is-authorized-for-credential issuer credential-type)
        (check-fraud-indicators credential-id issuer)
        (match (map-get? institution-accreditations { institution: issuer })
            accreditation (is-eq (get status accreditation) "active")
            false
        )
    )
)

