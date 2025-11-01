# Legal Entity Identifier Registry Smart Contract

## Overview

This smart contract provides a decentralized system for registering and managing Legal Entity Identifiers (LEIs) on the Stacks blockchain. It implements a comprehensive registry with immutable audit trails, multi-tier administrative controls, ownership transfers, lifecycle status management, and automated expiration handling for regulatory compliance.

## Features

### Core Functionality
- Register new legal entity identifiers with ownership and expiration parameters
- Transfer entity ownership between principals
- Update lifecycle status of registered entities
- Extend expiration dates for active entities
- Batch processing for expired entities
- Query entity details and validation status

### Access Control
- Multi-tier administrative system (Super Admin and Basic Admin)
- Primary contract administrator with full privileges
- Granular permission management
- Owner-based entity modification rights

### Data Management
- Principal-to-entity mapping for efficient queries
- Immutable audit trail with block height tracking
- Automatic expiration handling
- Entity collection management per principal

## Entity Lifecycle States

The contract supports four distinct lifecycle statuses:

- **ACTIVE**: Entity is currently valid and operational
- **SUSPENDED**: Entity is temporarily inactive
- **EXPIRED**: Entity has passed its expiration date
- **RETIRED**: Entity has been permanently deactivated

## Administrative Tiers

### Super Administrator
- Full access to all contract functions
- Can process batch operations
- Granted to contract deployer by default

### Basic Administrator
- Can register new entities
- Can update entity lifecycle status
- Can extend entity expirations
- Cannot perform batch operations

### Primary Owner
- Has all Super Administrator privileges
- Can transfer primary ownership
- Can grant and revoke administrator privileges
- Single principal with ultimate control

## Error Codes

### Authorization Errors (100-103)
- `ERR-UNAUTHORIZED-ACCESS (100)`: Caller lacks necessary permissions
- `ERR-INSUFFICIENT-PERMISSIONS (101)`: Insufficient rights to modify entity
- `ERR-ADMIN-PRIVILEGES-REQUIRED (102)`: Administrative access required
- `ERR-INVALID-ADMINISTRATOR (103)`: Invalid administrator configuration

### Validation Errors (200-203)
- `ERR-MALFORMED-LEI-FORMAT (200)`: Identifier does not meet format requirements
- `ERR-INVALID-LIFECYCLE-STATUS (201)`: Status value not recognized
- `ERR-INVALID-EXPIRATION-DATE (202)`: Expiration date in the past
- `ERR-INVALID-PRINCIPAL-ADDRESS (203)`: Principal address is invalid

### Business Logic Errors (300-303)
- `ERR-DUPLICATE-LEI-EXISTS (300)`: Identifier already registered
- `ERR-LEI-RECORD-NOT-FOUND (301)`: Entity not found in registry
- `ERR-LEI-HAS-EXPIRED (302)`: Entity has passed expiration date
- `ERR-IDENTICAL-OWNER-TRANSFER (303)`: Cannot transfer to same owner

## System Limits

- Maximum entities per principal: 50
- Required LEI code length: 20 ASCII characters
- Maximum batch operation size: 20 entities

## Public Functions

### Administrative Functions

#### transfer-primary-ownership
Transfers primary contract ownership to a new administrator principal.

**Parameters:**
- `new-administrator-principal`: Principal to receive ownership

**Requirements:**
- Caller must be current primary administrator
- New administrator must be valid principal
- Cannot transfer to self

#### grant-administrator-privileges
Grants administrative privileges to a principal with specified authorization tier.

**Parameters:**
- `new-administrator-principal`: Principal to grant privileges
- `authorization-tier`: Either "SUPER" or "BASIC"

**Requirements:**
- Caller must be primary administrator
- Valid principal address
- Valid authorization tier

#### revoke-administrator-privileges
Revokes administrative privileges from a specified principal.

**Parameters:**
- `administrator-to-remove`: Principal to revoke privileges from

**Requirements:**
- Caller must be primary administrator
- Cannot revoke own privileges

### Entity Management Functions

#### register-new-entity-identifier
Registers a new legal entity identifier with ownership and expiration parameters.

**Parameters:**
- `identifier-code`: 20-character ASCII identifier
- `designated-owner-principal`: Principal that will own the entity
- `expiration-block-height`: Block height when entity expires

**Requirements:**
- Caller must have basic admin rights
- Valid identifier format
- Expiration must be in future
- Identifier must not already exist

#### transfer-entity-ownership
Transfers controlling ownership of an entity identifier to a new principal.

