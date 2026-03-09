(define-constant CONTRACT_OWNER tx-sender)

(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_POLL_NOT_FOUND (err u101))
(define-constant ERR_POLL_ENDED (err u102))
(define-constant ERR_ALREADY_VOTED (err u103))
(define-constant ERR_INVALID_OPTION (err u104))
(define-constant ERR_POLL_ACTIVE (err u105))
(define-constant ERR_INVALID_COMMITMENT (err u106))
(define-constant ERR_REVEAL_PERIOD_ENDED (err u107))
(define-constant ERR_VOTING_PERIOD_ACTIVE (err u108))
(define-constant ERR_SELF_DELEGATION (err u109))
(define-constant ERR_CIRCULAR_DELEGATION (err u110))
(define-constant ERR_DELEGATE_NOT_REGISTERED (err u111))
(define-constant ERR_NO_DELEGATION (err u112))
(define-constant ERR_POLL_PAUSED (err u113))
(define-constant ERR_QUORUM_NOT_MET (err u114))
(define-constant ERR_POLL_FINALIZED (err u115))
(define-constant ERR_INVALID_EXTENSION (err u116))
(define-constant ERR_POLL_CANCELED (err u117))

(define-data-var poll-nonce uint u0)

(define-map canceled-polls uint bool)

(define-map polls uint {
    title: (string-utf8 256),
    options: (list 10 (string-utf8 128)),
    end-block: uint,
    reveal-end-block: uint,
    creator: principal,
    total-votes: uint,
    quorum: uint,
    finalized: bool,
    paused: bool
})

(define-map poll-results uint (list 10 uint))

(define-map vote-commitments { poll-id: uint, voter: principal } {
    commitment: (buff 32),
    revealed: bool
})

(define-map voter-nullifiers uint (list 1000 (buff 32)))

(define-map registered-voters uint (list 1000 principal))

(define-map vote-delegations { poll-id: uint, delegator: principal } {
    delegate: principal,
    active: bool
})

(define-map delegation-power { poll-id: uint, delegate: principal } uint)

(define-private (generate-commitment (vote-option uint) (nonce (buff 32)))
    (keccak256 (concat (unwrap-panic (to-consensus-buff? vote-option)) nonce))
)

(define-private (verify-commitment (commitment (buff 32)) (vote-option uint) (nonce (buff 32)))
    (is-eq commitment (generate-commitment vote-option nonce))
)

(define-private (is-registered-voter (poll-id uint) (voter principal))
    (match (map-get? registered-voters poll-id)
        voter-list (is-some (index-of voter-list voter))
        false
    )
)

(define-private (add-nullifier (poll-id uint) (nullifier (buff 32)))
    (let ((current-nullifiers (default-to (list) (map-get? voter-nullifiers poll-id))))
        (map-set voter-nullifiers poll-id (unwrap-panic (as-max-len? (append current-nullifiers nullifier) u1000)))
    )
)

(define-private (is-nullifier-used (poll-id uint) (nullifier (buff 32)))
    (match (map-get? voter-nullifiers poll-id)
        nullifier-list (is-some (index-of nullifier-list nullifier))
        false
    )
)

(define-private (increment-vote-count (poll-id uint) (option-index uint))
    (let ((current-results (default-to (list u0 u0 u0 u0 u0 u0 u0 u0 u0 u0) (map-get? poll-results poll-id))))
        (map-set poll-results poll-id 
            (unwrap-panic (replace-at? current-results option-index 
                (+ (unwrap-panic (element-at? current-results option-index)) u1)
            ))
        )
    )
)

(define-private (increment-vote-count-weighted (poll-id uint) (option-index uint) (weight uint))
    (let ((current-results (default-to (list u0 u0 u0 u0 u0 u0 u0 u0 u0 u0) (map-get? poll-results poll-id))))
        (map-set poll-results poll-id 
            (unwrap-panic (replace-at? current-results option-index 
                (+ (unwrap-panic (element-at? current-results option-index)) weight)
            ))
        )
    )
)

(define-private (check-delegation-target (poll-id uint) (delegator principal) (target principal))
    (match (map-get? vote-delegations { poll-id: poll-id, delegator: target })
        delegation-data 
            (if (get active delegation-data)
                (is-eq (get delegate delegation-data) delegator)
                false
            )
        false
    )
)

