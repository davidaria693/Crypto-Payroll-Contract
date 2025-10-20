(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-insufficient-funds (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-payment-not-due (err u105))
(define-constant err-unauthorized (err u106))
(define-constant err-invalid-deduction (err u107))
(define-constant err-bonus-not-found (err u108))
(define-constant err-insufficient-bonus-pool (err u109))
(define-constant err-review-not-found (err u110))
(define-constant err-review-already-exists (err u111))
(define-constant err-invalid-rating (err u112))
(define-constant err-review-period-not-due (err u113))
(define-constant err-reviewer-not-authorized (err u114))

(define-data-var company-name (string-ascii 50) "")
(define-data-var next-employee-id uint u1)
(define-data-var company-balance uint u0)

(define-map employees
    { employee-id: uint }
    {
        wallet: principal,
        name: (string-ascii 50),
        salary: uint,
        payment-frequency: uint,
        last-payment-block: uint,
        total-deductions: uint,
        is-active: bool,
    }
)

(define-map employee-by-wallet
    { wallet: principal }
    { employee-id: uint }
)

(define-map deduction-types
    { deduction-id: uint }
    {
        name: (string-ascii 30),
        percentage: uint,
        is-active: bool,
    }
)

(define-map employee-deductions
    {
        employee-id: uint,
        deduction-id: uint,
    }
    { amount: uint }
)

(define-map payment-history
    {
        employee-id: uint,
        payment-id: uint,
    }
    {
        amount: uint,
        gross-amount: uint,
        deductions: uint,
        payment-block: uint,
    }
)

(define-map employee-bonuses
    {
        employee-id: uint,
        bonus-id: uint,
    }
    {
        amount: uint,
        reason: (string-ascii 100),
        bonus-block: uint,
        is-distributed: bool,
    }
)

(define-data-var next-deduction-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var bonus-pool uint u0)
(define-data-var next-bonus-id uint u1)
(define-data-var next-review-id uint u1)
(define-data-var review-frequency uint u4320)

;; Performance Review System Maps
(define-map performance-reviews
    {
        employee-id: uint,
        review-id: uint,
    }
    {
        reviewer: principal,
        rating: uint,
        goals-met: uint,
        strengths: (string-ascii 200),
        improvements: (string-ascii 200),
        review-block: uint,
        next-review-due: uint,
        is-completed: bool,
    }
)

(define-map review-goals
    {
        employee-id: uint,
        goal-id: uint,
    }
    {
        description: (string-ascii 150),
        target-value: uint,
        current-value: uint,
        deadline-block: uint,
        is-achieved: bool,
        set-block: uint,
    }
)

(define-map employee-ratings
    { employee-id: uint }
    {
        current-rating: uint,
        total-reviews: uint,
        average-rating: uint,
        last-review-block: uint,
        performance-trend: (string-ascii 20),
    }
)

(define-data-var next-goal-id uint u1)

(define-public (initialize-company (name (string-ascii 50)))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (ok (var-set company-name name))
    )
)

(define-public (deposit-funds (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> amount u0) err-invalid-amount)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set company-balance (+ (var-get company-balance) amount))
        (ok amount)
    )
)

(define-public (add-employee
        (wallet principal)
        (name (string-ascii 50))
        (salary uint)
        (payment-frequency uint)
    )
    (let (
            (employee-id (var-get next-employee-id))
            (current-block stacks-block-height)
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> salary u0) err-invalid-amount)
        (asserts! (> payment-frequency u0) err-invalid-amount)
        (asserts! (is-none (map-get? employee-by-wallet { wallet: wallet }))
            err-already-exists
        )

        (map-set employees { employee-id: employee-id } {
            wallet: wallet,
            name: name,
            salary: salary,
            payment-frequency: payment-frequency,
            last-payment-block: current-block,
            total-deductions: u0,
            is-active: true,
        })

        (map-set employee-by-wallet { wallet: wallet } { employee-id: employee-id })

        (var-set next-employee-id (+ employee-id u1))
        (ok employee-id)
    )
)

(define-public (deactivate-employee (employee-id uint))
    (let ((employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (map-set employees { employee-id: employee-id }
            (merge employee { is-active: false })
        )
        (ok true)
    )
)

(define-public (update-salary
        (employee-id uint)
        (new-salary uint)
    )
    (let ((employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> new-salary u0) err-invalid-amount)
        (asserts! (get is-active employee) err-not-found)

        (map-set employees { employee-id: employee-id }
            (merge employee { salary: new-salary })
        )
        (ok new-salary)
    )
)

(define-public (add-deduction-type
        (name (string-ascii 30))
        (percentage uint)
    )
    (let ((deduction-id (var-get next-deduction-id)))
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= percentage u10000) err-invalid-deduction)

        (map-set deduction-types { deduction-id: deduction-id } {
            name: name,
            percentage: percentage,
            is-active: true,
        })

        (var-set next-deduction-id (+ deduction-id u1))
        (ok deduction-id)
    )
)

