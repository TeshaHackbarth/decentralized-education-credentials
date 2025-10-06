;; reputation-system
;; Tracks freelancer and client performance with immutable feedback records

;; Constants
(define-constant ERR-UNAUTHORIZED u1)
(define-constant ERR-NOT-FOUND u2)
(define-constant ERR-ALREADY-EXISTS u3)
(define-constant ERR-INVALID-RATING u4)
(define-constant ERR-INVALID-SKILL u5)
(define-constant ERR-SELF-RATING u6)
(define-constant ERR-DUPLICATE-ENDORSEMENT u7)

;; Data Variables
(define-data-var contract-owner principal tx-sender)
(define-data-var next-feedback-id uint u1)
(define-data-var next-portfolio-id uint u1)
(define-data-var minimum-reputation-score uint u50)

;; Data Maps
(define-map user-profiles
    { user: principal }
    {
        user-type: (string-ascii 20),
        registration-date: uint,
        total-projects: uint,
        successful-projects: uint,
        overall-rating: uint,
        total-ratings: uint,
        verified-skills: (list 50 (string-ascii 50)),
        reputation-score: uint,
        profile-status: (string-ascii 20)
    }
)

(define-map feedback-records
    { feedback-id: uint }
    {
        project-id: uint,
        reviewer: principal,
        reviewed: principal,
        rating: uint,
        feedback-text: (string-ascii 500),
        skill-ratings: (list 10 { skill: (string-ascii 50), rating: uint }),
        review-date: uint,
        verification-status: (string-ascii 20),
        feedback-type: (string-ascii 30)
    }
)

(define-map skill-certifications
    { user: principal, skill: (string-ascii 50) }
    {
        certification-level: uint,
        certifying-authority: principal,
        certification-date: uint,
        expiry-date: (optional uint),
        evidence-hash: (buff 32),
        verification-count: uint,
        status: (string-ascii 20)
    }
)

(define-map professional-portfolios
    { portfolio-id: uint }
    {
        owner: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        skills-demonstrated: (list 20 (string-ascii 50)),
        project-links: (list 10 (string-ascii 200)),
        creation-date: uint,
        view-count: uint,
        endorsement-count: uint,
        portfolio-status: (string-ascii 20)
    }
)

(define-map work-history
    { user: principal, project-id: uint }
    {
        project-title: (string-ascii 100),
        role: (string-ascii 50),
        start-date: uint,
        end-date: (optional uint),
        employer: principal,
        project-outcome: (string-ascii 50),
        skills-used: (list 15 (string-ascii 50)),
        performance-rating: uint,
        verified: bool
    }
)

(define-map skill-endorsements
    { user: principal, skill: (string-ascii 50) }
    {
        endorsers: (list 100 principal),
        endorsement-count: uint,
        average-rating: uint,
        last-endorsement-date: uint,
        skill-level: (string-ascii 20)
    }
)

(define-map matching-preferences
    { user: principal }
    {
        preferred-skills: (list 30 (string-ascii 50)),
        minimum-rating: uint,
        preferred-experience-level: (string-ascii 20),
        budget-range: { min: uint, max: uint },
        availability-status: (string-ascii 20),
        geographic-preference: (string-ascii 50)
    }
)

(define-map project-requirements
    { project-id: uint }
    {
        client: principal,
        required-skills: (list 20 (string-ascii 50)),
        minimum-reputation: uint,
        budget: uint,
        project-duration: uint,
        experience-level: (string-ascii 20),
        project-category: (string-ascii 30),
        posting-date: uint
    }
)

;; Private Functions
(define-private (is-contract-owner)
    (is-eq tx-sender (var-get contract-owner))
)

(define-private (is-valid-rating (rating uint))
    (and (<= rating u100) (>= rating u1))
)

(define-private (calculate-reputation-score 
    (total-projects uint) 
    (successful-projects uint) 
    (overall-rating uint)
)
    (if (> total-projects u0)
        (let (
            (success-rate (/ (* successful-projects u100) total-projects))
            (weighted-score (+ (* success-rate u60) (* overall-rating u40)))
        )
            (/ weighted-score u100)
        )
        u0
    )
)

(define-private (update-user-reputation (user principal))
    (match (map-get? user-profiles { user: user })
        user-data
        (let (
            (new-reputation (calculate-reputation-score
                (get total-projects user-data)
                (get successful-projects user-data)
                (get overall-rating user-data)
            ))
        )
            (map-set user-profiles
                { user: user }
                (merge user-data { reputation-score: new-reputation })
            )
            (ok true)
        )
        (err ERR-NOT-FOUND)
    )
)

