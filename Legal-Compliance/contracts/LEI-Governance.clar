;; Legal Entity Identifier Registry Smart Contract
;; This contract provides a decentralized system for registering and managing Legal Entity Identifiers (LEIs).
;; It features immutable audit trails, multi-tier administrative controls, ownership transfers, 
;; lifecycle status management, and automated expiration handling for regulatory compliance.

;; Authorization and access control errors
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INSUFFICIENT-PERMISSIONS (err u101))
(define-constant ERR-ADMIN-PRIVILEGES-REQUIRED (err u102))
(define-constant ERR-INVALID-ADMINISTRATOR (err u103))

;; Input validation errors
(define-constant ERR-MALFORMED-LEI-FORMAT (err u200))
(define-constant ERR-INVALID-LIFECYCLE-STATUS (err u201))
(define-constant ERR-INVALID-EXPIRATION-DATE (err u202))
(define-constant ERR-INVALID-PRINCIPAL-ADDRESS (err u203))

;; Business logic and state errors
(define-constant ERR-DUPLICATE-LEI-EXISTS (err u300))
(define-constant ERR-LEI-RECORD-NOT-FOUND (err u301))
(define-constant ERR-LEI-HAS-EXPIRED (err u302))
(define-constant ERR-IDENTICAL-OWNER-TRANSFER (err u303))

;; Entity lifecycle status constants
(define-constant lifecycle-status-active "ACTIVE")
(define-constant lifecycle-status-suspended "SUSPENDED")
(define-constant lifecycle-status-expired "EXPIRED")
(define-constant lifecycle-status-retired "RETIRED")

;; Administrative permission tiers
(define-constant permission-tier-super "SUPER")
(define-constant permission-tier-basic "BASIC")
(define-constant permission-tier-none "NONE")

;; System configuration limits
(define-constant maximum-entities-per-principal u50)
(define-constant required-lei-code-length u20)
(define-constant maximum-batch-operation-size u20)

;; Primary storage for all registered legal entity identifier records
(define-map entity-identifier-records
  { identifier-code: (string-ascii 20) }
  {
    controlling-principal: principal,
    lifecycle-status: (string-ascii 12),
    registration-block-height: uint,
    expiration-block-height: uint,
    last-modification-block: uint
  }
)

;; Index mapping principals to their owned entity collections
(define-map principal-entity-collection
  { principal-address: principal }
  { 
    total-entity-count: uint,
    identifier-list: (list 50 (string-ascii 20))
  }
)

;; Administrative access control registry
(define-map administrator-access-registry
  { administrator-principal: principal }
  { 
    access-enabled: bool,
    authorization-tier: (string-ascii 10)
  }
)

;; Contract-level state management
(define-data-var primary-contract-administrator principal tx-sender)
(define-data-var global-entity-registration-count uint u0)

;; Verifies that the identifier code conforms to the required 20-character ASCII format
(define-private (verify-identifier-format (identifier-code (string-ascii 20)))
  (is-eq (len identifier-code) required-lei-code-length)
)

;; Validates that the provided status matches one of the defined lifecycle states
(define-private (verify-lifecycle-status (status-value (string-ascii 12)))
  (or 
    (is-eq status-value lifecycle-status-active)
    (is-eq status-value lifecycle-status-suspended)
    (is-eq status-value lifecycle-status-expired)
    (is-eq status-value lifecycle-status-retired)
  )
)

;; Confirms that the principal address follows Stacks standard format
(define-private (verify-principal-validity (principal-to-check principal))
  (is-standard principal-to-check)
)

;; Determines whether the transaction sender has basic administrative privileges
(define-private (caller-has-basic-admin-rights)
  (let ((administrator-record (map-get? administrator-access-registry { administrator-principal: tx-sender })))
    (or
      (is-eq tx-sender (var-get primary-contract-administrator))
      (and 
        (is-some administrator-record)
        (get access-enabled (unwrap-panic administrator-record))
      )
    )
  )
)

;; Determines whether the transaction sender has elevated super-admin privileges
(define-private (caller-has-super-admin-rights)
  (let ((administrator-record (map-get? administrator-access-registry { administrator-principal: tx-sender })))
    (or
      (is-eq tx-sender (var-get primary-contract-administrator))
      (and 
        (is-some administrator-record)
        (get access-enabled (unwrap-panic administrator-record))
        (is-eq (get authorization-tier (unwrap-panic administrator-record)) permission-tier-super)
      )
    )
  )
)