(define-public (assign-deduction
        (employee-id uint)
        (deduction-id uint)
    )
    (let (
            (employee (unwrap! (map-get? employees { employee-id: employee-id })
                err-not-found
            ))
            (deduction (unwrap! (map-get? deduction-types { deduction-id: deduction-id })
                err-not-found
            ))
            (deduction-amount (/ (* (get salary employee) (get percentage deduction)) u10000))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get is-active employee) err-not-found)
        (asserts! (get is-active deduction) err-not-found)

        (map-set employee-deductions {
            employee-id: employee-id,
            deduction-id: deduction-id,
        } { amount: deduction-amount }
        )

        (ok deduction-amount)
    )
)

(define-private (calculate-total-deductions (employee-id uint))
    (let (
            (deduction-1 (default-to u0
                (get amount
                    (map-get? employee-deductions {
                        employee-id: employee-id,
                        deduction-id: u1,
                    })
                )))
            (deduction-2 (default-to u0
                (get amount
                    (map-get? employee-deductions {
                        employee-id: employee-id,
                        deduction-id: u2,
                    })
                )))
            (deduction-3 (default-to u0
                (get amount
                    (map-get? employee-deductions {
                        employee-id: employee-id,
                        deduction-id: u3,
                    })
                )))
            (deduction-4 (default-to u0
                (get amount
                    (map-get? employee-deductions {
                        employee-id: employee-id,
                        deduction-id: u4,
                    })
                )))
            (deduction-5 (default-to u0
                (get amount
                    (map-get? employee-deductions {
                        employee-id: employee-id,
                        deduction-id: u5,
                    })
                )))
        )
        (+ deduction-1
            (+ deduction-2 (+ deduction-3 (+ deduction-4 deduction-5)))
        )
    )
)

(define-public (process-payroll (employee-id uint))
    (let (
            (employee (unwrap! (map-get? employees { employee-id: employee-id })
                err-not-found
            ))
            (current-block stacks-block-height)
            (blocks-since-last-payment (- current-block (get last-payment-block employee)))
            (payment-due (>= blocks-since-last-payment (get payment-frequency employee)))
            (gross-salary (get salary employee))
            (total-deductions (calculate-total-deductions employee-id))
            (net-salary (- gross-salary total-deductions))
            (payment-id (var-get next-payment-id))
        )
        (asserts! (get is-active employee) err-not-found)
        (asserts! payment-due err-payment-not-due)
        (asserts! (>= (var-get company-balance) net-salary)
            err-insufficient-funds
        )

        (try! (as-contract (stx-transfer? net-salary tx-sender (get wallet employee))))

        (var-set company-balance (- (var-get company-balance) net-salary))

        (map-set employees { employee-id: employee-id }
            (merge employee {
                last-payment-block: current-block,
                total-deductions: (+ (get total-deductions employee) total-deductions),
            })
        )

        (map-set payment-history {
            employee-id: employee-id,
            payment-id: payment-id,
        } {
            amount: net-salary,
            gross-amount: gross-salary,
            deductions: total-deductions,
            payment-block: current-block,
        })

        (var-set next-payment-id (+ payment-id u1))
        (ok net-salary)
    )
)

(define-public (emergency-withdraw (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= amount (var-get company-balance)) err-insufficient-funds)
        (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
        (var-set company-balance (- (var-get company-balance) amount))
        (ok amount)
    )
)

(define-read-only (get-employee (employee-id uint))
    (map-get? employees { employee-id: employee-id })
)

(define-read-only (get-employee-by-wallet (wallet principal))
    (match (map-get? employee-by-wallet { wallet: wallet })
        employee-data (map-get? employees { employee-id: (get employee-id employee-data) })
        none
    )
)

(define-read-only (get-deduction-type (deduction-id uint))
    (map-get? deduction-types { deduction-id: deduction-id })
)

(define-read-only (get-employee-deduction
        (employee-id uint)
        (deduction-id uint)
    )
    (map-get? employee-deductions {
        employee-id: employee-id,
        deduction-id: deduction-id,
    })
)

(define-read-only (get-payment-history
        (employee-id uint)
        (payment-id uint)
    )
    (map-get? payment-history {
        employee-id: employee-id,
        payment-id: payment-id,
    })
)

(define-read-only (get-company-balance)
    (var-get company-balance)
)

(define-read-only (get-company-name)
    (var-get company-name)
)

(define-read-only (is-payment-due (employee-id uint))
    (match (map-get? employees { employee-id: employee-id })
        employee (let (
                (current-block stacks-block-height)
                (blocks-since-last-payment (- current-block (get last-payment-block employee)))
            )
            (>= blocks-since-last-payment (get payment-frequency employee))
        )
        false
    )
)

