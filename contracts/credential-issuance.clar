;; credential-issuance
;; Issues tamper-proof educational certificates and micro-credentials with institutional verification

;; Constants
(define-constant ERR-UNAUTHORIZED u1)
(define-constant ERR-INVALID-CREDENTIAL u2)
(define-constant ERR-ALREADY-EXISTS u3)
(define-constant ERR-NOT-FOUND u4)
(define-constant ERR-INVALID-ISSUER u5)
(define-constant ERR-EXPIRED-CREDENTIAL u6)
(define-constant ERR-TRANSFER-FAILED u7)

;; Data Variables
(define-data-var contract-owner principal tx-sender)
(define-data-var next-credential-id uint u1)
(define-data-var next-issuer-id uint u1)

;; Data Maps
(define-map credentials
    { credential-id: uint }
    {
        recipient: principal,
        issuer: principal,
        credential-type: (string-ascii 50),
        subject: (string-ascii 100),
        grade: (string-ascii 10),
        credits: uint,
        issue-date: uint,
        expiry-date: (optional uint),
        hash: (buff 32),
        status: (string-ascii 20),
        competencies: (list 10 (string-ascii 50))
    }
)

(define-map authorized-issuers
    { issuer: principal }
    {
        institution-name: (string-ascii 100),
        accreditation-level: (string-ascii 30),
        authorized-by: principal,
        authorization-date: uint,
        status: (string-ascii 20),
        issuer-id: uint
    }
)

(define-map recipient-credentials
    { recipient: principal }
    { credential-ids: (list 100 uint) }
)

(define-map issuer-credentials
    { issuer: principal }
    { credential-ids: (list 1000 uint) }
)

(define-map credential-transfers
    { credential-id: uint }
    {
        from-institution: principal,
        to-institution: principal,
        transfer-date: uint,
        approved-by: principal,
        status: (string-ascii 20)
    }
)

(define-map competency-mappings
    { competency: (string-ascii 50) }
    {
        description: (string-ascii 200),
        category: (string-ascii 30),
        level: uint,
        prerequisites: (list 5 (string-ascii 50))
    }
)

;; Private Functions
(define-private (is-contract-owner)
    (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-authorized-issuer (issuer principal))
    (match (map-get? authorized-issuers { issuer: issuer })
        issuer-data (is-eq (get status issuer-data) "active")
        false
    )
)

(define-private (add-credential-to-recipient (recipient principal) (credential-id uint))
    (let (
        (current-credentials (default-to (list) (get credential-ids (map-get? recipient-credentials { recipient: recipient }))))
    )
        (map-set recipient-credentials
            { recipient: recipient }
            { credential-ids: (unwrap! (as-max-len? (append current-credentials credential-id) u100) (err ERR-INVALID-CREDENTIAL)) }
        )
        (ok true)
    )
)

(define-private (add-credential-to-issuer (issuer principal) (credential-id uint))
    (let (
        (current-credentials (default-to (list) (get credential-ids (map-get? issuer-credentials { issuer: issuer }))))
    )
        (map-set issuer-credentials
            { issuer: issuer }
            { credential-ids: (unwrap! (as-max-len? (append current-credentials credential-id) u1000) (err ERR-INVALID-CREDENTIAL)) }
        )
        (ok true)
    )
)

(define-private (validate-competencies (competencies (list 10 (string-ascii 50))))
    (fold validate-single-competency competencies (ok true))
)

(define-private (validate-single-competency (competency (string-ascii 50)) (acc (response bool uint)))
    (if (is-ok acc)
        (if (is-some (map-get? competency-mappings { competency: competency }))
            (ok true)
            acc
        )
        acc
    )
)

;; Public Functions

;; Register a new authorized issuer
(define-public (register-issuer 
    (issuer principal) 
    (institution-name (string-ascii 100))
    (accreditation-level (string-ascii 30))
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (asserts! (is-none (map-get? authorized-issuers { issuer: issuer })) (err ERR-ALREADY-EXISTS))
        (let (
            (issuer-id (var-get next-issuer-id))
        )
            (map-set authorized-issuers
                { issuer: issuer }
                {
                    institution-name: institution-name,
                    accreditation-level: accreditation-level,
                    authorized-by: tx-sender,
                    authorization-date: stacks-block-height,
                    status: "active",
                    issuer-id: issuer-id
                }
            )
            (var-set next-issuer-id (+ issuer-id u1))
            (ok issuer-id)
        )
    )
)

