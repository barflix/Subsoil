;; Subsoil - Mining Rights and Extraction Permit Registry
;; Manages ownership boundaries, royalty obligations, and environmental compliance on-chain

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

(define-constant ERR-NOT-AUTHORIZED         (err u100))
(define-constant ERR-PERMIT-NOT-FOUND       (err u101))
(define-constant ERR-PERMIT-ALREADY-EXISTS  (err u102))
(define-constant ERR-PARCEL-NOT-FOUND       (err u103))
(define-constant ERR-PARCEL-ALREADY-EXISTS  (err u104))
(define-constant ERR-INVALID-PARAMS         (err u105))
(define-constant ERR-PERMIT-EXPIRED         (err u106))
(define-constant ERR-PERMIT-SUSPENDED       (err u107))
(define-constant ERR-PERMIT-REVOKED         (err u108))
(define-constant ERR-ROYALTY-UNPAID         (err u109))
(define-constant ERR-COMPLIANCE-VIOLATION   (err u110))
(define-constant ERR-TRANSFER-NOT-ALLOWED   (err u111))
(define-constant ERR-ALREADY-REGISTERED     (err u112))
(define-constant ERR-NOT-REGISTERED         (err u113))
(define-constant ERR-INSUFFICIENT-FUNDS     (err u114))
(define-constant ERR-PARCEL-OVERLAPS        (err u115))
(define-constant ERR-PERMIT-ACTIVE          (err u116))
(define-constant ERR-BOND-INSUFFICIENT      (err u117))

;; Permit status codes
(define-constant STATUS-PENDING    u0)
(define-constant STATUS-ACTIVE     u1)
(define-constant STATUS-SUSPENDED  u2)
(define-constant STATUS-REVOKED    u3)
(define-constant STATUS-EXPIRED    u4)
(define-constant STATUS-COMPLETED  u5)

;; Mineral type codes
(define-constant MINERAL-GOLD       u1)
(define-constant MINERAL-SILVER     u2)
(define-constant MINERAL-COPPER     u3)
(define-constant MINERAL-IRON       u4)
(define-constant MINERAL-COAL       u5)
(define-constant MINERAL-LITHIUM    u6)
(define-constant MINERAL-URANIUM    u7)
(define-constant MINERAL-DIAMOND    u8)
(define-constant MINERAL-OTHER      u99)

;; Royalty basis points (out of 10000) per mineral type defaults
(define-constant DEFAULT-ROYALTY-GOLD    u800)   ;; 8%
(define-constant DEFAULT-ROYALTY-SILVER  u600)   ;; 6%
(define-constant DEFAULT-ROYALTY-COPPER  u400)   ;; 4%
(define-constant DEFAULT-ROYALTY-IRON    u300)   ;; 3%
(define-constant DEFAULT-ROYALTY-COAL    u350)   ;; 3.5%
(define-constant DEFAULT-ROYALTY-LITHIUM u500)   ;; 5%
(define-constant DEFAULT-ROYALTY-URANIUM u1200)  ;; 12%
(define-constant DEFAULT-ROYALTY-DIAMOND u1500)  ;; 15%
(define-constant DEFAULT-ROYALTY-OTHER   u500)   ;; 5%

;; Environmental compliance check interval (in blocks, ~30 days at 10 min/block)
(define-constant COMPLIANCE-CHECK-INTERVAL u4320)

;; Minimum environmental bond (in uSTX) -- 1000 STX
(define-constant MIN-ENV-BOND u1000000000)

;; Maximum royalty basis points -- 50%
(define-constant MAX-ROYALTY-BPS u5000)

;; Permit duration limits (in blocks)
(define-constant MIN-PERMIT-DURATION u1440)    ;; ~10 days
(define-constant MAX-PERMIT-DURATION u262800)  ;; ~5 years

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var next-parcel-id uint u1)
(define-data-var next-permit-id uint u1)
(define-data-var total-royalties-collected uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var registry-paused bool false)
(define-data-var inspector-fee uint u10000000)  ;; 10 STX default

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Registered regulators / inspectors
(define-map regulators
  { regulator: principal }
  {
    name:           (string-ascii 64),
    active:         bool,
    permits-issued: uint,
    registered-at:  uint
  }
)

;; Land parcels with boundary data
(define-map parcels
  { parcel-id: uint }
  {
    owner:         principal,
    grid-x-min:    int,
    grid-y-min:    int,
    grid-x-max:    int,
    grid-y-max:    int,
    area-hectares: uint,
    region:        (string-ascii 64),
    description:   (string-ascii 256),
    registered-at: uint,
    has-permit:    bool,
    for-sale:      bool,
    sale-price:    uint
  }
)

;; Track parcel count per owner
(define-map owner-parcel-count
  { owner: principal }
  { count: uint }
)