(define-read-only (calculate-net-salary (employee-id uint))
    (match (map-get? employees { employee-id: employee-id })
        employee (let (
                (gross-salary (get salary employee))
                (total-deductions (calculate-total-deductions employee-id))
            )
            (some (- gross-salary total-deductions))
        )
        none
    )
)

(define-read-only (get-next-payment-block (employee-id uint))
    (match (map-get? employees { employee-id: employee-id })
        employee (some (+ (get last-payment-block employee) (get payment-frequency employee)))
        none
    )
)

(define-public (fund-bonus-pool (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> amount u0) err-invalid-amount)
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
        (var-set bonus-pool (+ (var-get bonus-pool) amount))
        (ok amount)
    )
)

(define-public (allocate-bonus
        (employee-id uint)
        (amount uint)
        (reason (string-ascii 100))
    )
    (let (
            (employee (unwrap! (map-get? employees { employee-id: employee-id })
                err-not-found
            ))
            (bonus-id (var-get next-bonus-id))
            (current-block stacks-block-height)
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (get is-active employee) err-not-found)
        (asserts! (<= amount (var-get bonus-pool)) err-insufficient-bonus-pool)

        (map-set employee-bonuses {
            employee-id: employee-id,
            bonus-id: bonus-id,
        } {
            amount: amount,
            reason: reason,
            bonus-block: current-block,
            is-distributed: false,
        })

        (var-set bonus-pool (- (var-get bonus-pool) amount))
        (var-set next-bonus-id (+ bonus-id u1))
        (ok bonus-id)
    )
)

(define-public (distribute-bonus
        (employee-id uint)
        (bonus-id uint)
    )
    (let (
            (employee (unwrap! (map-get? employees { employee-id: employee-id })
                err-not-found
            ))
            (bonus (unwrap!
                (map-get? employee-bonuses {
                    employee-id: employee-id,
                    bonus-id: bonus-id,
                })
                err-bonus-not-found
            ))
            (bonus-amount (get amount bonus))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get is-active employee) err-not-found)
        (asserts! (not (get is-distributed bonus)) err-already-exists)

        (try! (as-contract (stx-transfer? bonus-amount tx-sender (get wallet employee))))

        (map-set employee-bonuses {
            employee-id: employee-id,
            bonus-id: bonus-id,
        }
            (merge bonus { is-distributed: true })
        )

        (ok bonus-amount)
    )
)

(define-read-only (get-bonus-pool)
    (var-get bonus-pool)
)

(define-read-only (get-employee-bonus
        (employee-id uint)
        (bonus-id uint)
    )
    (map-get? employee-bonuses {
        employee-id: employee-id,
        bonus-id: bonus-id,
    })
)

(define-read-only (calculate-total-pending-bonuses (employee-id uint))
    (let (
            (bonus-1 (match (map-get? employee-bonuses {
                employee-id: employee-id,
                bonus-id: u1,
            })
                bonus (if (not (get is-distributed bonus))
                    (get amount bonus)
                    u0
                )
                u0
            ))
            (bonus-2 (match (map-get? employee-bonuses {
                employee-id: employee-id,
                bonus-id: u2,
            })
                bonus (if (not (get is-distributed bonus))
                    (get amount bonus)
                    u0
                )
                u0
            ))
            (bonus-3 (match (map-get? employee-bonuses {
                employee-id: employee-id,
                bonus-id: u3,
            })
                bonus (if (not (get is-distributed bonus))
                    (get amount bonus)
                    u0
                )
                u0
            ))
        )
        (+ bonus-1 (+ bonus-2 bonus-3))
    )
)

;; =============================================
;; Performance Review System Functions
;; =============================================

;; Create performance goals for an employee
(define-public (set-performance-goal
        (employee-id uint)
        (description (string-ascii 150))
        (target-value uint)
        (deadline-blocks uint)
    )
    (let (
            (employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found))
            (goal-id (var-get next-goal-id))
            (current-block stacks-block-height)
            (deadline-block (+ current-block deadline-blocks))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get is-active employee) err-not-found)
        (asserts! (> target-value u0) err-invalid-amount)

        (map-set review-goals {
            employee-id: employee-id,
            goal-id: goal-id,
        } {
            description: description,
            target-value: target-value,
            current-value: u0,
            deadline-block: deadline-block,
            is-achieved: false,
            set-block: current-block,
        })

        (var-set next-goal-id (+ goal-id u1))
        (ok goal-id)
    )
)

