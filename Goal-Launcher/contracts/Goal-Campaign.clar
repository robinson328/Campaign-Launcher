;; Decentralized Crowdfunding Platform Smart Contract
;; A trustless crowdfunding solution enabling creators to launch campaigns with automatic fund distribution,
;; contributor refunds for failed campaigns, and platform fee collection on successful campaigns

;; Error constants - maintain ERR prefix with ALL-CAPS-HYPHENATED format
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-UNAUTHORIZED-ACCESS (err u102))
(define-constant ERR-ALREADY-EXISTS (err u103))
(define-constant ERR-INVALID-AMOUNT (err u104))
(define-constant ERR-CAMPAIGN-ENDED (err u105))
(define-constant ERR-CAMPAIGN-NOT-ENDED (err u106))
(define-constant ERR-GOAL-NOT-MET (err u107))
(define-constant ERR-GOAL-ALREADY-MET (err u108))
(define-constant ERR-ALREADY-WITHDRAWN (err u109))
(define-constant ERR-NO-CONTRIBUTIONS (err u110))
(define-constant ERR-REFUND-NOT-AVAILABLE (err u111))
(define-constant ERR-INVALID-DEADLINE (err u112))
(define-constant ERR-CAMPAIGN-ACTIVE (err u113))
(define-constant ERR-TRANSFER-FAILED (err u114))

;; Contract configuration constants
(define-constant contract-owner tx-sender)
(define-constant basis-points-denominator u10000)
(define-constant maximum-fee-percentage u1000)
(define-constant default-platform-fee u250)
(define-constant blocks-per-day-approximate u144)
(define-constant blocks-per-year-approximate u52560)
(define-constant max-contributors-per-campaign u500)
(define-constant max-campaigns-per-contributor u100)

;; State management variables
(define-data-var total-campaigns-created uint u0)
(define-data-var platform-fee-basis-points uint default-platform-fee)
(define-data-var minimum-campaign-duration-blocks uint blocks-per-day-approximate)
(define-data-var maximum-campaign-duration-blocks uint blocks-per-year-approximate)

;; Core campaign data structure
(define-map campaign-registry uint {
    campaign-creator: principal,
    campaign-title: (string-ascii 100),
    campaign-description: (string-ascii 500),
    funding-goal-amount: uint,
    campaign-deadline-block: uint,
    total-funds-raised: uint,
    funds-withdrawn-status: bool,
    campaign-active-status: bool,
    campaign-creation-block: uint
})

;; Contribution tracking structures
(define-map contributor-amount-map {campaign-id: uint, contributor: principal} uint)
(define-map user-campaign-list principal (list 100 uint))
(define-map campaign-contributor-list uint (list 500 principal))
(define-map user-lifetime-contributions principal uint)

;; Read-only function to retrieve campaign information
(define-read-only (get-campaign-details (campaign-identifier uint))
    (map-get? campaign-registry campaign-identifier)
)

;; Read-only function to get specific contribution amount
(define-read-only (get-contributor-amount (campaign-identifier uint) (contributor-address principal))
    (default-to u0 (map-get? contributor-amount-map {campaign-id: campaign-identifier, contributor: contributor-address}))
)

;; Read-only function to get user's total lifetime contributions
(define-read-only (get-user-lifetime-contribution-total (user-address principal))
    (default-to u0 (map-get? user-lifetime-contributions user-address))
)

;; Read-only function to get all campaigns user has backed
(define-read-only (get-campaigns-backed-by-user (user-address principal))
    (default-to (list) (map-get? user-campaign-list user-address))
)

;; Read-only function to get all contributors to a campaign
(define-read-only (get-all-campaign-contributors (campaign-identifier uint))
    (default-to (list) (map-get? campaign-contributor-list campaign-identifier))
)

;; Read-only function to verify if funding goal was reached
(define-read-only (check-funding-goal-reached (campaign-identifier uint))
    (match (map-get? campaign-registry campaign-identifier)
        campaign-data (>= (get total-funds-raised campaign-data) (get funding-goal-amount campaign-data))
        false
    )
)