;; Verifies whether the caller is authorized to modify a specific entity record
(define-private (caller-can-modify-entity (identifier-code (string-ascii 20)))
  (let ((entity-record (map-get? entity-identifier-records { identifier-code: identifier-code })))
    (if (is-some entity-record)
      (let ((record-data (unwrap-panic entity-record)))
        (or 
          (caller-has-basic-admin-rights)
          (is-eq tx-sender (get controlling-principal record-data))
        )
      )
      false
    )
  )
)

;; Adds an identifier to the principal's owned entity collection
(define-private (add-identifier-to-principal-collection (identifier-code (string-ascii 20)) (principal-address principal))
  (let (
    (current-collection (default-to 
      { total-entity-count: u0, identifier-list: (list) }
      (map-get? principal-entity-collection { principal-address: principal-address })
    ))
  )
    (let (
      (existing-identifier-list (get identifier-list current-collection))
      (existing-count (get total-entity-count current-collection))
    )
      (match (as-max-len? (append existing-identifier-list identifier-code) u50)
        new-list (begin
          (map-set principal-entity-collection
            { principal-address: principal-address }
            { 
              total-entity-count: (+ existing-count u1),
              identifier-list: new-list
            }
          )
          true
        )
        false
      )
    )
  )
)

;; Removes an identifier from the principal's owned entity collection
(define-private (remove-identifier-from-principal-collection (identifier-code (string-ascii 20)) (principal-address principal))
  (let ((current-collection (map-get? principal-entity-collection { principal-address: principal-address })))
    (if (is-some current-collection)
      (let (
        (collection-data (unwrap-panic current-collection))
        (existing-identifier-list (get identifier-list collection-data))
        (existing-count (get total-entity-count collection-data))
      )
        (let ((filter-operation-result (fold apply-identifier-filter existing-identifier-list 
          { identifier-to-remove: identifier-code, filtered-list: (list) }
        )))
          (map-set principal-entity-collection
            { principal-address: principal-address }
            { 
              total-entity-count: (- existing-count u1),
              identifier-list: (get filtered-list filter-operation-result)
            }
          )
          true
        )
      )
      true
    )
  )
)

;; Filter helper that excludes the target identifier during list iteration
(define-private (apply-identifier-filter
  (current-identifier (string-ascii 20))
  (accumulator { identifier-to-remove: (string-ascii 20), filtered-list: (list 50 (string-ascii 20)) })
)
  (let (
    (target-identifier (get identifier-to-remove accumulator))
    (accumulated-results (get filtered-list accumulator))
  )
    (if (is-eq current-identifier target-identifier)
      accumulator
      { 
        identifier-to-remove: target-identifier,
        filtered-list: (default-to accumulated-results 
          (as-max-len? (append accumulated-results current-identifier) u50)
        )
      }
    )
  )
)