;; Extraction permits
(define-map permits
  { permit-id: uint }
  {
    parcel-id:             uint,
    permittee:             principal,
    issued-by:             principal,
    mineral-type:          uint,
    status:                uint,
    issued-at:             uint,
    expires-at:            uint,
    royalty-bps:           uint,
    total-extracted-kg:    uint,
    total-royalties-due:   uint,
    total-royalties-paid:  uint,
    env-bond-amount:       uint,
    env-bond-returned:     bool,
    last-compliance-check: uint,
    compliance-score:      uint,  ;; 0-100
    violations:            uint,
    suspended-at:          uint,
    suspension-reason:     (string-ascii 256),
    notes:                 (string-ascii 256)
  }
)

;; Active permit index by parcel
(define-map parcel-permit
  { parcel-id: uint }
  { permit-id: uint }
)

;; Track permit count per permittee
(define-map permittee-permit-count
  { permittee: principal }
  { count: uint }
)

;; Royalty payment records
(define-map royalty-payments
  { permit-id: uint, payment-index: uint }
  {
    payer:        principal,
    amount:       uint,
    period-kg:    uint,
    paid-at:      uint,
    block-height: uint
  }
)

;; Royalty payment count per permit
(define-map royalty-payment-count
  { permit-id: uint }
  { count: uint }
)

;; Extraction reports submitted by permittees
(define-map extraction-reports
  { permit-id: uint, report-index: uint }
  {
    reported-by:  principal,
    period-start: uint,
    period-end:   uint,
    quantity-kg:  uint,
    royalty-due:  uint,
    reported-at:  uint,
    verified:     bool,
    verified-by:  (optional principal)
  }
)

;; Extraction report count per permit
(define-map extraction-report-count
  { permit-id: uint }
  { count: uint }
)

;; Environmental compliance inspection records
(define-map compliance-records
  { permit-id: uint, check-index: uint }
  {
    inspector:      principal,
    check-date:     uint,
    score:          uint,  ;; 0-100
    passed:         bool,
    findings:       (string-ascii 512),
    remediation-by: uint,
    remediated:     bool
  }
)

;; Compliance check count per permit
(define-map compliance-check-count
  { permit-id: uint }
  { count: uint }
)

;; Environmental bonds held in escrow
(define-map env-bonds
  { permit-id: uint }
  {
    depositor:    principal,
    amount:       uint,
    deposited-at: uint,
    released:     bool,
    forfeited:    bool
  }
)

;; Two-step permit transfers pending acceptance
(define-map pending-transfers
  { permit-id: uint }
  {
    from:       principal,
    to:         principal,
    initiated:  uint,
    expires-at: uint
  }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-contract-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

(define-private (is-regulator (addr principal))
  (match (map-get? regulators { regulator: addr })
    reg (get active reg)
    false
  )
)

(define-private (is-parcel-owner (parcel-id uint) (addr principal))
  (match (map-get? parcels { parcel-id: parcel-id })
    parcel (is-eq (get owner parcel) addr)
    false
  )
)

(define-private (is-permit-holder (permit-id uint) (addr principal))
  (match (map-get? permits { permit-id: permit-id })
    permit (is-eq (get permittee permit) addr)
    false
  )
)

(define-private (get-royalty-bps-for-mineral (mineral-type uint))
  (if (is-eq mineral-type MINERAL-GOLD)    DEFAULT-ROYALTY-GOLD
  (if (is-eq mineral-type MINERAL-SILVER)  DEFAULT-ROYALTY-SILVER
  (if (is-eq mineral-type MINERAL-COPPER)  DEFAULT-ROYALTY-COPPER
  (if (is-eq mineral-type MINERAL-IRON)    DEFAULT-ROYALTY-IRON
  (if (is-eq mineral-type MINERAL-COAL)    DEFAULT-ROYALTY-COAL
  (if (is-eq mineral-type MINERAL-LITHIUM) DEFAULT-ROYALTY-LITHIUM
  (if (is-eq mineral-type MINERAL-URANIUM) DEFAULT-ROYALTY-URANIUM
  (if (is-eq mineral-type MINERAL-DIAMOND) DEFAULT-ROYALTY-DIAMOND
    DEFAULT-ROYALTY-OTHER
  ))))))))
)

(define-private (calculate-royalty (quantity-kg uint) (royalty-bps uint))
  ;; royalty in uSTX = quantity-kg * royalty-bps / 10000
  ;; Extraction value per kg is expressed as 1 uSTX unit here;
  ;; real integrations would supply a price-oracle value per kg.
  (/ (* quantity-kg royalty-bps) u10000)
)

(define-private (permit-is-active (permit-id uint))
  (match (map-get? permits { permit-id: permit-id })
    permit (and
      (is-eq (get status permit) STATUS-ACTIVE)
      (< stacks-block-height (get expires-at permit))
    )
    false
  )
)

(define-private (increment-parcel-count (owner principal))
  (let ((current (default-to { count: u0 } (map-get? owner-parcel-count { owner: owner }))))
    (map-set owner-parcel-count { owner: owner } { count: (+ (get count current) u1) })
  )
)

(define-private (increment-permittee-count (permittee principal))
  (let ((current (default-to { count: u0 } (map-get? permittee-permit-count { permittee: permittee }))))
    (map-set permittee-permit-count { permittee: permittee } { count: (+ (get count current) u1) })
  )
)

;; ============================================================
;; ADMIN FUNCTIONS
;; ============================================================

;; Register a regulator / inspector
(define-public (register-regulator (regulator principal) (name (string-ascii 64)))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (not (get active (default-to
                    { name: "", active: false, permits-issued: u0, registered-at: u0 }
                    (map-get? regulators { regulator: regulator })))) ERR-ALREADY-REGISTERED)
    (asserts! (> (len name) u0) ERR-INVALID-PARAMS)
    (map-set regulators
      { regulator: regulator }
      {
        name:           name,
        active:         true,
        permits-issued: u0,
        registered-at:  stacks-block-height
      }
    )
    (ok true)
  )
)