(define-private (add-skill-to-user (user principal) (skill (string-ascii 50)))
    (match (map-get? user-profiles { user: user })
        user-data
        (let (
            (current-skills (get verified-skills user-data))
            (updated-skills (unwrap! (as-max-len? (append current-skills skill) u50) (err ERR-INVALID-SKILL)))
        )
            (map-set user-profiles
                { user: user }
                (merge user-data { verified-skills: updated-skills })
            )
            (ok true)
        )
        (err ERR-NOT-FOUND)
    )
)

(define-private (check-skill-match 
    (required-skills (list 20 (string-ascii 50))) 
    (user-skills (list 50 (string-ascii 50)))
)
    ;; Simplified implementation - always returns true for demo purposes
    ;; In production, this would properly check skill overlap
    true
)

;; Public Functions

;; Register a new user profile
(define-public (register-user-profile
    (user principal)
    (user-type (string-ascii 20))
)
    (begin
        (asserts! (is-none (map-get? user-profiles { user: user })) (err ERR-ALREADY-EXISTS))
        (map-set user-profiles
            { user: user }
            {
                user-type: user-type,
                registration-date: stacks-block-height,
                total-projects: u0,
                successful-projects: u0,
                overall-rating: u0,
                total-ratings: u0,
                verified-skills: (list),
                reputation-score: u0,
                profile-status: "active"
            }
        )
        (print { event: "user-registered", user: user, user-type: user-type })
        (ok true)
    )
)

;; Submit performance feedback
(define-public (submit-feedback
    (project-id uint)
    (reviewed-user principal)
    (rating uint)
    (feedback-text (string-ascii 500))
    (skill-ratings (list 10 { skill: (string-ascii 50), rating: uint }))
    (feedback-type (string-ascii 30))
)
    (let (
        (feedback-id (var-get next-feedback-id))
    )
        (asserts! (not (is-eq tx-sender reviewed-user)) (err ERR-SELF-RATING))
        (asserts! (is-valid-rating rating) (err ERR-INVALID-RATING))
        (asserts! (is-some (map-get? user-profiles { user: reviewed-user })) (err ERR-NOT-FOUND))
        
        (map-set feedback-records
            { feedback-id: feedback-id }
            {
                project-id: project-id,
                reviewer: tx-sender,
                reviewed: reviewed-user,
                rating: rating,
                feedback-text: feedback-text,
                skill-ratings: skill-ratings,
                review-date: stacks-block-height,
                verification-status: "verified",
                feedback-type: feedback-type
            }
        )
        
        ;; Update user's overall rating
        (let (
            (user-data (unwrap! (map-get? user-profiles { user: reviewed-user }) (err ERR-NOT-FOUND)))
            (current-total (get total-ratings user-data))
            (current-rating (get overall-rating user-data))
            (new-total (+ current-total u1))
            (new-average (/ (+ (* current-rating current-total) rating) new-total))
        )
            (map-set user-profiles
                { user: reviewed-user }
                (merge user-data {
                    overall-rating: new-average,
                    total-ratings: new-total
                })
            )
        )
        
        (var-set next-feedback-id (+ feedback-id u1))
        (unwrap! (update-user-reputation reviewed-user) (err ERR-INVALID-RATING))
        
        (print { event: "feedback-submitted", feedback-id: feedback-id, reviewed-user: reviewed-user })
        (ok feedback-id)
    )
)

;; Verify skill certification
(define-public (verify-skill
    (user principal)
    (skill (string-ascii 50))
    (certification-level uint)
    (evidence-hash (buff 32))
    (expiry-date (optional uint))
)
    (begin
        (asserts! (is-some (map-get? user-profiles { user: user })) (err ERR-NOT-FOUND))
        (asserts! (is-valid-rating certification-level) (err ERR-INVALID-RATING))
        
        (map-set skill-certifications
            { user: user, skill: skill }
            {
                certification-level: certification-level,
                certifying-authority: tx-sender,
                certification-date: stacks-block-height,
                expiry-date: expiry-date,
                evidence-hash: evidence-hash,
                verification-count: u1,
                status: "verified"
            }
        )
        
        (unwrap! (add-skill-to-user user skill) (err ERR-INVALID-SKILL))
        
        (print { event: "skill-verified", user: user, skill: skill })
        (ok true)
    )
)