;; Issue a new credential
(define-public (issue-credential
    (recipient principal)
    (credential-type (string-ascii 50))
    (subject (string-ascii 100))
    (grade (string-ascii 10))
    (credits uint)
    (expiry-date (optional uint))
    (credential-hash (buff 32))
    (competencies (list 10 (string-ascii 50)))
)
    (let (
        (credential-id (var-get next-credential-id))
    )
        (asserts! (is-authorized-issuer tx-sender) (err ERR-INVALID-ISSUER))
        (asserts! (is-ok (validate-competencies competencies)) (err ERR-INVALID-CREDENTIAL))
        (map-set credentials
            { credential-id: credential-id }
            {
                recipient: recipient,
                issuer: tx-sender,
                credential-type: credential-type,
                subject: subject,
                grade: grade,
                credits: credits,
                issue-date: stacks-block-height,
                expiry-date: expiry-date,
                hash: credential-hash,
                status: "active",
                competencies: competencies
            }
        )
        (unwrap! (add-credential-to-recipient recipient credential-id) (err ERR-INVALID-CREDENTIAL))
        (unwrap! (add-credential-to-issuer tx-sender credential-id) (err ERR-INVALID-CREDENTIAL))
        (var-set next-credential-id (+ credential-id u1))
        (print { event: "credential-issued", credential-id: credential-id, recipient: recipient, issuer: tx-sender })
        (ok credential-id)
    )
)

;; Transfer credential between institutions
(define-public (transfer-credential
    (credential-id uint)
    (to-institution principal)
)
    (let (
        (credential-data (unwrap! (map-get? credentials { credential-id: credential-id }) (err ERR-NOT-FOUND)))
    )
        (asserts! (is-eq (get issuer credential-data) tx-sender) (err ERR-UNAUTHORIZED))
        (asserts! (is-authorized-issuer to-institution) (err ERR-INVALID-ISSUER))
        (asserts! (is-eq (get status credential-data) "active") (err ERR-INVALID-CREDENTIAL))
        
        ;; Record transfer
        (map-set credential-transfers
            { credential-id: credential-id }
            {
                from-institution: tx-sender,
                to-institution: to-institution,
                transfer-date: stacks-block-height,
                approved-by: tx-sender,
                status: "completed"
            }
        )
        
        ;; Update credential issuer
        (map-set credentials
            { credential-id: credential-id }
            (merge credential-data { issuer: to-institution })
        )
        
        (print { event: "credential-transferred", credential-id: credential-id, from: tx-sender, to: to-institution })
        (ok true)
    )
)

;; Revoke a credential
(define-public (revoke-credential (credential-id uint))
    (let (
        (credential-data (unwrap! (map-get? credentials { credential-id: credential-id }) (err ERR-NOT-FOUND)))
    )
        (asserts! (is-eq (get issuer credential-data) tx-sender) (err ERR-UNAUTHORIZED))
        (map-set credentials
            { credential-id: credential-id }
            (merge credential-data { status: "revoked" })
        )
        (print { event: "credential-revoked", credential-id: credential-id, issuer: tx-sender })
        (ok true)
    )
)

;; Add competency mapping
(define-public (add-competency
    (competency (string-ascii 50))
    (description (string-ascii 200))
    (category (string-ascii 30))
    (level uint)
    (prerequisites (list 5 (string-ascii 50)))
)
    (begin
        (asserts! (is-contract-owner) (err ERR-UNAUTHORIZED))
        (map-set competency-mappings
            { competency: competency }
            {
                description: description,
                category: category,
                level: level,
                prerequisites: prerequisites
            }
        )
        (ok true)
    )
)

;; Read-only functions

;; Get credential details
(define-read-only (get-credential (credential-id uint))
    (map-get? credentials { credential-id: credential-id })
)

;; Get issuer information
(define-read-only (get-issuer-info (issuer principal))
    (map-get? authorized-issuers { issuer: issuer })
)

;; Get recipient's credentials
(define-read-only (get-recipient-credentials (recipient principal))
    (map-get? recipient-credentials { recipient: recipient })
)

;; Get issuer's credentials
(define-read-only (get-issuer-credentials (issuer principal))
    (map-get? issuer-credentials { issuer: issuer })
)

;; Get credential transfer history
(define-read-only (get-transfer-history (credential-id uint))
    (map-get? credential-transfers { credential-id: credential-id })
)

;; Get competency details
(define-read-only (get-competency (competency (string-ascii 50)))
    (map-get? competency-mappings { competency: competency })
)

;; Verify credential validity
(define-read-only (verify-credential (credential-id uint))
    (match (map-get? credentials { credential-id: credential-id })
        credential-data
        (let (
            (is-active (is-eq (get status credential-data) "active"))
            (is-not-expired 
                (match (get expiry-date credential-data)
                    expiry (< stacks-block-height expiry)
                    true
                )
            )
            (issuer-valid (is-authorized-issuer (get issuer credential-data)))
        )
            (and is-active is-not-expired issuer-valid)
        )
        false
    )
)

;; Get next credential ID
(define-read-only (get-next-credential-id)
    (var-get next-credential-id)
)

;; Get contract owner
(define-read-only (get-contract-owner)
    (var-get contract-owner)
)