(define-private (get-voting-power (poll-id uint) (voter principal))
    (+ u1 (default-to u0 (map-get? delegation-power { poll-id: poll-id, delegate: voter })))
)

(define-read-only (get-poll (poll-id uint))
    (map-get? polls poll-id)
)

(define-read-only (get-poll-results (poll-id uint))
    (map-get? poll-results poll-id)
)

(define-read-only (get-quorum (poll-id uint))
    (match (map-get? polls poll-id)
        poll-data (get quorum poll-data)
        u0
    )
)

(define-read-only (is-quorum-met (poll-id uint))
    (match (map-get? polls poll-id)
        poll-data (or (is-eq (get quorum poll-data) u0) (>= (get total-votes poll-data) (get quorum poll-data)))
        false
    )
)

(define-read-only (get-commitment (poll-id uint) (voter principal))
    (map-get? vote-commitments { poll-id: poll-id, voter: voter })
)

(define-read-only (get-registered-voters (poll-id uint))
    (map-get? registered-voters poll-id)
)

(define-read-only (has-voted (poll-id uint) (voter principal))
    (match (map-get? vote-commitments { poll-id: poll-id, voter: voter })
        commitment-data (get revealed commitment-data)
        false
    )
)

(define-read-only (is-poll-active (poll-id uint))
    (match (map-get? polls poll-id)
        poll-data (and 
            (<= block-height (get end-block poll-data)) 
            (not (get finalized poll-data))
            (not (default-to false (map-get? canceled-polls poll-id)))
        )
        false
    )
)

(define-read-only (is-reveal-period (poll-id uint))
    (match (map-get? polls poll-id)
        poll-data (and 
            (> block-height (get end-block poll-data))
            (<= block-height (get reveal-end-block poll-data))
            (not (get finalized poll-data))
            (not (default-to false (map-get? canceled-polls poll-id)))
        )
        false
    )
)

(define-read-only (is-poll-canceled (poll-id uint))
    (default-to false (map-get? canceled-polls poll-id))
)

(define-public (create-poll (title (string-utf8 256)) 
                           (options (list 10 (string-utf8 128)))
                           (duration uint)
                           (reveal-duration uint)
                           (voters (list 1000 principal)))
    (let ((poll-id (var-get poll-nonce)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (map-set polls poll-id {
            title: title,
            options: options,
            end-block: (+ block-height duration),
            reveal-end-block: (+ block-height duration reveal-duration),
            creator: tx-sender,
            total-votes: u0,
            quorum: u0,
            finalized: false,
            paused: false
        })
        (map-set registered-voters poll-id voters)
        (map-set poll-results poll-id (list u0 u0 u0 u0 u0 u0 u0 u0 u0 u0))
        (var-set poll-nonce (+ poll-id u1))
        (ok poll-id)
    )
)

(define-public (register-additional-voters (poll-id uint) (new-voters (list 100 principal)))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND))
          (current-voters (default-to (list) (map-get? registered-voters poll-id))))
        (asserts! (is-eq tx-sender (get creator poll-data)) ERR_UNAUTHORIZED)
        (asserts! (is-poll-active poll-id) ERR_POLL_ENDED)
        (map-set registered-voters poll-id 
            (unwrap-panic (as-max-len? (concat current-voters new-voters) u1000))
        )
        (ok true)
    )
)

(define-public (commit-vote (poll-id uint) (commitment (buff 32)))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND)))
        (asserts! (is-poll-active poll-id) ERR_POLL_ENDED)
        (asserts! (not (get paused poll-data)) ERR_POLL_PAUSED)
        (asserts! (is-registered-voter poll-id tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-none (map-get? vote-commitments { poll-id: poll-id, voter: tx-sender })) ERR_ALREADY_VOTED)
        (asserts! (> (len commitment) u0) ERR_INVALID_COMMITMENT)
        
        (map-set vote-commitments { poll-id: poll-id, voter: tx-sender } {
            commitment: commitment,
            revealed: false
        })
        (ok true)
    )
)