;; Build professional portfolio
(define-public (build-portfolio
    (title (string-ascii 100))
    (description (string-ascii 500))
    (skills-demonstrated (list 20 (string-ascii 50)))
    (project-links (list 10 (string-ascii 200)))
)
    (let (
        (portfolio-id (var-get next-portfolio-id))
    )
        (asserts! (is-some (map-get? user-profiles { user: tx-sender })) (err ERR-NOT-FOUND))
        
        (map-set professional-portfolios
            { portfolio-id: portfolio-id }
            {
                owner: tx-sender,
                title: title,
                description: description,
                skills-demonstrated: skills-demonstrated,
                project-links: project-links,
                creation-date: stacks-block-height,
                view-count: u0,
                endorsement-count: u0,
                portfolio-status: "active"
            }
        )
        
        (var-set next-portfolio-id (+ portfolio-id u1))
        
        (print { event: "portfolio-created", portfolio-id: portfolio-id, owner: tx-sender })
        (ok portfolio-id)
    )
)

;; Record work history
(define-public (record-work-history
    (user principal)
    (project-id uint)
    (project-title (string-ascii 100))
    (role (string-ascii 50))
    (start-date uint)
    (end-date (optional uint))
    (skills-used (list 15 (string-ascii 50)))
    (performance-rating uint)
)
    (begin
        (asserts! (is-some (map-get? user-profiles { user: user })) (err ERR-NOT-FOUND))
        (asserts! (is-valid-rating performance-rating) (err ERR-INVALID-RATING))
        
        (map-set work-history
            { user: user, project-id: project-id }
            {
                project-title: project-title,
                role: role,
                start-date: start-date,
                end-date: end-date,
                employer: tx-sender,
                project-outcome: "completed",
                skills-used: skills-used,
                performance-rating: performance-rating,
                verified: true
            }
        )
        
        ;; Update user's project counts
        (let (
            (user-data (unwrap! (map-get? user-profiles { user: user }) (err ERR-NOT-FOUND)))
            (new-total (+ (get total-projects user-data) u1))
            (new-successful (if (>= performance-rating u70) 
                (+ (get successful-projects user-data) u1)
                (get successful-projects user-data)
            ))
        )
            (map-set user-profiles
                { user: user }
                (merge user-data {
                    total-projects: new-total,
                    successful-projects: new-successful
                })
            )
        )
        
        (unwrap! (update-user-reputation user) (err ERR-INVALID-RATING))
        
        (print { event: "work-history-recorded", user: user, project-id: project-id })
        (ok true)
    )
)

;; Endorse skill
(define-public (endorse-skill
    (user principal)
    (skill (string-ascii 50))
    (endorsement-rating uint)
)
    (begin
        (asserts! (not (is-eq tx-sender user)) (err ERR-SELF-RATING))
        (asserts! (is-valid-rating endorsement-rating) (err ERR-INVALID-RATING))
        (asserts! (is-some (map-get? user-profiles { user: user })) (err ERR-NOT-FOUND))
        
        (let (
            (current-endorsement (default-to
                { endorsers: (list), endorsement-count: u0, average-rating: u0, last-endorsement-date: u0, skill-level: "beginner" }
                (map-get? skill-endorsements { user: user, skill: skill })
            ))
            (current-endorsers (get endorsers current-endorsement))
        )
            ;; Check for duplicate endorsement
            (asserts! (is-none (index-of current-endorsers tx-sender)) (err ERR-DUPLICATE-ENDORSEMENT))
            
            (let (
                (new-endorsers (unwrap! (as-max-len? (append current-endorsers tx-sender) u100) (err ERR-DUPLICATE-ENDORSEMENT)))
                (new-count (+ (get endorsement-count current-endorsement) u1))
                (current-total-rating (* (get average-rating current-endorsement) (get endorsement-count current-endorsement)))
                (new-average (/ (+ current-total-rating endorsement-rating) new-count))
            )
                (map-set skill-endorsements
                    { user: user, skill: skill }
                    {
                        endorsers: new-endorsers,
                        endorsement-count: new-count,
                        average-rating: new-average,
                        last-endorsement-date: stacks-block-height,
                        skill-level: (if (>= new-average u80) "expert" 
                                     (if (>= new-average u60) "intermediate" "beginner"))
                    }
                )
            )
        )
        
        (print { event: "skill-endorsed", user: user, skill: skill, endorser: tx-sender })
        (ok true)
    )
)