;; Read-only function to verify if campaign period has concluded
(define-read-only (check-campaign-period-concluded (campaign-identifier uint))
    (match (map-get? campaign-registry campaign-identifier)
        campaign-data (>= burn-block-height (get campaign-deadline-block campaign-data))
        false
    )
)

;; Read-only function to determine if refunds are claimable
(define-read-only (check-refunds-claimable (campaign-identifier uint))
    (and 
        (check-campaign-period-concluded campaign-identifier)
        (not (check-funding-goal-reached campaign-identifier))
    )
)

;; Read-only function to get current campaign count
(define-read-only (get-total-campaigns-count)
    (var-get total-campaigns-created)
)

;; Read-only function to get platform fee configuration
(define-read-only (get-current-platform-fee-rate)
    (var-get platform-fee-basis-points)
)

;; Read-only function to compute platform fee for given amount
(define-read-only (compute-platform-fee (funding-amount uint))
    (/ (* funding-amount (var-get platform-fee-basis-points)) basis-points-denominator)
)

;; Read-only function to get comprehensive campaign status
(define-read-only (get-comprehensive-campaign-status (campaign-identifier uint))
    (match (map-get? campaign-registry campaign-identifier)
        campaign-data (some (let 
            (
                (campaign-concluded (check-campaign-period-concluded campaign-identifier))
                (goal-achieved (check-funding-goal-reached campaign-identifier))
            )
            {
                active: (get campaign-active-status campaign-data),
                ended: campaign-concluded,
                goal-met: goal-achieved,
                success: (and campaign-concluded goal-achieved),
                refundable: (and campaign-concluded (not goal-achieved))
            }
        ))
        none
    )
)

;; Private helper function to register contributor to campaign
(define-private (register-contributor-to-campaign (campaign-identifier uint) (contributor-address principal))
    (let 
        (
            (existing-contributors (get-all-campaign-contributors campaign-identifier))
            (is-already-registered (is-some (index-of existing-contributors contributor-address)))
        )
        (if (not is-already-registered)
            (match (as-max-len? (append existing-contributors contributor-address) u500)
                updated-contributor-list (begin
                    (map-set campaign-contributor-list campaign-identifier updated-contributor-list)
                    (ok true)
                )
                ERR-NOT-FOUND
            )
            (ok true)
        )
    )
)

;; Private helper function to register campaign to user's backed list
(define-private (register-campaign-to-user-list (user-address principal) (campaign-identifier uint))
    (let 
        (
            (existing-user-campaigns (get-campaigns-backed-by-user user-address))
            (is-already-registered (is-some (index-of existing-user-campaigns campaign-identifier)))
        )
        (if (not is-already-registered)
            (match (as-max-len? (append existing-user-campaigns campaign-identifier) u100)
                updated-campaign-list (begin
                    (map-set user-campaign-list user-address updated-campaign-list)
                    (ok true)
                )
                ERR-NOT-FOUND
            )
            (ok true)
        )
    )
)

;; Public function to create a new crowdfunding campaign
(define-public (launch-campaign 
    (campaign-title (string-ascii 100))
    (campaign-description (string-ascii 500))
    (funding-goal uint)
    (campaign-duration-blocks uint)
)
    (let 
        (
            (new-campaign-id (+ (var-get total-campaigns-created) u1))
            (calculated-deadline (+ burn-block-height campaign-duration-blocks))
            (creation-block-height burn-block-height)
        )
        (asserts! (> funding-goal u0) ERR-INVALID-AMOUNT)
        (asserts! (>= campaign-duration-blocks (var-get minimum-campaign-duration-blocks)) ERR-INVALID-DEADLINE)
        (asserts! (<= campaign-duration-blocks (var-get maximum-campaign-duration-blocks)) ERR-INVALID-DEADLINE)
        (asserts! (> (len campaign-title) u0) ERR-INVALID-AMOUNT)
        (asserts! (> (len campaign-description) u0) ERR-INVALID-AMOUNT)
        
        (map-set campaign-registry new-campaign-id {
            campaign-creator: tx-sender,
            campaign-title: campaign-title,
            campaign-description: campaign-description,
            funding-goal-amount: funding-goal,
            campaign-deadline-block: calculated-deadline,
            total-funds-raised: u0,
            funds-withdrawn-status: false,
            campaign-active-status: true,
            campaign-creation-block: creation-block-height
        })
        
        (var-set total-campaigns-created new-campaign-id)
        
        (print {
            event: "campaign-created",
            campaign-id: new-campaign-id,
            creator: tx-sender,
            goal: funding-goal,
            deadline: calculated-deadline
        })
        
        (ok new-campaign-id)
    )
)