(define-public (reveal-vote (poll-id uint) 
                           (vote-option uint) 
                           (nonce (buff 32))
                           (nullifier (buff 32)))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND))
          (commitment-data (unwrap! (map-get? vote-commitments { poll-id: poll-id, voter: tx-sender }) ERR_UNAUTHORIZED))
          (options-len (len (get options poll-data)))
          (voting-power (get-voting-power poll-id tx-sender)))
        
        (asserts! (is-reveal-period poll-id) ERR_VOTING_PERIOD_ACTIVE)
        (asserts! (not (get paused poll-data)) ERR_POLL_PAUSED)
        (asserts! (not (get revealed commitment-data)) ERR_ALREADY_VOTED)
        (asserts! (< vote-option options-len) ERR_INVALID_OPTION)
        (asserts! (not (is-nullifier-used poll-id nullifier)) ERR_ALREADY_VOTED)
        (asserts! (verify-commitment (get commitment commitment-data) vote-option nonce) ERR_INVALID_COMMITMENT)
        
        (map-set vote-commitments { poll-id: poll-id, voter: tx-sender } 
            (merge commitment-data { revealed: true })
        )
        (add-nullifier poll-id nullifier)
        (increment-vote-count-weighted poll-id vote-option voting-power)
        
        (map-set polls poll-id 
            (merge poll-data { total-votes: (+ (get total-votes poll-data) voting-power) })
        )
        (ok true)
    )
)

(define-public (pause-poll (poll-id uint))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get creator poll-data)) ERR_UNAUTHORIZED)
        (asserts! (not (get finalized poll-data)) ERR_POLL_ACTIVE)
        (map-set polls poll-id (merge poll-data { paused: true }))
        (ok true)
    )
)

(define-public (unpause-poll (poll-id uint))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get creator poll-data)) ERR_UNAUTHORIZED)
        (asserts! (not (get finalized poll-data)) ERR_POLL_ACTIVE)
        (map-set polls poll-id (merge poll-data { paused: false }))
        (ok true)
    )
)

(define-public (set-quorum (poll-id uint) (quorum uint))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get creator poll-data)) ERR_UNAUTHORIZED)
        (asserts! (not (get finalized poll-data)) ERR_POLL_ACTIVE)
        (map-set polls poll-id (merge poll-data { quorum: quorum }))
        (ok true)
    )
)

(define-public (finalize-poll (poll-id uint))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get creator poll-data)) ERR_UNAUTHORIZED)
        (asserts! (> block-height (get reveal-end-block poll-data)) ERR_REVEAL_PERIOD_ENDED)
        (asserts! (not (get finalized poll-data)) ERR_POLL_ACTIVE)
        (asserts! (or (is-eq (get quorum poll-data) u0) (>= (get total-votes poll-data) (get quorum poll-data))) ERR_QUORUM_NOT_MET)
        
        (map-set polls poll-id (merge poll-data { finalized: true }))
        (ok true)
    )
)

(define-public (emergency-end-poll (poll-id uint))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (not (get finalized poll-data)) ERR_POLL_ACTIVE)
        
        (map-set polls poll-id (merge poll-data { 
            finalized: true,
            end-block: block-height,
            reveal-end-block: block-height
        }))
        (ok true)
    )
)

(define-read-only (get-poll-status (poll-id uint))
    (match (map-get? polls poll-id)
        poll-data 
            (if (is-poll-canceled poll-id)
                "canceled"
                (if (get finalized poll-data)
                    "finalized"
                    (if (<= block-height (get end-block poll-data))
                        "voting"
                        (if (<= block-height (get reveal-end-block poll-data))
                            "revealing"
                            "ended"
                        )
                    )
                )
            )
        "not-found"
    )
)

