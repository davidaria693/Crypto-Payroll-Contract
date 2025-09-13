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
(define-constant err-advance-limit-exceeded (err u110))
(define-constant err-advance-already-requested (err u111))
(define-constant err-advance-not-found (err u112))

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

(define-map salary-advances
    {
        employee-id: uint,
        advance-id: uint,
    }
    {
        amount: uint,
        request-block: uint,
        is-approved: bool,
        is-distributed: bool,
        approval-block: (optional uint),
    }
)

(define-data-var next-deduction-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var bonus-pool uint u0)
(define-data-var next-bonus-id uint u1)
(define-data-var advance-limit-percentage uint u5000)
(define-data-var next-advance-id uint u1)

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

(define-public (request-salary-advance (amount uint))
    (let (
            (employee-data (unwrap! (get-employee-by-wallet tx-sender) err-not-found))
            (employee-id (unwrap! (map-get? employee-by-wallet { wallet: tx-sender })
                err-not-found
            ))
            (employee-id-value (get employee-id employee-id))
            (salary (get salary employee-data))
            (max-advance (/ (* salary (var-get advance-limit-percentage)) u10000))
            (advance-id (var-get next-advance-id))
            (current-block stacks-block-height)
        )
        (asserts! (get is-active employee-data) err-not-found)
        (asserts! (> amount u0) err-invalid-amount)
        (asserts! (<= amount max-advance) err-advance-limit-exceeded)
        (asserts!
            (is-none (map-get? salary-advances {
                employee-id: employee-id-value,
                advance-id: advance-id,
            }))
            err-advance-already-requested
        )

        (map-set salary-advances {
            employee-id: employee-id-value,
            advance-id: advance-id,
        } {
            amount: amount,
            request-block: current-block,
            is-approved: false,
            is-distributed: false,
            approval-block: none,
        })

        (var-set next-advance-id (+ advance-id u1))
        (ok advance-id)
    )
)

(define-public (approve-salary-advance
        (employee-id uint)
        (advance-id uint)
    )
    (let (
            (advance (unwrap!
                (map-get? salary-advances {
                    employee-id: employee-id,
                    advance-id: advance-id,
                })
                err-advance-not-found
            ))
            (current-block stacks-block-height)
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (not (get is-approved advance)) err-already-exists)
        (asserts! (not (get is-distributed advance)) err-already-exists)

        (map-set salary-advances {
            employee-id: employee-id,
            advance-id: advance-id,
        }
            (merge advance {
                is-approved: true,
                approval-block: (some current-block),
            })
        )
        (ok true)
    )
)

(define-public (distribute-salary-advance
        (employee-id uint)
        (advance-id uint)
    )
    (let (
            (employee (unwrap! (map-get? employees { employee-id: employee-id })
                err-not-found
            ))
            (advance (unwrap!
                (map-get? salary-advances {
                    employee-id: employee-id,
                    advance-id: advance-id,
                })
                err-advance-not-found
            ))
            (advance-amount (get amount advance))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (get is-active employee) err-not-found)
        (asserts! (get is-approved advance) err-unauthorized)
        (asserts! (not (get is-distributed advance)) err-already-exists)
        (asserts! (>= (var-get company-balance) advance-amount)
            err-insufficient-funds
        )

        (try! (as-contract (stx-transfer? advance-amount tx-sender (get wallet employee))))
        (var-set company-balance (- (var-get company-balance) advance-amount))

        (map-set salary-advances {
            employee-id: employee-id,
            advance-id: advance-id,
        }
            (merge advance { is-distributed: true })
        )
        (ok advance-amount)
    )
)

(define-public (update-employee-wallet (new-wallet principal))
    (let (
            (employee-id-data (unwrap! (map-get? employee-by-wallet { wallet: tx-sender })
                err-not-found
            ))
            (employee-id (get employee-id employee-id-data))
            (employee (unwrap! (map-get? employees { employee-id: employee-id })
                err-not-found
            ))
        )
        (asserts! (get is-active employee) err-not-found)
        (asserts! (is-none (map-get? employee-by-wallet { wallet: new-wallet }))
            err-already-exists
        )

        (map-delete employee-by-wallet { wallet: tx-sender })
        (map-set employee-by-wallet { wallet: new-wallet } { employee-id: employee-id })
        (map-set employees { employee-id: employee-id }
            (merge employee { wallet: new-wallet })
        )
        (ok new-wallet)
    )
)

(define-public (set-advance-limit-percentage (percentage uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (<= percentage u10000) err-invalid-amount)
        (var-set advance-limit-percentage percentage)
        (ok percentage)
    )
)

(define-read-only (get-my-employee-data)
    (get-employee-by-wallet tx-sender)
)

(define-read-only (get-my-payment-history (payment-id uint))
    (match (map-get? employee-by-wallet { wallet: tx-sender })
        employee-id-data (map-get? payment-history {
            employee-id: (get employee-id employee-id-data),
            payment-id: payment-id,
        })
        none
    )
)

(define-read-only (get-my-next-payment-info)
    (match (get-employee-by-wallet tx-sender)
        employee (let (
                (employee-id-data (unwrap! (map-get? employee-by-wallet { wallet: tx-sender })
                    (err u404)
                ))
                (employee-id (get employee-id employee-id-data))
                (current-block stacks-block-height)
                (blocks-since-last-payment (- current-block (get last-payment-block employee)))
                (payment-frequency (get payment-frequency employee))
                (next-payment-block (+ (get last-payment-block employee) payment-frequency))
                (is-due (>= blocks-since-last-payment payment-frequency))
                (net-salary (calculate-net-salary employee-id))
            )
            (ok {
                next-payment-block: next-payment-block,
                is-payment-due: is-due,
                blocks-until-payment: (if is-due
                    u0
                    (- payment-frequency blocks-since-last-payment)
                ),
                estimated-net-salary: net-salary,
            })
        )
        (err u404)
    )
)

(define-read-only (get-salary-advance
        (employee-id uint)
        (advance-id uint)
    )
    (map-get? salary-advances {
        employee-id: employee-id,
        advance-id: advance-id,
    })
)

(define-read-only (get-my-pending-advances)
    (match (map-get? employee-by-wallet { wallet: tx-sender })
        employee-id-data (let (
                (employee-id (get employee-id employee-id-data))
                (advance-1 (map-get? salary-advances {
                    employee-id: employee-id,
                    advance-id: u1,
                }))
                (advance-2 (map-get? salary-advances {
                    employee-id: employee-id,
                    advance-id: u2,
                }))
                (advance-3 (map-get? salary-advances {
                    employee-id: employee-id,
                    advance-id: u3,
                }))
            )
            {
                advance-1: advance-1,
                advance-2: advance-2,
                advance-3: advance-3,
            }
        )
        {
            advance-1: none,
            advance-2: none,
            advance-3: none,
        }
    )
)

(define-read-only (get-advance-limit-percentage)
    (var-get advance-limit-percentage)
)

(define-read-only (calculate-max-advance-amount (employee-id uint))
    (match (map-get? employees { employee-id: employee-id })
        employee (some (/ (* (get salary employee) (var-get advance-limit-percentage)) u10000))
        none
    )
)
