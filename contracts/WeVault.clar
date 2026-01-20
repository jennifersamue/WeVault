(define-constant delay-blocks u144)
(define-constant max-signers u20)

(define-constant state-pending u0)
(define-constant state-canceled u1)
(define-constant state-executed u2)

(define-constant err-unauthorized u401)
(define-constant err-not-found u404)
(define-constant err-too-early u102)
(define-constant err-too-late u103)
(define-constant err-invalid u400)
(define-constant err-conflict u409)
(define-constant err-not-configured u500)
(define-constant err-insufficient-approvals u422)
(define-constant err-limit u413)

(define-data-var admin (optional principal) none)
(define-data-var signer-count uint u0)
(define-data-var required-sigs uint u0)
(define-data-var next-tx-id uint u0)

(define-map signers principal bool)
(define-map tx-approvals { tx-id: uint, signer: principal } bool)
(define-map pending-tx uint { target: principal, amount: uint, unlock-height: uint, proposer: principal, approvals: uint, state: uint })

(define-private (is-admin (sender principal))
  (is-eq (var-get admin) (some sender))
)

(define-private (is-signer (who principal))
  (is-some (map-get? signers who))
)

(define-public (bootstrap)
  (begin
    (asserts! (is-none (var-get admin)) (err err-unauthorized))
    (var-set admin (some tx-sender))
    (ok true)
  )
)

(define-public (transfer-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) (err err-unauthorized))
    (var-set admin (some new-admin))
    (ok true)
  )
)

(define-public (add-signer (signer principal))
  (begin
    (asserts! (is-admin tx-sender) (err err-unauthorized))
    (asserts! (is-none (map-get? signers signer)) (err err-conflict))
    (asserts! (< (var-get signer-count) max-signers) (err err-limit))
    (map-set signers signer true)
    (var-set signer-count (+ (var-get signer-count) u1))
    (ok true)
  )
)

(define-public (remove-signer (signer principal))
  (begin
    (asserts! (is-admin tx-sender) (err err-unauthorized))
    (asserts! (is-some (map-get? signers signer)) (err err-not-found))
    (let ((new-count (- (var-get signer-count) u1)))
      (asserts! (>= new-count (var-get required-sigs)) (err err-invalid))
      (map-delete signers signer)
      (var-set signer-count new-count)
      (ok true)
    )
  )
)

(define-public (set-required-sigs (required uint))
  (begin
    (asserts! (is-admin tx-sender) (err err-unauthorized))
    (asserts! (> required u0) (err err-invalid))
    (asserts! (<= required (var-get signer-count)) (err err-invalid))
    (var-set required-sigs required)
    (ok true)
  )
)

(define-public (initiate-tx (target principal) (amount uint))
  (begin
    (asserts! (is-signer tx-sender) (err err-unauthorized))
    (asserts! (> (var-get required-sigs) u0) (err err-not-configured))
    (asserts! (> amount u0) (err err-invalid))
    (let ((tx-id (var-get next-tx-id))
          (unlock-height (+ burn-block-height delay-blocks)))
      (var-set next-tx-id (+ tx-id u1))
      (map-set pending-tx tx-id { target: target, amount: amount, unlock-height: unlock-height, proposer: tx-sender, approvals: u1, state: state-pending })
      (map-set tx-approvals { tx-id: tx-id, signer: tx-sender } true)
      (print { event: "tx-initiated", tx-id: tx-id, proposer: tx-sender, target: target, amount: amount, unlock-height: unlock-height })
      (ok tx-id)
    )
  )
)

(define-public (approve-tx (tx-id uint))
  (let ((tx-data (unwrap! (map-get? pending-tx tx-id) (err err-not-found))))
    (begin
      (asserts! (is-signer tx-sender) (err err-unauthorized))
      (asserts! (is-eq (get state tx-data) state-pending) (err err-invalid))
      (asserts! (is-none (map-get? tx-approvals { tx-id: tx-id, signer: tx-sender })) (err err-conflict))
      (map-set tx-approvals { tx-id: tx-id, signer: tx-sender } true)
      (map-set pending-tx tx-id {
        target: (get target tx-data),
        amount: (get amount tx-data),
        unlock-height: (get unlock-height tx-data),
        proposer: (get proposer tx-data),
        approvals: (+ (get approvals tx-data) u1),
        state: (get state tx-data)
      })
      (print { event: "tx-approved", tx-id: tx-id, signer: tx-sender, approvals: (+ (get approvals tx-data) u1) })
      (ok true)
    )
  )
)

(define-public (revoke-approval (tx-id uint))
  (let ((tx-data (unwrap! (map-get? pending-tx tx-id) (err err-not-found))))
    (begin
      (asserts! (is-signer tx-sender) (err err-unauthorized))
      (asserts! (is-eq (get state tx-data) state-pending) (err err-invalid))
      (asserts! (is-some (map-get? tx-approvals { tx-id: tx-id, signer: tx-sender })) (err err-not-found))
      (asserts! (> (get approvals tx-data) u0) (err err-invalid))
      (map-delete tx-approvals { tx-id: tx-id, signer: tx-sender })
      (map-set pending-tx tx-id {
        target: (get target tx-data),
        amount: (get amount tx-data),
        unlock-height: (get unlock-height tx-data),
        proposer: (get proposer tx-data),
        approvals: (- (get approvals tx-data) u1),
        state: (get state tx-data)
      })
      (print { event: "tx-approval-revoked", tx-id: tx-id, signer: tx-sender, approvals: (- (get approvals tx-data) u1) })
      (ok true)
    )
  )
)

(define-public (cancel-tx (tx-id uint))
  (let ((tx-data (unwrap! (map-get? pending-tx tx-id) (err err-not-found))))
    (begin
      (asserts! (or (is-admin tx-sender) (is-signer tx-sender)) (err err-unauthorized))
      (asserts! (is-eq (get state tx-data) state-pending) (err err-invalid))
      (asserts! (< burn-block-height (get unlock-height tx-data)) (err err-too-late))
      (map-set pending-tx tx-id {
        target: (get target tx-data),
        amount: (get amount tx-data),
        unlock-height: (get unlock-height tx-data),
        proposer: (get proposer tx-data),
        approvals: (get approvals tx-data),
        state: state-canceled
      })
      (print { event: "tx-canceled", tx-id: tx-id, canceler: tx-sender })
      (ok true)
    )
  )
)

(define-public (finalize-tx (tx-id uint))
  (let ((tx-data (unwrap! (map-get? pending-tx tx-id) (err err-not-found))))
    (begin
      (asserts! (is-signer tx-sender) (err err-unauthorized))
      (asserts! (is-eq (get state tx-data) state-pending) (err err-invalid))
      (asserts! (>= burn-block-height (get unlock-height tx-data)) (err err-too-early))
      (asserts! (>= (get approvals tx-data) (var-get required-sigs)) (err err-insufficient-approvals))
      (let ((transfer-result (as-contract (stx-transfer? (get amount tx-data) tx-sender (get target tx-data)))))
        (match transfer-result
          ok-value
            (begin
              (map-set pending-tx tx-id {
                target: (get target tx-data),
                amount: (get amount tx-data),
                unlock-height: (get unlock-height tx-data),
                proposer: (get proposer tx-data),
                approvals: (get approvals tx-data),
                state: state-executed
              })
              (print { event: "tx-executed", tx-id: tx-id, target: (get target tx-data), amount: (get amount tx-data) })
              (ok true)
            )
          err-code (err err-code)
        )
      )
    )
  )
)