;; Public function to back a campaign with STX contribution
(define-public (back-campaign (campaign-identifier uint) (contribution-amount uint))
    (let 
        (
            (campaign-data (unwrap! (map-get? campaign-registry campaign-identifier) ERR-NOT-FOUND))
            (existing-contribution (get-contributor-amount campaign-identifier tx-sender))
            (updated-contribution-total (+ existing-contribution contribution-amount))
            (updated-campaign-total (+ (get total-funds-raised campaign-data) contribution-amount))
            (user-lifetime-total (get-user-lifetime-contribution-total tx-sender))
        )
        (asserts! (> contribution-amount u0) ERR-INVALID-AMOUNT)
        (asserts! (get campaign-active-status campaign-data) ERR-CAMPAIGN-ENDED)
        (asserts! (< burn-block-height (get campaign-deadline-block campaign-data)) ERR-CAMPAIGN-ENDED)
        
        (try! (stx-transfer? contribution-amount tx-sender (as-contract tx-sender)))
        
        (map-set contributor-amount-map 
            {campaign-id: campaign-identifier, contributor: tx-sender} 
            updated-contribution-total)
        
        (map-set campaign-registry campaign-identifier 
            (merge campaign-data {total-funds-raised: updated-campaign-total}))
        
        (map-set user-lifetime-contributions tx-sender (+ user-lifetime-total contribution-amount))
        
        (try! (register-contributor-to-campaign campaign-identifier tx-sender))
        (try! (register-campaign-to-user-list tx-sender campaign-identifier))
        
        (print {
            event: "contribution-made",
            campaign-id: campaign-identifier,
            contributor: tx-sender,
            amount: contribution-amount,
            new-total: updated-campaign-total
        })
        
        (ok updated-contribution-total)
    )
)