;; Set matching preferences
(define-public (set-matching-preferences
    (preferred-skills (list 30 (string-ascii 50)))
    (minimum-rating uint)
    (preferred-experience-level (string-ascii 20))
    (budget-min uint)
    (budget-max uint)
    (geographic-preference (string-ascii 50))
)
    (begin
        (asserts! (is-some (map-get? user-profiles { user: tx-sender })) (err ERR-NOT-FOUND))
        (asserts! (is-valid-rating minimum-rating) (err ERR-INVALID-RATING))
        
        (map-set matching-preferences
            { user: tx-sender }
            {
                preferred-skills: preferred-skills,
                minimum-rating: minimum-rating,
                preferred-experience-level: preferred-experience-level,
                budget-range: { min: budget-min, max: budget-max },
                availability-status: "available",
                geographic-preference: geographic-preference
            }
        )
        
        (ok true)
    )
)

;; Post project requirements
(define-public (post-project-requirements
    (project-id uint)
    (required-skills (list 20 (string-ascii 50)))
    (minimum-reputation uint)
    (budget uint)
    (project-duration uint)
    (experience-level (string-ascii 20))
    (project-category (string-ascii 30))
)
    (begin
        (asserts! (is-some (map-get? user-profiles { user: tx-sender })) (err ERR-NOT-FOUND))
        
        (map-set project-requirements
            { project-id: project-id }
            {
                client: tx-sender,
                required-skills: required-skills,
                minimum-reputation: minimum-reputation,
                budget: budget,
                project-duration: project-duration,
                experience-level: experience-level,
                project-category: project-category,
                posting-date: stacks-block-height
            }
        )
        
        (print { event: "project-requirements-posted", project-id: project-id, client: tx-sender })
        (ok true)
    )
)

;; Read-only Functions

;; Get user profile
(define-read-only (get-user-profile (user principal))
    (map-get? user-profiles { user: user })
)

;; Get feedback record
(define-read-only (get-feedback-record (feedback-id uint))
    (map-get? feedback-records { feedback-id: feedback-id })
)

;; Get skill certification
(define-read-only (get-skill-certification (user principal) (skill (string-ascii 50)))
    (map-get? skill-certifications { user: user, skill: skill })
)

;; Get professional portfolio
(define-read-only (get-portfolio (portfolio-id uint))
    (map-get? professional-portfolios { portfolio-id: portfolio-id })
)

;; Get work history
(define-read-only (get-work-history (user principal) (project-id uint))
    (map-get? work-history { user: user, project-id: project-id })
)

;; Get skill endorsements
(define-read-only (get-skill-endorsements (user principal) (skill (string-ascii 50)))
    (map-get? skill-endorsements { user: user, skill: skill })
)

;; Get matching preferences
(define-read-only (get-matching-preferences (user principal))
    (map-get? matching-preferences { user: user })
)

;; Get project requirements
(define-read-only (get-project-requirements (project-id uint))
    (map-get? project-requirements { project-id: project-id })
)

;; Match freelancers to project requirements
(define-read-only (match-user-to-project 
    (user principal) 
    (project-id uint)
)
    (match (map-get? user-profiles { user: user })
        user-data
        (match (map-get? project-requirements { project-id: project-id })
            project-data
            (and
                (>= (get reputation-score user-data) (get minimum-reputation project-data))
                (check-skill-match 
                    (get required-skills project-data) 
                    (get verified-skills user-data)
                )
                (is-eq (get profile-status user-data) "active")
            )
            false
        )
        false
    )
)

;; Calculate user match score for project
(define-read-only (calculate-match-score 
    (user principal) 
    (project-id uint)
)
    (match (map-get? user-profiles { user: user })
        user-data
        (match (map-get? project-requirements { project-id: project-id })
            project-data
            (let (
                (reputation-weight u40)
                (skill-weight u40)
                (experience-weight u20)
                (reputation-score (get reputation-score user-data))
                (skill-match-score u75) ;; Simplified - would calculate based on skill overlap
                (experience-score u80)  ;; Simplified - would calculate based on experience level
            )
                (/ (+ 
                    (* reputation-score reputation-weight)
                    (* skill-match-score skill-weight)
                    (* experience-score experience-weight)
                ) u100)
            )
            u0
        )
        u0
    )
)