;; Update goal progress
(define-public (update-goal-progress
        (employee-id uint)
        (goal-id uint)
        (current-value uint)
    )
    (let (
            (goal (unwrap! (map-get? review-goals {
                employee-id: employee-id,
                goal-id: goal-id,
            }) err-not-found))
            (is-achieved (>= current-value (get target-value goal)))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= current-value (get target-value goal)) err-invalid-amount)

        (map-set review-goals {
            employee-id: employee-id,
            goal-id: goal-id,
        }
            (merge goal {
                current-value: current-value,
                is-achieved: is-achieved,
            })
        )
        (ok is-achieved)
    )
)

;; Conduct performance review
(define-public (conduct-performance-review
        (employee-id uint)
        (rating uint)
        (goals-met uint)
        (strengths (string-ascii 200))
        (improvements (string-ascii 200))
    )
    (let (
            (employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found))
            (review-id (var-get next-review-id))
            (current-block stacks-block-height)
            (next-review-block (+ current-block (var-get review-frequency)))
            (existing-rating (map-get? employee-ratings { employee-id: employee-id }))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get is-active employee) err-not-found)
        (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
        (asserts! (<= goals-met u100) err-invalid-amount)

        ;; Create performance review record
        (map-set performance-reviews {
            employee-id: employee-id,
            review-id: review-id,
        } {
            reviewer: tx-sender,
            rating: rating,
            goals-met: goals-met,
            strengths: strengths,
            improvements: improvements,
            review-block: current-block,
            next-review-due: next-review-block,
            is-completed: true,
        })

        ;; Update employee ratings
        (match existing-rating
            current-data (let (
                    (total-reviews (+ (get total-reviews current-data) u1))
                    (new-average (/ (+ (* (get average-rating current-data) (get total-reviews current-data)) rating) total-reviews))
                    (trend (if (> rating (get current-rating current-data))
                        "improving"
                        (if (< rating (get current-rating current-data))
                            "declining"
                            "stable"
                        )
                    ))
                )
                (map-set employee-ratings { employee-id: employee-id } {
                    current-rating: rating,
                    total-reviews: total-reviews,
                    average-rating: new-average,
                    last-review-block: current-block,
                    performance-trend: trend,
                })
            )
            ;; First review for this employee
            (map-set employee-ratings { employee-id: employee-id } {
                current-rating: rating,
                total-reviews: u1,
                average-rating: rating,
                last-review-block: current-block,
                performance-trend: "new",
            })
        )

        (var-set next-review-id (+ review-id u1))
        (ok review-id)
    )
)

;; Check if performance review is due
(define-public (is-performance-review-due (employee-id uint))
    (let (
            (employee (unwrap! (map-get? employees { employee-id: employee-id }) err-not-found))
            (rating-data (map-get? employee-ratings { employee-id: employee-id }))
            (current-block stacks-block-height)
        )
        (asserts! (get is-active employee) err-not-found)
        
        (match rating-data
            data (ok (>= current-block (+ (get last-review-block data) (var-get review-frequency))))
            ;; No previous review - due immediately
            (ok true)
        )
    )
)

;; Set review frequency (in blocks)
(define-public (set-review-frequency (frequency uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> frequency u0) err-invalid-amount)
        (var-set review-frequency frequency)
        (ok frequency)
    )
)

;; Get employee performance summary
(define-read-only (get-employee-performance-summary (employee-id uint))
    (let (
            (employee (map-get? employees { employee-id: employee-id }))
            (rating-data (map-get? employee-ratings { employee-id: employee-id }))
            (latest-review (map-get? performance-reviews {
                employee-id: employee-id,
                review-id: (- (var-get next-review-id) u1),
            }))
        )
        {
            employee: employee,
            ratings: rating-data,
            latest-review: latest-review,
        }
    )
)

;; Get performance review details
(define-read-only (get-performance-review
        (employee-id uint)
        (review-id uint)
    )
    (map-get? performance-reviews {
        employee-id: employee-id,
        review-id: review-id,
    })
)

;; Get employee goals
(define-read-only (get-employee-goal
        (employee-id uint)
        (goal-id uint)
    )
    (map-get? review-goals {
        employee-id: employee-id,
        goal-id: goal-id,
    })
)

;; Get employee rating history
(define-read-only (get-employee-rating-history (employee-id uint))
    (map-get? employee-ratings { employee-id: employee-id })
)

;; Calculate goal achievement percentage
(define-read-only (calculate-goal-achievement (employee-id uint) (goal-id uint))
    (match (map-get? review-goals {
        employee-id: employee-id,
        goal-id: goal-id,
    })
        goal (let (
                (target (get target-value goal))
                (current (get current-value goal))
            )
            (if (> target u0)
                (some (/ (* current u100) target))
                none
            )
        )
        none
    )
)

;; Get review frequency setting
(define-read-only (get-review-frequency)
    (var-get review-frequency)
)

;; Get next review IDs
(define-read-only (get-next-review-id)
    (var-get next-review-id)
)

(define-read-only (get-next-goal-id)
    (var-get next-goal-id)
)