;; Public function for creator to withdraw funds from successful campaign
(define-public (claim-campaign-funds (campaign-identifier uint))
    (let 
        (
            (campaign-data (unwrap! (map-get? campaign-registry campaign-identifier) ERR-NOT-FOUND))
            (raised-amount (get total-funds-raised campaign-data))
            (calculated-platform-fee (compute-platform-fee raised-amount))
            (creator-payout-amount (- raised-amount calculated-platform-fee))
        )
        (asserts! (is-eq tx-sender (get campaign-creator campaign-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (not (get funds-withdrawn-status campaign-data)) ERR-ALREADY-WITHDRAWN)
        (asserts! (check-campaign-period-concluded campaign-identifier) ERR-CAMPAIGN-NOT-ENDED)
        (asserts! (check-funding-goal-reached campaign-identifier) ERR-GOAL-NOT-MET)
        (asserts! (> raised-amount u0) ERR-NO-CONTRIBUTIONS)
        
        (map-set campaign-registry campaign-identifier 
            (merge campaign-data {funds-withdrawn-status: true, campaign-active-status: false}))
        
        (try! (as-contract (stx-transfer? creator-payout-amount tx-sender (get campaign-creator campaign-data))))
        
        (if (> calculated-platform-fee u0)
            (try! (as-contract (stx-transfer? calculated-platform-fee tx-sender contract-owner)))
            true
        )
        
        (print {
            event: "funds-withdrawn",
            campaign-id: campaign-identifier,
            creator: (get campaign-creator campaign-data),
            amount: creator-payout-amount,
            platform-fee: calculated-platform-fee
        })
        
        (ok creator-payout-amount)
    )
)

;; Public function to claim refund from failed campaign
(define-public (claim-refund (campaign-identifier uint))
    (let 
        (
            (campaign-data (unwrap! (map-get? campaign-registry campaign-identifier) ERR-NOT-FOUND))
            (contributor-refund-amount (get-contributor-amount campaign-identifier tx-sender))
            (user-lifetime-total (get-user-lifetime-contribution-total tx-sender))
        )
        (asserts! (> contributor-refund-amount u0) ERR-NO-CONTRIBUTIONS)
        (asserts! (check-refunds-claimable campaign-identifier) ERR-REFUND-NOT-AVAILABLE)
        
        (map-delete contributor-amount-map {campaign-id: campaign-identifier, contributor: tx-sender})
        
        (map-set user-lifetime-contributions tx-sender (- user-lifetime-total contributor-refund-amount))
        
        (try! (as-contract (stx-transfer? contributor-refund-amount tx-sender tx-sender)))
        
        (print {
            event: "refund-processed",
            campaign-id: campaign-identifier,
            contributor: tx-sender,
            amount: contributor-refund-amount
        })
        
        (ok contributor-refund-amount)
    )
)

;; Public function for creator to cancel campaign with zero contributions
(define-public (terminate-campaign (campaign-identifier uint))
    (let 
        (
            (campaign-data (unwrap! (map-get? campaign-registry campaign-identifier) ERR-NOT-FOUND))
        )
        (asserts! (is-eq tx-sender (get campaign-creator campaign-data)) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (is-eq (get total-funds-raised campaign-data) u0) ERR-CAMPAIGN-ACTIVE)
        (asserts! (get campaign-active-status campaign-data) ERR-CAMPAIGN-ENDED)
        
        (map-set campaign-registry campaign-identifier 
            (merge campaign-data {campaign-active-status: false}))
        
        (print {
            event: "campaign-cancelled",
            campaign-id: campaign-identifier,
            creator: tx-sender
        })
        
        (ok true)
    )
)

;; Admin function to update platform fee rate
(define-public (update-platform-fee-rate (new-fee-basis-points uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (<= new-fee-basis-points maximum-fee-percentage) ERR-INVALID-AMOUNT)
        (var-set platform-fee-basis-points new-fee-basis-points)
        (print {event: "platform-fee-updated", new-rate: new-fee-basis-points})
        (ok true)
    )
)

;; Admin function to configure minimum campaign duration
(define-public (configure-minimum-duration (new-minimum-blocks uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (> new-minimum-blocks u0) ERR-INVALID-AMOUNT)
        (var-set minimum-campaign-duration-blocks new-minimum-blocks)
        (ok true)
    )
)

;; Admin function to configure maximum campaign duration
(define-public (configure-maximum-duration (new-maximum-blocks uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (> new-maximum-blocks (var-get minimum-campaign-duration-blocks)) ERR-INVALID-AMOUNT)
        (var-set maximum-campaign-duration-blocks new-maximum-blocks)
        (ok true)
    )
)

;; Admin emergency function to pause any campaign
(define-public (emergency-pause (campaign-identifier uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) ERR-OWNER-ONLY)
        (asserts! (> campaign-identifier u0) ERR-INVALID-AMOUNT)
        (asserts! (<= campaign-identifier (var-get total-campaigns-created)) ERR-NOT-FOUND)
        (let 
            (
                (campaign-data (unwrap! (map-get? campaign-registry campaign-identifier) ERR-NOT-FOUND))
                (updated-campaign-data (merge campaign-data {campaign-active-status: false}))
            )
            (map-set campaign-registry campaign-identifier updated-campaign-data)
            (print {event: "campaign-emergency-paused", campaign-id: campaign-identifier})
            (ok true)
        )
    )
)