;; Deactivate a regulator
(define-public (deactivate-regulator (regulator principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (let ((reg (unwrap! (map-get? regulators { regulator: regulator }) ERR-NOT-REGISTERED)))
      (map-set regulators
        { regulator: regulator }
        (merge reg { active: false })
      )
      (ok true)
    )
  )
)

;; Pause or unpause the registry
(define-public (set-registry-paused (paused bool))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (var-set registry-paused paused)
    (ok true)
  )
)

;; Update the inspector fee
(define-public (set-inspector-fee (fee uint))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (var-set inspector-fee fee)
    (ok true)
  )
)

;; Withdraw treasury balance to a recipient
(define-public (withdraw-treasury (amount uint) (recipient principal))
  (begin
    (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
    (asserts! (<= amount (var-get treasury-balance)) ERR-INSUFFICIENT-FUNDS)
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (as-contract (stx-transfer? amount tx-sender recipient))
  )
)

;; ============================================================
;; PARCEL REGISTRATION
;; ============================================================

;; Register a land parcel with grid-coordinate boundaries
(define-public (register-parcel
    (grid-x-min int)
    (grid-y-min int)
    (grid-x-max int)
    (grid-y-max int)
    (area-hectares uint)
    (region (string-ascii 64))
    (description (string-ascii 256)))
  (begin
    (asserts! (not (var-get registry-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (< grid-x-min grid-x-max) ERR-INVALID-PARAMS)
    (asserts! (< grid-y-min grid-y-max) ERR-INVALID-PARAMS)
    (asserts! (> area-hectares u0) ERR-INVALID-PARAMS)
    (asserts! (> (len region) u0) ERR-INVALID-PARAMS)
    (let ((parcel-id (var-get next-parcel-id)))
      (map-set parcels
        { parcel-id: parcel-id }
        {
          owner:         tx-sender,
          grid-x-min:    grid-x-min,
          grid-y-min:    grid-y-min,
          grid-x-max:    grid-x-max,
          grid-y-max:    grid-y-max,
          area-hectares: area-hectares,
          region:        region,
          description:   description,
          registered-at: stacks-block-height,
          has-permit:    false,
          for-sale:      false,
          sale-price:    u0
        }
      )
      (var-set next-parcel-id (+ parcel-id u1))
      (increment-parcel-count tx-sender)
      (ok parcel-id)
    )
  )
)

;; Transfer parcel ownership directly (gift or off-chain settlement)
(define-public (transfer-parcel (parcel-id uint) (new-owner principal))
  (begin
    (asserts! (not (var-get registry-paused)) ERR-NOT-AUTHORIZED)
    (let ((parcel (unwrap! (map-get? parcels { parcel-id: parcel-id }) ERR-PARCEL-NOT-FOUND)))
      (asserts! (is-eq (get owner parcel) tx-sender) ERR-NOT-AUTHORIZED)
      (asserts! (not (get has-permit parcel)) ERR-PERMIT-ACTIVE)
      (map-set parcels
        { parcel-id: parcel-id }
        (merge parcel { owner: new-owner, for-sale: false, sale-price: u0 })
      )
      (increment-parcel-count new-owner)
      (ok true)
    )
  )
)

;; List parcel for sale at a fixed price
(define-public (list-parcel-for-sale (parcel-id uint) (price uint))
  (begin
    (let ((parcel (unwrap! (map-get? parcels { parcel-id: parcel-id }) ERR-PARCEL-NOT-FOUND)))
      (asserts! (is-eq (get owner parcel) tx-sender) ERR-NOT-AUTHORIZED)
      (asserts! (not (get has-permit parcel)) ERR-PERMIT-ACTIVE)
      (asserts! (> price u0) ERR-INVALID-PARAMS)
      (map-set parcels
        { parcel-id: parcel-id }
        (merge parcel { for-sale: true, sale-price: price })
      )
      (ok true)
    )
  )
)

;; Cancel a parcel sale listing
(define-public (cancel-parcel-listing (parcel-id uint))
  (begin
    (let ((parcel (unwrap! (map-get? parcels { parcel-id: parcel-id }) ERR-PARCEL-NOT-FOUND)))
      (asserts! (is-eq (get owner parcel) tx-sender) ERR-NOT-AUTHORIZED)
      (map-set parcels
        { parcel-id: parcel-id }
        (merge parcel { for-sale: false, sale-price: u0 })
      )
      (ok true)
    )
  )
)

;; Purchase a listed parcel -- STX sent to current owner
(define-public (purchase-parcel (parcel-id uint))
  (begin
    (asserts! (not (var-get registry-paused)) ERR-NOT-AUTHORIZED)
    (let (
      (parcel (unwrap! (map-get? parcels { parcel-id: parcel-id }) ERR-PARCEL-NOT-FOUND))
      (buyer  tx-sender)
    )
      (asserts! (get for-sale parcel) ERR-TRANSFER-NOT-ALLOWED)
      (asserts! (not (is-eq buyer (get owner parcel))) ERR-INVALID-PARAMS)
      (let ((price  (get sale-price parcel))
            (seller (get owner parcel)))
        (try! (stx-transfer? price buyer seller))
        (map-set parcels
          { parcel-id: parcel-id }
          (merge parcel { owner: buyer, for-sale: false, sale-price: u0 })
        )
        (increment-parcel-count buyer)
        (ok true)
      )
    )
  )
)

;; ============================================================
;; PERMIT MANAGEMENT
;; ============================================================

;; Issue an extraction permit for a parcel (regulator only)
;; The permittee must have pre-approved the STX transfer for env-bond.
(define-public (issue-permit
    (parcel-id uint)
    (permittee principal)
    (mineral-type uint)
    (duration-blocks uint)
    (custom-royalty-bps uint)
    (env-bond uint)
    (notes (string-ascii 256)))
  (begin
    (asserts! (not (var-get registry-paused)) ERR-NOT-AUTHORIZED)
    (asserts! (is-regulator tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (>= duration-blocks MIN-PERMIT-DURATION) ERR-INVALID-PARAMS)
    (asserts! (<= duration-blocks MAX-PERMIT-DURATION) ERR-INVALID-PARAMS)
    (asserts! (<= custom-royalty-bps MAX-ROYALTY-BPS) ERR-INVALID-PARAMS)
    (asserts! (>= env-bond MIN-ENV-BOND) ERR-BOND-INSUFFICIENT)
    (let (
      (parcel    (unwrap! (map-get? parcels { parcel-id: parcel-id }) ERR-PARCEL-NOT-FOUND))
      (permit-id (var-get next-permit-id))
      (royalty-bps (if (is-eq custom-royalty-bps u0)
                       (get-royalty-bps-for-mineral mineral-type)
                       custom-royalty-bps))
    )
      (asserts! (not (get has-permit parcel)) ERR-PERMIT-ALREADY-EXISTS)
      ;; Permittee deposits the environmental bond into the contract
      (try! (stx-transfer? env-bond permittee (as-contract tx-sender)))
      (map-set env-bonds
        { permit-id: permit-id }
        {
          depositor:    permittee,
          amount:       env-bond,
          deposited-at: stacks-block-height,
          released:     false,
          forfeited:    false
        }
      )
      (map-set permits
        { permit-id: permit-id }
        {
          parcel-id:             parcel-id,
          permittee:             permittee,
          issued-by:             tx-sender,
          mineral-type:          mineral-type,
          status:                STATUS-ACTIVE,
          issued-at:             stacks-block-height,
          expires-at:            (+ stacks-block-height duration-blocks),
          royalty-bps:           royalty-bps,
          total-extracted-kg:    u0,
          total-royalties-due:   u0,
          total-royalties-paid:  u0,
          env-bond-amount:       env-bond,
          env-bond-returned:     false,
          last-compliance-check: stacks-block-height,
          compliance-score:      u100,
          violations:            u0,
          suspended-at:          u0,
          suspension-reason:     "",
          notes:                 notes
        }
      )
      (map-set parcel-permit { parcel-id: parcel-id } { permit-id: permit-id })
      (map-set parcels
        { parcel-id: parcel-id }
        (merge parcel { has-permit: true })
      )
      (var-set next-permit-id (+ permit-id u1))
      (increment-permittee-count permittee)
      ;; Update regulator permit-issued counter
      (let ((reg (unwrap! (map-get? regulators { regulator: tx-sender }) ERR-NOT-REGISTERED)))
        (map-set regulators
          { regulator: tx-sender }
          (merge reg { permits-issued: (+ (get permits-issued reg) u1) })
        )
      )
      (ok permit-id)
    )
  )
)

;; Suspend an active permit
(define-public (suspend-permit (permit-id uint) (reason (string-ascii 256)))
  (begin
    (asserts! (or (is-regulator tx-sender) (is-contract-owner)) ERR-NOT-AUTHORIZED)
    (let ((permit (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND)))
      (asserts! (is-eq (get status permit) STATUS-ACTIVE) ERR-PERMIT-SUSPENDED)
      (map-set permits
        { permit-id: permit-id }
        (merge permit {
          status:            STATUS-SUSPENDED,
          suspended-at:      stacks-block-height,
          suspension-reason: reason
        })
      )
      (ok true)
    )
  )
)

;; Reinstate a suspended permit
(define-public (reinstate-permit (permit-id uint))
  (begin
    (asserts! (or (is-regulator tx-sender) (is-contract-owner)) ERR-NOT-AUTHORIZED)
    (let ((permit (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND)))
      (asserts! (is-eq (get status permit) STATUS-SUSPENDED) ERR-INVALID-PARAMS)
      (asserts! (< stacks-block-height (get expires-at permit)) ERR-PERMIT-EXPIRED)
      (map-set permits
        { permit-id: permit-id }
        (merge permit {
          status:            STATUS-ACTIVE,
          suspension-reason: ""
        })
      )
      (ok true)
    )
  )
)

;; Permanently revoke a permit
(define-public (revoke-permit (permit-id uint))
  (begin
    (asserts! (or (is-regulator tx-sender) (is-contract-owner)) ERR-NOT-AUTHORIZED)
    (let (
      (permit    (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND))
      (parcel-id (get parcel-id permit))
    )
      (asserts! (not (is-eq (get status permit) STATUS-REVOKED))   ERR-PERMIT-REVOKED)
      (asserts! (not (is-eq (get status permit) STATUS-COMPLETED)) ERR-INVALID-PARAMS)
      (map-set permits
        { permit-id: permit-id }
        (merge permit { status: STATUS-REVOKED })
      )
      ;; Free the parcel so a new permit may be issued
      (let ((parcel (unwrap! (map-get? parcels { parcel-id: parcel-id }) ERR-PARCEL-NOT-FOUND)))
        (map-set parcels
          { parcel-id: parcel-id }
          (merge parcel { has-permit: false })
        )
      )
      (ok true)
    )
  )
)

;; Mark a permit as completed once it has expired and all royalties are settled
(define-public (complete-permit (permit-id uint))
  (begin
    (let ((permit (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND)))
      (asserts! (or
        (is-eq tx-sender (get permittee permit))
        (is-regulator tx-sender)
        (is-contract-owner)
      ) ERR-NOT-AUTHORIZED)
      (asserts! (>= stacks-block-height (get expires-at permit)) ERR-INVALID-PARAMS)
      (asserts! (is-eq (get status permit) STATUS-ACTIVE) ERR-INVALID-PARAMS)
      (asserts! (>= (get total-royalties-paid permit) (get total-royalties-due permit)) ERR-ROYALTY-UNPAID)
      (map-set permits
        { permit-id: permit-id }
        (merge permit { status: STATUS-COMPLETED })
      )
      (let (
        (parcel-id (get parcel-id permit))
        (parcel    (unwrap! (map-get? parcels { parcel-id: (get parcel-id permit) }) ERR-PARCEL-NOT-FOUND))
      )
        (map-set parcels
          { parcel-id: parcel-id }
          (merge parcel { has-permit: false })
        )
      )
      (ok true)
    )
  )
)

;; ============================================================
;; PERMIT TRANSFER (two-step: initiate then accept)
;; ============================================================

;; Initiate a permit transfer -- recipient has ~24 hours to accept
(define-public (initiate-permit-transfer (permit-id uint) (new-holder principal))
  (begin
    (asserts! (not (var-get registry-paused)) ERR-NOT-AUTHORIZED)
    (let ((permit (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND)))
      (asserts! (is-eq tx-sender (get permittee permit)) ERR-NOT-AUTHORIZED)
      (asserts! (is-eq (get status permit) STATUS-ACTIVE) ERR-TRANSFER-NOT-ALLOWED)
      (asserts! (< stacks-block-height (get expires-at permit)) ERR-PERMIT-EXPIRED)
      ;; No outstanding royalties before transfer
      (asserts! (>= (get total-royalties-paid permit) (get total-royalties-due permit)) ERR-ROYALTY-UNPAID)
      (map-set pending-transfers
        { permit-id: permit-id }
        {
          from:       tx-sender,
          to:         new-holder,
          initiated:  stacks-block-height,
          expires-at: (+ stacks-block-height u144)
        }
      )
      (ok true)
    )
  )
)

;; Accept a pending permit transfer
(define-public (accept-permit-transfer (permit-id uint))
  (begin
    (asserts! (not (var-get registry-paused)) ERR-NOT-AUTHORIZED)
    (let (
      (transfer (unwrap! (map-get? pending-transfers { permit-id: permit-id }) ERR-TRANSFER-NOT-ALLOWED))
      (permit   (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND))
    )
      (asserts! (is-eq tx-sender (get to transfer)) ERR-NOT-AUTHORIZED)
      (asserts! (< stacks-block-height (get expires-at transfer)) ERR-PERMIT-EXPIRED)
      (map-set permits
        { permit-id: permit-id }
        (merge permit { permittee: tx-sender })
      )
      (map-delete pending-transfers { permit-id: permit-id })
      (increment-permittee-count tx-sender)
      (ok true)
    )
  )
)

;; Cancel a pending permit transfer
(define-public (cancel-permit-transfer (permit-id uint))
  (begin
    (let ((transfer (unwrap! (map-get? pending-transfers { permit-id: permit-id }) ERR-TRANSFER-NOT-ALLOWED)))
      (asserts! (or
        (is-eq tx-sender (get from transfer))
        (is-contract-owner)
      ) ERR-NOT-AUTHORIZED)
      (map-delete pending-transfers { permit-id: permit-id })
      (ok true)
    )
  )
)

;; ============================================================
;; EXTRACTION REPORTING
;; ============================================================

;; Submit an extraction report for a billing period
(define-public (submit-extraction-report
    (permit-id uint)
    (period-start uint)
    (period-end uint)
    (quantity-kg uint))
  (begin
    (asserts! (not (var-get registry-paused)) ERR-NOT-AUTHORIZED)
    (let ((permit (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND)))
      (asserts! (is-eq tx-sender (get permittee permit)) ERR-NOT-AUTHORIZED)
      (asserts! (is-eq (get status permit) STATUS-ACTIVE) ERR-PERMIT-SUSPENDED)
      (asserts! (< stacks-block-height (get expires-at permit)) ERR-PERMIT-EXPIRED)
      (asserts! (> quantity-kg u0) ERR-INVALID-PARAMS)
      (asserts! (< period-start period-end) ERR-INVALID-PARAMS)
      (let (
        (royalty-due  (calculate-royalty quantity-kg (get royalty-bps permit)))
        (report-count (default-to { count: u0 } (map-get? extraction-report-count { permit-id: permit-id })))
        (report-index (get count report-count))
      )
        (map-set extraction-reports
          { permit-id: permit-id, report-index: report-index }
          {
            reported-by:  tx-sender,
            period-start: period-start,
            period-end:   period-end,
            quantity-kg:  quantity-kg,
            royalty-due:  royalty-due,
            reported-at:  stacks-block-height,
            verified:     false,
            verified-by:  none
          }
        )
        (map-set extraction-report-count
          { permit-id: permit-id }
          { count: (+ report-index u1) }
        )
        ;; Accumulate totals on the permit record
        (map-set permits
          { permit-id: permit-id }
          (merge permit {
            total-extracted-kg:  (+ (get total-extracted-kg permit) quantity-kg),
            total-royalties-due: (+ (get total-royalties-due permit) royalty-due)
          })
        )
        (ok report-index)
      )
    )
  )
)

;; Verify an extraction report (regulator only)
(define-public (verify-extraction-report (permit-id uint) (report-index uint))
  (begin
    (asserts! (is-regulator tx-sender) ERR-NOT-AUTHORIZED)
    (let ((report (unwrap! (map-get? extraction-reports
                   { permit-id: permit-id, report-index: report-index })
                   ERR-PERMIT-NOT-FOUND)))
      (asserts! (not (get verified report)) ERR-INVALID-PARAMS)
      (map-set extraction-reports
        { permit-id: permit-id, report-index: report-index }
        (merge report { verified: true, verified-by: (some tx-sender) })
      )
      (ok true)
    )
  )
)

;; ============================================================
;; ROYALTY PAYMENTS
;; ============================================================

;; Pay outstanding royalties for a permit -- STX goes to contract treasury
(define-public (pay-royalties (permit-id uint) (amount uint))
  (begin
    (asserts! (not (var-get registry-paused)) ERR-NOT-AUTHORIZED)
    (let ((permit (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND)))
      (asserts! (or
        (is-eq tx-sender (get permittee permit))
        (is-contract-owner)
      ) ERR-NOT-AUTHORIZED)
      (asserts! (not (is-eq (get status permit) STATUS-REVOKED)) ERR-PERMIT-REVOKED)
      (asserts! (> amount u0) ERR-INVALID-PARAMS)
      (let (
        (outstanding   (- (get total-royalties-due permit) (get total-royalties-paid permit)))
        (pay-amount    (if (> amount outstanding) outstanding amount))
        (payment-count (default-to { count: u0 } (map-get? royalty-payment-count { permit-id: permit-id })))
        (payment-index (get count payment-count))
      )
        (asserts! (> outstanding u0) ERR-INVALID-PARAMS)
        (try! (stx-transfer? pay-amount tx-sender (as-contract tx-sender)))
        (var-set treasury-balance          (+ (var-get treasury-balance) pay-amount))
        (var-set total-royalties-collected (+ (var-get total-royalties-collected) pay-amount))
        (map-set royalty-payments
          { permit-id: permit-id, payment-index: payment-index }
          {
            payer:        tx-sender,
            amount:       pay-amount,
            period-kg:    (get total-extracted-kg permit),
            paid-at:      stacks-block-height,
            block-height: stacks-block-height
          }
        )
        (map-set royalty-payment-count
          { permit-id: permit-id }
          { count: (+ payment-index u1) }
        )
        (map-set permits
          { permit-id: permit-id }
          (merge permit {
            total-royalties-paid: (+ (get total-royalties-paid permit) pay-amount)
          })
        )
        (ok pay-amount)
      )
    )
  )
)

;; ============================================================
;; ENVIRONMENTAL COMPLIANCE
;; ============================================================

;; Submit an environmental compliance inspection (regulator only)
;; Scores below 60 count as a violation; 3 violations auto-suspend the permit.
(define-public (submit-compliance-check
    (permit-id uint)
    (score uint)
    (findings (string-ascii 512))
    (remediation-blocks uint))
  (begin
    (asserts! (is-regulator tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (<= score u100) ERR-INVALID-PARAMS)
    (let (
      (permit      (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND))
      (check-count (default-to { count: u0 } (map-get? compliance-check-count { permit-id: permit-id })))
      (check-index (get count check-count))
      (passed      (>= score u60))
    )
      (asserts! (not (is-eq (get status permit) STATUS-REVOKED)) ERR-PERMIT-REVOKED)
      (map-set compliance-records
        { permit-id: permit-id, check-index: check-index }
        {
          inspector:      tx-sender,
          check-date:     stacks-block-height,
          score:          score,
          passed:         passed,
          findings:       findings,
          remediation-by: (+ stacks-block-height remediation-blocks),
          remediated:     passed  ;; no remediation needed when the inspection passes
        }
      )
      (map-set compliance-check-count
        { permit-id: permit-id }
        { count: (+ check-index u1) }
      )
      (let ((new-violations (if passed (get violations permit) (+ (get violations permit) u1))))
        ;; Auto-suspend on 3 or more cumulative violations
        (if (and (not passed) (>= new-violations u3))
          (map-set permits
            { permit-id: permit-id }
            (merge permit {
              status:                STATUS-SUSPENDED,
              suspended-at:          stacks-block-height,
              suspension-reason:     "Auto-suspended: 3 or more compliance violations",
              last-compliance-check: stacks-block-height,
              compliance-score:      score,
              violations:            new-violations
            })
          )
          (map-set permits
            { permit-id: permit-id }
            (merge permit {
              last-compliance-check: stacks-block-height,
              compliance-score:      score,
              violations:            new-violations
            })
          )
        )
      )
      (ok check-index)
    )
  )
)

;; Mark a compliance finding as remediated (regulator only)
(define-public (mark-remediated (permit-id uint) (check-index uint))
  (begin
    (asserts! (is-regulator tx-sender) ERR-NOT-AUTHORIZED)
    (let ((record (unwrap! (map-get? compliance-records
                   { permit-id: permit-id, check-index: check-index })
                   ERR-PERMIT-NOT-FOUND)))
      (asserts! (not (get remediated record)) ERR-INVALID-PARAMS)
      (map-set compliance-records
        { permit-id: permit-id, check-index: check-index }
        (merge record { remediated: true })
      )
      (ok true)
    )
  )
)

;; ============================================================
;; ENVIRONMENTAL BOND MANAGEMENT
;; ============================================================

;; Release environmental bond back to the permittee after clean completion
(define-public (release-env-bond (permit-id uint))
  (begin
    (asserts! (or (is-regulator tx-sender) (is-contract-owner)) ERR-NOT-AUTHORIZED)
    (let (
      (permit (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND))
      (bond   (unwrap! (map-get? env-bonds { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND))
    )
      (asserts! (is-eq (get status permit) STATUS-COMPLETED) ERR-INVALID-PARAMS)
      (asserts! (not (get released bond))  ERR-INVALID-PARAMS)
      (asserts! (not (get forfeited bond)) ERR-INVALID-PARAMS)
      (asserts! (is-eq (get violations permit) u0) ERR-COMPLIANCE-VIOLATION)
      (asserts! (>= (get total-royalties-paid permit) (get total-royalties-due permit)) ERR-ROYALTY-UNPAID)
      (let ((bond-amount (get amount bond)))
        (try! (as-contract (stx-transfer? bond-amount tx-sender (get depositor bond))))
        (map-set env-bonds
          { permit-id: permit-id }
          (merge bond { released: true })
        )
        (map-set permits
          { permit-id: permit-id }
          (merge permit { env-bond-returned: true })
        )
        (ok bond-amount)
      )
    )
  )
)

;; Forfeit the environmental bond to the treasury after revocation
(define-public (forfeit-env-bond (permit-id uint))
  (begin
    (asserts! (or (is-regulator tx-sender) (is-contract-owner)) ERR-NOT-AUTHORIZED)
    (let (
      (permit (unwrap! (map-get? permits { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND))
      (bond   (unwrap! (map-get? env-bonds { permit-id: permit-id }) ERR-PERMIT-NOT-FOUND))
    )
      (asserts! (is-eq (get status permit) STATUS-REVOKED) ERR-INVALID-PARAMS)
      (asserts! (not (get released bond))  ERR-INVALID-PARAMS)
      (asserts! (not (get forfeited bond)) ERR-INVALID-PARAMS)
      (map-set env-bonds
        { permit-id: permit-id }
        (merge bond { forfeited: true })
      )
      (var-set treasury-balance (+ (var-get treasury-balance) (get amount bond)))
      (ok (get amount bond))
    )
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

(define-read-only (get-parcel (parcel-id uint))
  (map-get? parcels { parcel-id: parcel-id })
)

(define-read-only (get-permit (permit-id uint))
  (map-get? permits { permit-id: permit-id })
)

(define-read-only (get-permit-for-parcel (parcel-id uint))
  (match (map-get? parcel-permit { parcel-id: parcel-id })
    ref (map-get? permits { permit-id: (get permit-id ref) })
    none
  )
)

(define-read-only (get-regulator (addr principal))
  (map-get? regulators { regulator: addr })
)

(define-read-only (get-env-bond (permit-id uint))
  (map-get? env-bonds { permit-id: permit-id })
)

(define-read-only (get-extraction-report (permit-id uint) (report-index uint))
  (map-get? extraction-reports { permit-id: permit-id, report-index: report-index })
)

(define-read-only (get-extraction-report-count (permit-id uint))
  (default-to { count: u0 } (map-get? extraction-report-count { permit-id: permit-id }))
)

(define-read-only (get-compliance-record (permit-id uint) (check-index uint))
  (map-get? compliance-records { permit-id: permit-id, check-index: check-index })
)

(define-read-only (get-compliance-check-count (permit-id uint))
  (default-to { count: u0 } (map-get? compliance-check-count { permit-id: permit-id }))
)

(define-read-only (get-royalty-payment (permit-id uint) (payment-index uint))
  (map-get? royalty-payments { permit-id: permit-id, payment-index: payment-index })
)

(define-read-only (get-royalty-payment-count (permit-id uint))
  (default-to { count: u0 } (map-get? royalty-payment-count { permit-id: permit-id }))
)

(define-read-only (get-outstanding-royalties (permit-id uint))
  (match (map-get? permits { permit-id: permit-id })
    permit (let (
      (due  (get total-royalties-due permit))
      (paid (get total-royalties-paid permit))
    )
      (ok (if (> due paid) (- due paid) u0))
    )
    ERR-PERMIT-NOT-FOUND
  )
)

;; Returns effective status, reflecting expiry even when stored as ACTIVE
(define-read-only (get-permit-status (permit-id uint))
  (match (map-get? permits { permit-id: permit-id })
    permit (if (and
                  (is-eq (get status permit) STATUS-ACTIVE)
                  (>= stacks-block-height (get expires-at permit)))
               (ok STATUS-EXPIRED)
               (ok (get status permit)))
    ERR-PERMIT-NOT-FOUND
  )
)

(define-read-only (get-pending-transfer (permit-id uint))
  (map-get? pending-transfers { permit-id: permit-id })
)

(define-read-only (get-owner-parcel-count (owner principal))
  (default-to { count: u0 } (map-get? owner-parcel-count { owner: owner }))
)

(define-read-only (get-permittee-permit-count (permittee principal))
  (default-to { count: u0 } (map-get? permittee-permit-count { permittee: permittee }))
)

(define-read-only (get-registry-stats)
  {
    total-parcels:             (- (var-get next-parcel-id) u1),
    total-permits:             (- (var-get next-permit-id) u1),
    total-royalties-collected: (var-get total-royalties-collected),
    treasury-balance:          (var-get treasury-balance),
    registry-paused:           (var-get registry-paused),
    inspector-fee:             (var-get inspector-fee),
    current-block:             stacks-block-height
  }
)

;; Returns true when the permit is active, last checked within interval, score >= 60, and <3 violations
(define-read-only (is-permit-compliant (permit-id uint))
  (match (map-get? permits { permit-id: permit-id })
    permit (ok (and
      (is-eq (get status permit) STATUS-ACTIVE)
      (>= (get compliance-score permit) u60)
      (< (get violations permit) u3)
      (<= (- stacks-block-height (get last-compliance-check permit)) COMPLIANCE-CHECK-INTERVAL)
    ))
    ERR-PERMIT-NOT-FOUND
  )
)

;; Convenience: return the default royalty rate (bps) for a given mineral type
(define-read-only (get-royalty-rate-for-mineral (mineral-type uint))
  (ok (get-royalty-bps-for-mineral mineral-type))
)

;; Estimate royalty due for a given extraction quantity and mineral type
(define-read-only (estimate-royalty (quantity-kg uint) (mineral-type uint))
  (ok (calculate-royalty quantity-kg (get-royalty-bps-for-mineral mineral-type)))
)