;; Transfers primary contract ownership to a new administrator principal
(define-public (transfer-primary-ownership (new-administrator-principal principal))
  (begin
    (asserts! (is-eq tx-sender (var-get primary-contract-administrator)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (verify-principal-validity new-administrator-principal) ERR-INVALID-PRINCIPAL-ADDRESS)
    (asserts! (not (is-eq new-administrator-principal tx-sender)) ERR-IDENTICAL-OWNER-TRANSFER)
    (ok (var-set primary-contract-administrator new-administrator-principal))
  )
)

;; Grants administrative privileges to a principal with specified authorization tier
(define-public (grant-administrator-privileges (new-administrator-principal principal) (authorization-tier (string-ascii 10)))
  (begin
    (asserts! (is-eq tx-sender (var-get primary-contract-administrator)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (verify-principal-validity new-administrator-principal) ERR-INVALID-PRINCIPAL-ADDRESS)
    (asserts! 
      (or (is-eq authorization-tier permission-tier-super) (is-eq authorization-tier permission-tier-basic))
      ERR-INVALID-ADMINISTRATOR
    )
    (asserts! (not (is-eq new-administrator-principal tx-sender)) ERR-IDENTICAL-OWNER-TRANSFER)
    (ok (map-set administrator-access-registry 
      { administrator-principal: new-administrator-principal }
      { access-enabled: true, authorization-tier: authorization-tier }
    ))
  )
)

;; Revokes administrative privileges from a specified principal
(define-public (revoke-administrator-privileges (administrator-to-remove principal))
  (begin
    (asserts! (is-eq tx-sender (var-get primary-contract-administrator)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (verify-principal-validity administrator-to-remove) ERR-INVALID-PRINCIPAL-ADDRESS)
    (asserts! (not (is-eq administrator-to-remove tx-sender)) ERR-IDENTICAL-OWNER-TRANSFER)
    (ok (map-set administrator-access-registry 
      { administrator-principal: administrator-to-remove }
      { access-enabled: false, authorization-tier: permission-tier-none }
    ))
  )
)

;; Registers a new legal entity identifier with ownership and expiration parameters
(define-public (register-new-entity-identifier
  (identifier-code (string-ascii 20))
  (designated-owner-principal principal)
  (expiration-block-height uint)
)
  (begin
    (asserts! (caller-has-basic-admin-rights) ERR-ADMIN-PRIVILEGES-REQUIRED)
    (asserts! (verify-identifier-format identifier-code) ERR-MALFORMED-LEI-FORMAT)
    (asserts! (verify-principal-validity designated-owner-principal) ERR-INVALID-PRINCIPAL-ADDRESS)
    (asserts! (> expiration-block-height block-height) ERR-INVALID-EXPIRATION-DATE)
    (asserts! 
      (is-none (map-get? entity-identifier-records { identifier-code: identifier-code }))
      ERR-DUPLICATE-LEI-EXISTS
    )
    
    (map-set entity-identifier-records
      { identifier-code: identifier-code }
      {
        controlling-principal: designated-owner-principal,
        lifecycle-status: lifecycle-status-active,
        registration-block-height: block-height,
        expiration-block-height: expiration-block-height,
        last-modification-block: block-height
      }
    )
    
    (asserts! 
      (add-identifier-to-principal-collection identifier-code designated-owner-principal)
      ERR-INVALID-PRINCIPAL-ADDRESS
    )
    
    (var-set global-entity-registration-count (+ (var-get global-entity-registration-count) u1))
    
    (print {
      event-type: "entity-identifier-registered",
      identifier-code: identifier-code,
      owner-principal: designated-owner-principal,
      block-height: block-height
    })
    
    (ok true)
  )
)

;; Transfers controlling ownership of an entity identifier to a new principal
(define-public (transfer-entity-ownership (identifier-code (string-ascii 20)) (new-owner-principal principal))
  (begin
    (asserts! (verify-identifier-format identifier-code) ERR-MALFORMED-LEI-FORMAT)
    (asserts! (verify-principal-validity new-owner-principal) ERR-INVALID-PRINCIPAL-ADDRESS)
    (asserts! (caller-can-modify-entity identifier-code) ERR-INSUFFICIENT-PERMISSIONS)
    
    (let ((entity-record (unwrap! (map-get? entity-identifier-records { identifier-code: identifier-code }) ERR-LEI-RECORD-NOT-FOUND)))
      (let ((current-owner-principal (get controlling-principal entity-record)))
        (asserts! (not (is-eq current-owner-principal new-owner-principal)) ERR-IDENTICAL-OWNER-TRANSFER)
        
        (map-set entity-identifier-records
          { identifier-code: identifier-code }
          (merge entity-record { 
            controlling-principal: new-owner-principal,
            last-modification-block: block-height
          })
        )
        
        (asserts! (remove-identifier-from-principal-collection identifier-code current-owner-principal) ERR-INVALID-PRINCIPAL-ADDRESS)
        (asserts! (add-identifier-to-principal-collection identifier-code new-owner-principal) ERR-INVALID-PRINCIPAL-ADDRESS)
        
        (print {
          event-type: "entity-ownership-transferred",
          identifier-code: identifier-code,
          previous-owner: current-owner-principal,
          new-owner: new-owner-principal,
          block-height: block-height
        })
        
        (ok true)
      )
    )
  )
)

;; Updates the lifecycle status of a registered entity identifier
(define-public (update-entity-lifecycle-status (identifier-code (string-ascii 20)) (new-status-value (string-ascii 12)))
  (begin
    (asserts! (caller-has-basic-admin-rights) ERR-ADMIN-PRIVILEGES-REQUIRED)
    (asserts! (verify-identifier-format identifier-code) ERR-MALFORMED-LEI-FORMAT)
    (asserts! (verify-lifecycle-status new-status-value) ERR-INVALID-LIFECYCLE-STATUS)
    
    (let ((entity-record (unwrap! (map-get? entity-identifier-records { identifier-code: identifier-code }) ERR-LEI-RECORD-NOT-FOUND)))
      (map-set entity-identifier-records
        { identifier-code: identifier-code }
        (merge entity-record { 
          lifecycle-status: new-status-value,
          last-modification-block: block-height
        })
      )
      
      (print {
        event-type: "lifecycle-status-updated",
        identifier-code: identifier-code,
        new-status: new-status-value,
        block-height: block-height
      })
      
      (ok true)
    )
  )
)

;; Extends the expiration date for a registered entity identifier
(define-public (extend-entity-expiration (identifier-code (string-ascii 20)) (new-expiration-block uint))
  (begin
    (asserts! (caller-has-basic-admin-rights) ERR-ADMIN-PRIVILEGES-REQUIRED)
    (asserts! (verify-identifier-format identifier-code) ERR-MALFORMED-LEI-FORMAT)
    (asserts! (> new-expiration-block block-height) ERR-INVALID-EXPIRATION-DATE)
    
    (let ((entity-record (unwrap! (map-get? entity-identifier-records { identifier-code: identifier-code }) ERR-LEI-RECORD-NOT-FOUND)))
      (map-set entity-identifier-records
        { identifier-code: identifier-code }
        (merge entity-record { 
          expiration-block-height: new-expiration-block,
          lifecycle-status: lifecycle-status-active,
          last-modification-block: block-height
        })
      )
      
      (print {
        event-type: "entity-expiration-extended",
        identifier-code: identifier-code,
        new-expiration-block: new-expiration-block,
        block-height: block-height
      })
      
      (ok true)
    )
  )
)

;; Batch processes multiple entity expirations in a single transaction
(define-public (process-expired-entities-batch (identifier-code-list (list 20 (string-ascii 20))))
  (begin
    (asserts! (caller-has-super-admin-rights) ERR-UNAUTHORIZED-ACCESS)
    (ok (map mark-single-entity-expired identifier-code-list))
  )
)

;; Marks an individual entity as expired if it has passed its expiration date
(define-private (mark-single-entity-expired (identifier-code (string-ascii 20)))
  (let ((entity-record (map-get? entity-identifier-records { identifier-code: identifier-code })))
    (if (is-some entity-record)
      (let ((record-data (unwrap-panic entity-record)))
        (if (and 
          (< (get expiration-block-height record-data) block-height)
          (is-eq (get lifecycle-status record-data) lifecycle-status-active)
        )
          (map-set entity-identifier-records
            { identifier-code: identifier-code }
            (merge record-data { 
              lifecycle-status: lifecycle-status-expired,
              last-modification-block: block-height
            })
          )
          false
        )
      )
      false
    )
  )
)

;; Retrieves the complete record data for a specific entity identifier
(define-read-only (fetch-entity-identifier-details (identifier-code (string-ascii 20)))
  (ok (map-get? entity-identifier-records { identifier-code: identifier-code }))
)

;; Verifies whether an entity identifier is currently active and unexpired
(define-read-only (check-entity-identifier-validity (identifier-code (string-ascii 20)))
  (let ((entity-record (map-get? entity-identifier-records { identifier-code: identifier-code })))
    (if (is-some entity-record)
      (let ((record-data (unwrap-panic entity-record)))
        (ok (and 
          (is-eq (get lifecycle-status record-data) lifecycle-status-active)
          (> (get expiration-block-height record-data) block-height)
        ))
      )
      ERR-LEI-RECORD-NOT-FOUND
    )
  )
)

;; Retrieves all entity identifiers owned by a specific principal
(define-read-only (fetch-principal-entity-collection (principal-address principal))
  (ok (default-to 
    { total-entity-count: u0, identifier-list: (list) }
    (map-get? principal-entity-collection { principal-address: principal-address })
  ))
)

;; Retrieves global registry statistics and current contract state
(define-read-only (fetch-registry-statistics)
  (ok {
    total-registered-entities: (var-get global-entity-registration-count),
    primary-administrator: (var-get primary-contract-administrator),
    current-block-height: block-height
  })
)

;; Retrieves administrative access information for a specified principal
(define-read-only (fetch-administrator-information (principal-to-query principal))
  (let ((administrator-record (map-get? administrator-access-registry { administrator-principal: principal-to-query })))
    (ok {
      is-primary-owner: (is-eq principal-to-query (var-get primary-contract-administrator)),
      has-admin-access: (and 
        (is-some administrator-record)
        (get access-enabled (unwrap-panic administrator-record))
      ),
      authorization-tier: (if (is-some administrator-record)
        (get authorization-tier (unwrap-panic administrator-record))
        permission-tier-none
      )
    })
  )
)

;; Validates identifier code format for external verification
(define-read-only (validate-identifier-code-format (identifier-code (string-ascii 20)))
  (ok (verify-identifier-format identifier-code))
)

;; Initialize the contract deployer with super-administrator privileges
(map-set administrator-access-registry 
  { administrator-principal: tx-sender }
  { access-enabled: true, authorization-tier: permission-tier-super }
)