(define-public (cancel-poll (poll-id uint))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND)))
        (asserts! (or (is-eq tx-sender (get creator poll-data)) (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
        (asserts! (not (get finalized poll-data)) ERR_POLL_FINALIZED)
        (asserts! (not (is-poll-canceled poll-id)) ERR_POLL_CANCELED)
        (map-set canceled-polls poll-id true)
        (ok true)
    )
)

(define-read-only (get-current-poll-id)
    (var-get poll-nonce)
)

(define-read-only (get-delegation (poll-id uint) (delegator principal))
    (map-get? vote-delegations { poll-id: poll-id, delegator: delegator })
)

(define-read-only (get-delegation-power (poll-id uint) (delegate principal))
    (default-to u0 (map-get? delegation-power { poll-id: poll-id, delegate: delegate }))
)

(define-read-only (get-total-voting-power (poll-id uint) (voter principal))
    (get-voting-power poll-id voter)
)

(define-public (delegate-vote (poll-id uint) (delegate principal))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND))
          (current-power (default-to u0 (map-get? delegation-power { poll-id: poll-id, delegate: delegate }))))
        (asserts! (is-poll-active poll-id) ERR_POLL_ENDED)
        (asserts! (is-registered-voter poll-id tx-sender) ERR_UNAUTHORIZED)
        (asserts! (is-registered-voter poll-id delegate) ERR_DELEGATE_NOT_REGISTERED)
        (asserts! (not (is-eq tx-sender delegate)) ERR_SELF_DELEGATION)
        (asserts! (not (check-delegation-target poll-id tx-sender delegate)) ERR_CIRCULAR_DELEGATION)
        (asserts! (is-none (map-get? vote-commitments { poll-id: poll-id, voter: tx-sender })) ERR_ALREADY_VOTED)
        
        (match (map-get? vote-delegations { poll-id: poll-id, delegator: tx-sender })
            existing-delegation
                (if (get active existing-delegation)
                    (let ((old-delegate (get delegate existing-delegation))
                          (old-power (default-to u0 (map-get? delegation-power { poll-id: poll-id, delegate: old-delegate }))))
                        (map-set delegation-power { poll-id: poll-id, delegate: old-delegate } 
                            (if (> old-power u0) (- old-power u1) u0))
                        (map-set vote-delegations { poll-id: poll-id, delegator: tx-sender } {
                            delegate: delegate,
                            active: true
                        })
                        (map-set delegation-power { poll-id: poll-id, delegate: delegate } (+ current-power u1))
                        (ok true)
                    )
                    (begin
                        (map-set vote-delegations { poll-id: poll-id, delegator: tx-sender } {
                            delegate: delegate,
                            active: true
                        })
                        (map-set delegation-power { poll-id: poll-id, delegate: delegate } (+ current-power u1))
                        (ok true)
                    )
                )
            (begin
                (map-set vote-delegations { poll-id: poll-id, delegator: tx-sender } {
                    delegate: delegate,
                    active: true
                })
                (map-set delegation-power { poll-id: poll-id, delegate: delegate } (+ current-power u1))
                (ok true)
            )
        )
    )
)

(define-public (revoke-delegation (poll-id uint))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND))
          (delegation-data (unwrap! (map-get? vote-delegations { poll-id: poll-id, delegator: tx-sender }) ERR_NO_DELEGATION)))
        (asserts! (is-poll-active poll-id) ERR_POLL_ENDED)
        (asserts! (get active delegation-data) ERR_NO_DELEGATION)
        
        (let ((delegate (get delegate delegation-data))
              (current-power (default-to u0 (map-get? delegation-power { poll-id: poll-id, delegate: delegate }))))
            (map-set vote-delegations { poll-id: poll-id, delegator: tx-sender } 
                (merge delegation-data { active: false })
            )
            (map-set delegation-power { poll-id: poll-id, delegate: delegate } 
                (if (> current-power u0) (- current-power u1) u0)
            )
            (ok true)
        )
    )
)

(define-public (extend-poll (poll-id uint) (extension uint))
    (let ((poll-data (unwrap! (map-get? polls poll-id) ERR_POLL_NOT_FOUND)))
        (asserts! (is-eq tx-sender (get creator poll-data)) ERR_UNAUTHORIZED)
        (asserts! (not (get finalized poll-data)) ERR_POLL_FINALIZED)
        (asserts! (<= block-height (get end-block poll-data)) ERR_POLL_ENDED)
        (asserts! (> extension u0) ERR_INVALID_EXTENSION)
        
        (map-set polls poll-id (merge poll-data { 
            end-block: (+ (get end-block poll-data) extension),
            reveal-end-block: (+ (get reveal-end-block poll-data) extension)
        }))
        (ok true)
    )
)