**Parameters:**
- `identifier-code`: Entity identifier to transfer
- `new-owner-principal`: Principal to receive ownership

**Requirements:**
- Caller must be entity owner or administrator
- Valid identifier and principal
- Cannot transfer to current owner

#### update-entity-lifecycle-status
Updates the lifecycle status of a registered entity identifier.

**Parameters:**
- `identifier-code`: Entity identifier to update
- `new-status-value`: New lifecycle status (ACTIVE, SUSPENDED, EXPIRED, or RETIRED)

**Requirements:**
- Caller must have basic admin rights
- Valid identifier and status value
- Entity must exist

#### extend-entity-expiration
Extends the expiration date for a registered entity identifier.

**Parameters:**
- `identifier-code`: Entity identifier to extend
- `new-expiration-block`: New expiration block height

**Requirements:**
- Caller must have basic admin rights
- New expiration must be in future
- Entity must exist
- Automatically sets status to ACTIVE

#### process-expired-entities-batch
Batch processes multiple entity expirations in a single transaction.

**Parameters:**
- `identifier-code-list`: List of up to 20 identifiers to process

**Requirements:**
- Caller must have super admin rights
- Automatically marks expired ACTIVE entities

## Read-Only Functions

### fetch-entity-identifier-details
Retrieves the complete record data for a specific entity identifier.

**Parameters:**
- `identifier-code`: Entity identifier to query

**Returns:**
- Entity record containing owner, status, registration block, expiration block, and last modification block

### check-entity-identifier-validity
Verifies whether an entity identifier is currently active and unexpired.

**Parameters:**
- `identifier-code`: Entity identifier to validate

**Returns:**
- Boolean indicating if entity is valid (ACTIVE status and not expired)

### fetch-principal-entity-collection
Retrieves all entity identifiers owned by a specific principal.

**Parameters:**
- `principal-address`: Principal to query

**Returns:**
- Total entity count and list of identifier codes

### fetch-registry-statistics
Retrieves global registry statistics and current contract state.

**Returns:**
- Total registered entities
- Primary administrator address
- Current block height

### fetch-administrator-information
Retrieves administrative access information for a specified principal.

**Parameters:**
- `principal-to-query`: Principal to check

**Returns:**
- Whether principal is primary owner
- Whether principal has admin access
- Authorization tier level

### validate-identifier-code-format
Validates identifier code format for external verification.

**Parameters:**
- `identifier-code`: Code to validate

**Returns:**
- Boolean indicating if format is correct (20 ASCII characters)

## Events

The contract emits events for all state-changing operations:

### entity-identifier-registered
Emitted when a new entity is registered.

**Fields:**
- `event-type`: "entity-identifier-registered"
- `identifier-code`: The registered identifier
- `owner-principal`: The designated owner
- `block-height`: Registration block height

### entity-ownership-transferred
Emitted when entity ownership changes.

**Fields:**
- `event-type`: "entity-ownership-transferred"
- `identifier-code`: The transferred identifier
- `previous-owner`: Previous owner principal
- `new-owner`: New owner principal
- `block-height`: Transfer block height

### lifecycle-status-updated
Emitted when entity status is updated.

**Fields:**
- `event-type`: "lifecycle-status-updated"
- `identifier-code`: The updated identifier
- `new-status`: New lifecycle status
- `block-height`: Update block height

### entity-expiration-extended
Emitted when entity expiration is extended.

**Fields:**
- `event-type`: "entity-expiration-extended"
- `identifier-code`: The extended identifier
- `new-expiration-block`: New expiration block height
- `block-height`: Extension block height

## Data Structures

### Entity Record
```clarity
{
  controlling-principal: principal,
  lifecycle-status: (string-ascii 12),
  registration-block-height: uint,
  expiration-block-height: uint,
  last-modification-block: uint
}
```

### Principal Collection
```clarity
{
  total-entity-count: uint,
  identifier-list: (list 50 (string-ascii 20))
}
```

### Administrator Record
```clarity
{
  access-enabled: bool,
  authorization-tier: (string-ascii 10)
}
```

## Usage Examples

### Registering a New Entity
```clarity
(contract-call? .lei-registry register-new-entity-identifier
  "12345678901234567890"
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
  u1000000
)
```

### Transferring Ownership
```clarity
(contract-call? .lei-registry transfer-entity-ownership
  "12345678901234567890"
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE
)
```

### Checking Entity Validity
```clarity
(contract-call? .lei-registry check-entity-identifier-validity
  "12345678901234567890"
)
```

### Querying Principal's Entities
```clarity
(contract-call? .lei-registry fetch-principal-entity-collection
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
)
```