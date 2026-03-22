# Subsoil

A Clarity smart contract deployed on the Stacks blockchain that functions as an on-chain registry for mining rights and extraction permits. Subsoil records land parcel ownership boundaries using grid coordinates, enforces royalty obligations tied to extracted mineral quantities, and tracks environmental compliance through inspector-submitted audits and bonded escrow.

---

## Table of Contents

- [Features](#features)
- [Architecture Overview](#architecture-overview)
- [Constants and Configuration](#constants-and-configuration)
- [Error Codes](#error-codes)
- [Contract Functions](#contract-functions)
  - [Admin Functions](#admin-functions)
  - [Parcel Registration and Trading](#parcel-registration-and-trading)
  - [Permit Management](#permit-management)
  - [Permit Transfers](#permit-transfers)
  - [Extraction Reporting](#extraction-reporting)
  - [Royalty Payments](#royalty-payments)
  - [Environmental Compliance](#environmental-compliance)
  - [Environmental Bond Management](#environmental-bond-management)
  - [Read-Only Functions](#read-only-functions)
- [Data Structures](#data-structures)
- [Installation](#installation)
- [Testing](#testing)
- [Deployment](#deployment)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Features

- **Land parcel registry** — register parcels with integer grid-coordinate boundaries, area in hectares, and region metadata
- **Extraction permit lifecycle** — issue, suspend, reinstate, revoke, and complete permits with full status tracking
- **Multi-mineral royalty engine** — built-in default royalty rates for nine mineral types (gold, silver, copper, iron, coal, lithium, uranium, diamond, and other); custom rates supported at issuance
- **Extraction reporting** — permittees submit period-based extraction reports; regulators verify them on-chain
- **Automated royalty accounting** — outstanding royalty balances computed per permit; STX payments flow into a contract treasury
- **Environmental compliance audits** — regulators score inspections 0–100; scores below 60 count as violations; three cumulative violations trigger automatic permit suspension
- **Environmental bond escrow** — permittees deposit a minimum STX bond at permit issuance; released on clean completion or forfeited to treasury on revocation
- **Two-step permit transfers** — current holder initiates a transfer; recipient has approximately 24 hours (144 blocks) to accept
- **Parcel marketplace** — owners list parcels at fixed STX prices; buyers purchase directly with payment routed to the seller
- **Regulator registry** — contract owner registers and deactivates inspectors; all regulatory actions are gated to active regulators
- **Registry pause switch** — contract owner can halt all write operations in an emergency
- **Treasury management** — contract owner withdraws accumulated royalty and forfeited bond funds to any recipient address

---

## Architecture Overview

```
Contract Owner
    |
    +-- registers/deactivates Regulators
    |
Regulators
    |
    +-- issue Permits (parcel -> permittee + env bond deposit)
    +-- suspend / reinstate / revoke Permits
    +-- submit Compliance Checks (scored 0-100)
    +-- verify Extraction Reports
    +-- release or forfeit Environmental Bonds
    |
Permittees
    |
    +-- submit Extraction Reports
    +-- pay Royalties (STX -> contract treasury)
    +-- initiate / cancel Permit Transfers
    +-- complete expired Permits (if royalties settled)
    |
Parcel Owners
    |
    +-- register Parcels
    +-- transfer / list / sell Parcels
```

---

## Constants and Configuration

### Permit Status Codes

| Constant         | Value | Meaning                                   |
|------------------|-------|-------------------------------------------|
| STATUS-PENDING   | 0     | Awaiting processing (reserved)            |
| STATUS-ACTIVE    | 1     | Permit is valid and operational           |
| STATUS-SUSPENDED | 2     | Operations halted pending investigation   |
| STATUS-REVOKED   | 3     | Permanently cancelled                     |
| STATUS-EXPIRED   | 4     | Past expiry date                          |
| STATUS-COMPLETED | 5     | Expired and all obligations settled       |

### Mineral Types and Default Royalty Rates

| Mineral  | Code | Default Rate |
|----------|------|--------------|
| Gold     | 1    | 8.00 %       |
| Silver   | 2    | 6.00 %       |
| Copper   | 3    | 4.00 %       |
| Iron     | 4    | 3.00 %       |
| Coal     | 5    | 3.50 %       |
| Lithium  | 6    | 5.00 %       |
| Uranium  | 7    | 12.00 %      |
| Diamond  | 8    | 15.00 %      |
| Other    | 99   | 5.00 %       |

Rates are expressed as basis points out of 10,000. A custom rate may be supplied when issuing a permit; pass `u0` to use the mineral default.

### Operational Limits

| Parameter                  | Value                                  |
|----------------------------|----------------------------------------|
| Minimum permit duration    | 1,440 blocks (~10 days)                |
| Maximum permit duration    | 262,800 blocks (~5 years)              |
| Minimum environmental bond | 1,000,000,000 uSTX (1,000 STX)        |
| Maximum royalty rate       | 5,000 bps (50 %)                       |
| Compliance check interval  | 4,320 blocks (~30 days at 10 min/block)|
| Default inspector fee      | 10,000,000 uSTX (10 STX)              |
| Transfer acceptance window | 144 blocks (~24 hours)                 |

---

## Error Codes

| Code | Constant                  | Trigger condition                                          |
|------|---------------------------|------------------------------------------------------------|
| 100  | ERR-NOT-AUTHORIZED        | Caller lacks the required role                             |
| 101  | ERR-PERMIT-NOT-FOUND      | No permit exists with the given ID                         |
| 102  | ERR-PERMIT-ALREADY-EXISTS | A permit is already active on the parcel                   |
| 103  | ERR-PARCEL-NOT-FOUND      | No parcel exists with the given ID                         |
| 104  | ERR-PARCEL-ALREADY-EXISTS | Reserved                                                   |
| 105  | ERR-INVALID-PARAMS        | One or more input values failed validation                 |
| 106  | ERR-PERMIT-EXPIRED        | Permit has passed its expiry block                         |
| 107  | ERR-PERMIT-SUSPENDED      | Permit is currently suspended                              |
| 108  | ERR-PERMIT-REVOKED        | Permit has been permanently revoked                        |
| 109  | ERR-ROYALTY-UNPAID        | Outstanding royalties must be cleared first                |
| 110  | ERR-COMPLIANCE-VIOLATION  | Bond release blocked by outstanding violations             |
| 111  | ERR-TRANSFER-NOT-ALLOWED  | Parcel or permit is not eligible for transfer              |
| 112  | ERR-ALREADY-REGISTERED    | Principal is already registered as a regulator             |
| 113  | ERR-NOT-REGISTERED        | Principal is not registered as a regulator                 |
| 114  | ERR-INSUFFICIENT-FUNDS    | Treasury balance too low for the withdrawal                |
| 115  | ERR-PARCEL-OVERLAPS       | Reserved for boundary overlap checks                       |
| 116  | ERR-PERMIT-ACTIVE         | Action not allowed while an active permit exists           |
| 117  | ERR-BOND-INSUFFICIENT     | Environmental bond is below the minimum required           |

---

## Contract Functions

### Admin Functions

#### `register-regulator`

```clarity
(register-regulator (regulator principal) (name (string-ascii 64)))
```

Grants regulator status to a principal. Only the contract owner may call this function. The name must be a non-empty string and the principal must not already be registered.

**Parameters**

| Name       | Type                  | Description                        |
|------------|-----------------------|------------------------------------|
| regulator  | principal             | Address to receive regulator role  |
| name       | string-ascii (64)     | Display name for the regulator     |

**Returns** `(ok true)` on success.

---

#### `deactivate-regulator`

```clarity
(deactivate-regulator (regulator principal))
```

Revokes an active regulator's ability to perform regulatory actions. Only the contract owner may call this function.

**Parameters**

| Name      | Type      | Description                   |
|-----------|-----------|-------------------------------|
| regulator | principal | Address of the regulator      |

**Returns** `(ok true)` on success.

---

#### `set-registry-paused`

```clarity
(set-registry-paused (paused bool))
```

Pauses or unpauses the entire registry. When paused, all state-changing operations that check the pause flag will fail with `ERR-NOT-AUTHORIZED`. Only the contract owner may call this function.

**Parameters**

| Name   | Type | Description              |
|--------|------|--------------------------|
| paused | bool | `true` to pause, `false` to resume |

**Returns** `(ok true)` on success.

---

#### `set-inspector-fee`

```clarity
(set-inspector-fee (fee uint))
```

Updates the on-chain inspector fee variable. The fee is informational and not automatically charged by the contract. Only the contract owner may call this function.

**Parameters**

| Name | Type | Description              |
|------|------|--------------------------|
| fee  | uint | New fee amount in uSTX   |

**Returns** `(ok true)` on success.

---

#### `withdraw-treasury`

```clarity
(withdraw-treasury (amount uint) (recipient principal))
```

Transfers accumulated royalty and forfeited bond funds held in the contract treasury to any principal. Only the contract owner may call this function.

**Parameters**

| Name      | Type      | Description                         |
|-----------|-----------|-------------------------------------|
| amount    | uint      | Amount in uSTX to withdraw          |
| recipient | principal | Destination address for the funds   |

**Returns** `(ok true)` on a successful STX transfer.

---

### Parcel Registration and Trading

#### `register-parcel`

```clarity
(register-parcel
  (grid-x-min int) (grid-y-min int)
  (grid-x-max int) (grid-y-max int)
  (area-hectares uint)
  (region (string-ascii 64))
  (description (string-ascii 256)))
```

Registers a new land parcel owned by the caller using integer grid coordinates. The minimum coordinate must be strictly less than the maximum for each axis. Area must be greater than zero and region must be non-empty.

**Parameters**

| Name          | Type              | Description                                          |
|---------------|-------------------|------------------------------------------------------|
| grid-x-min    | int               | Western boundary in grid units                       |
| grid-y-min    | int               | Southern boundary in grid units                      |
| grid-x-max    | int               | Eastern boundary in grid units                       |
| grid-y-max    | int               | Northern boundary in grid units                      |
| area-hectares | uint              | Parcel surface area in hectares                      |
| region        | string-ascii (64) | Administrative or geographic region identifier       |
| description   | string-ascii (256)| Free-text description of the parcel                  |

**Returns** `(ok parcel-id)` where `parcel-id` is the auto-incremented identifier.

---

#### `transfer-parcel`

```clarity
(transfer-parcel (parcel-id uint) (new-owner principal))
```

Directly transfers parcel ownership to another principal (gift or settlement of an off-chain transaction). The caller must be the current owner and the parcel must not have an active permit.

**Parameters**

| Name      | Type      | Description                       |
|-----------|-----------|-----------------------------------|
| parcel-id | uint      | ID of the parcel to transfer      |
| new-owner | principal | Address of the new owner          |

**Returns** `(ok true)` on success.

---

#### `list-parcel-for-sale`

```clarity
(list-parcel-for-sale (parcel-id uint) (price uint))
```

Lists a parcel on the built-in marketplace at a fixed STX price. The parcel must not have an active permit.

**Parameters**

| Name      | Type | Description                            |
|-----------|------|----------------------------------------|
| parcel-id | uint | ID of the parcel to list               |
| price     | uint | Asking price in uSTX (must be > 0)     |

**Returns** `(ok true)` on success.

---

#### `cancel-parcel-listing`

```clarity
(cancel-parcel-listing (parcel-id uint))
```

Removes a parcel from the marketplace. Only the parcel owner may call this function.

**Parameters**

| Name      | Type | Description                  |
|-----------|------|------------------------------|
| parcel-id | uint | ID of the parcel to delist   |

**Returns** `(ok true)` on success.

---

#### `purchase-parcel`

```clarity
(purchase-parcel (parcel-id uint))
```

Purchases a listed parcel by transferring the exact listed price in STX from the caller to the seller. Ownership is updated atomically in the same transaction.

**Parameters**

| Name      | Type | Description              |
|-----------|------|--------------------------|
| parcel-id | uint | ID of the parcel to buy  |

**Returns** `(ok true)` on success.

---

### Permit Management

#### `issue-permit`

```clarity
(issue-permit
  (parcel-id uint)
  (permittee principal)
  (mineral-type uint)
  (duration-blocks uint)
  (custom-royalty-bps uint)
  (env-bond uint)
  (notes (string-ascii 256)))
```

Issues an extraction permit for a parcel. Only active regulators may call this function. The permittee must have sufficient STX to cover the environmental bond, which is transferred into the contract as escrow at the time of issuance. The parcel must not already have an active permit. Pass `custom-royalty-bps` as `u0` to apply the mineral-type default.

**Parameters**

| Name               | Type               | Description                                                    |
|--------------------|--------------------|----------------------------------------------------------------|
| parcel-id          | uint               | ID of the parcel to permit                                     |
| permittee          | principal          | Address that will hold and operate under the permit            |
| mineral-type       | uint               | Mineral type code (1–8 or 99)                                  |
| duration-blocks    | uint               | Permit validity period in Stacks blocks                        |
| custom-royalty-bps | uint               | Custom royalty rate in basis points; `u0` uses the default     |
| env-bond           | uint               | Environmental bond amount in uSTX (minimum 1,000,000,000)      |
| notes              | string-ascii (256) | Free-text notes attached to the permit record                  |

**Returns** `(ok permit-id)` where `permit-id` is the auto-incremented identifier.

---

#### `suspend-permit`

```clarity
(suspend-permit (permit-id uint) (reason (string-ascii 256)))
```

Suspends an active permit. Operations under a suspended permit are blocked. Only active regulators or the contract owner may call this function.

**Parameters**

| Name      | Type               | Description                                     |
|-----------|--------------------|-------------------------------------------------|
| permit-id | uint               | ID of the permit to suspend                     |
| reason    | string-ascii (256) | Mandatory explanation for the suspension        |

**Returns** `(ok true)` on success.

---

#### `reinstate-permit`

```clarity
(reinstate-permit (permit-id uint))
```

Reinstates a suspended permit to active status. The permit must not have expired. Only active regulators or the contract owner may call this function.

**Parameters**

| Name      | Type | Description                  |
|-----------|------|------------------------------|
| permit-id | uint | ID of the permit to reinstate|

**Returns** `(ok true)` on success.

---

#### `revoke-permit`

```clarity
(revoke-permit (permit-id uint))
```

Permanently revokes a permit and frees the associated parcel for future permitting. Only active regulators or the contract owner may call this function. A revoked permit cannot be reinstated.

**Parameters**

| Name      | Type | Description               |
|-----------|------|---------------------------|
| permit-id | uint | ID of the permit to revoke|

**Returns** `(ok true)` on success.

---

#### `complete-permit`

```clarity
(complete-permit (permit-id uint))
```

Marks an expired permit as completed. The permit must have reached or passed its expiry block and all outstanding royalties must be paid. May be called by the permittee, any active regulator, or the contract owner.

**Parameters**

| Name      | Type | Description                  |
|-----------|------|------------------------------|
| permit-id | uint | ID of the permit to complete |

**Returns** `(ok true)` on success.

---

### Permit Transfers

#### `initiate-permit-transfer`

```clarity
(initiate-permit-transfer (permit-id uint) (new-holder principal))
```

Opens a two-step transfer of a permit to another principal. The current permittee must have no outstanding royalties. The recipient has approximately 144 blocks (~24 hours) to accept before the pending transfer expires.

**Parameters**

| Name       | Type      | Description                              |
|------------|-----------|------------------------------------------|
| permit-id  | uint      | ID of the permit to transfer             |
| new-holder | principal | Address that will receive the permit     |

**Returns** `(ok true)` on success.

---

#### `accept-permit-transfer`

```clarity
(accept-permit-transfer (permit-id uint))
```

Accepts a pending permit transfer. Must be called by the designated recipient before the transfer window expires.

**Parameters**

| Name      | Type | Description                                |
|-----------|------|--------------------------------------------|
| permit-id | uint | ID of the permit being transferred         |

**Returns** `(ok true)` on success.

---

#### `cancel-permit-transfer`

```clarity
(cancel-permit-transfer (permit-id uint))
```

Cancels a pending permit transfer. May be called by the initiating permittee or the contract owner.

**Parameters**

| Name      | Type | Description                                |
|-----------|------|--------------------------------------------|
| permit-id | uint | ID of the permit whose transfer to cancel  |

**Returns** `(ok true)` on success.

---

### Extraction Reporting

#### `submit-extraction-report`

```clarity
(submit-extraction-report
  (permit-id uint)
  (period-start uint)
  (period-end uint)
  (quantity-kg uint))
```

Submits an extraction report for a billing period. Only the current permittee may call this function. The royalty due for the reported quantity is calculated automatically using the permit's royalty rate and accumulated into the permit's outstanding balance.

**Parameters**

| Name         | Type | Description                                      |
|--------------|------|--------------------------------------------------|
| permit-id    | uint | ID of the permit                                 |
| period-start | uint | Start block height of the reporting period       |
| period-end   | uint | End block height of the reporting period         |
| quantity-kg  | uint | Kilograms extracted during the period (must > 0) |

**Returns** `(ok report-index)` where `report-index` is the zero-based index of the new report.

---

#### `verify-extraction-report`

```clarity
(verify-extraction-report (permit-id uint) (report-index uint))
```

Marks a specific extraction report as verified. Only active regulators may call this function. Each report can be verified only once.

**Parameters**

| Name         | Type | Description                              |
|--------------|------|------------------------------------------|
| permit-id    | uint | ID of the permit                         |
| report-index | uint | Zero-based index of the report to verify |

**Returns** `(ok true)` on success.

---

### Royalty Payments

#### `pay-royalties`

```clarity
(pay-royalties (permit-id uint) (amount uint))
```

Pays outstanding royalties for a permit. STX is transferred from the caller into the contract treasury. If the supplied amount exceeds the outstanding balance, only the outstanding amount is charged. May be called by the permittee or the contract owner.

**Parameters**

| Name      | Type | Description                                          |
|-----------|------|------------------------------------------------------|
| permit-id | uint | ID of the permit for which royalties are being paid  |
| amount    | uint | Amount in uSTX to pay (capped at outstanding balance)|

**Returns** `(ok amount-paid)` where `amount-paid` is the actual STX deducted.

---

### Environmental Compliance

#### `submit-compliance-check`

```clarity
(submit-compliance-check
  (permit-id uint)
  (score uint)
  (findings (string-ascii 512))
  (remediation-blocks uint))
```

Records an environmental compliance inspection. Only active regulators may call this function. A score of 60 or higher is a passing result. A failing score increments the permit's violation counter. When the cumulative violation count reaches three, the permit is automatically suspended with a system-generated reason.

**Parameters**

| Name                | Type               | Description                                                  |
|---------------------|--------------------|--------------------------------------------------------------|
| permit-id           | uint               | ID of the permit being inspected                             |
| score               | uint               | Compliance score, 0 to 100                                   |
| findings            | string-ascii (512) | Detailed inspection findings                                 |
| remediation-blocks  | uint               | Number of blocks allowed for remediation if the check failed |

**Returns** `(ok check-index)` where `check-index` is the zero-based index of the new record.

---

#### `mark-remediated`

```clarity
(mark-remediated (permit-id uint) (check-index uint))
```

Marks a previously failing compliance finding as remediated. Only active regulators may call this function.

**Parameters**

| Name        | Type | Description                                           |
|-------------|------|-------------------------------------------------------|
| permit-id   | uint | ID of the permit                                      |
| check-index | uint | Zero-based index of the compliance record to mark     |

**Returns** `(ok true)` on success.

---

### Environmental Bond Management

#### `release-env-bond`

```clarity
(release-env-bond (permit-id uint))
```

Returns the full environmental bond to the original depositor after a clean permit completion. Requires the permit to be in `STATUS-COMPLETED` state, all royalties paid, and zero cumulative violations. Only active regulators or the contract owner may call this function.

**Parameters**

| Name      | Type | Description                               |
|-----------|------|-------------------------------------------|
| permit-id | uint | ID of the permit whose bond to release    |

**Returns** `(ok bond-amount)` where `bond-amount` is the uSTX returned.

---

#### `forfeit-env-bond`

```clarity
(forfeit-env-bond (permit-id uint))
```

Forfeits the environmental bond to the contract treasury after a permit is revoked. The bond must not have been previously released or forfeited. Only active regulators or the contract owner may call this function.

**Parameters**

| Name      | Type | Description                                |
|-----------|------|--------------------------------------------|
| permit-id | uint | ID of the permit whose bond to forfeit     |

**Returns** `(ok bond-amount)` where `bond-amount` is the uSTX added to treasury.

---

### Read-Only Functions

| Function                     | Parameters                               | Returns                                                                    |
|------------------------------|------------------------------------------|----------------------------------------------------------------------------|
| `get-parcel`                 | `parcel-id uint`                         | Optional parcel record                                                     |
| `get-permit`                 | `permit-id uint`                         | Optional permit record                                                     |
| `get-permit-for-parcel`      | `parcel-id uint`                         | Optional permit record linked to the parcel                                |
| `get-regulator`              | `addr principal`                         | Optional regulator record                                                  |
| `get-env-bond`               | `permit-id uint`                         | Optional environmental bond record                                         |
| `get-extraction-report`      | `permit-id uint`, `report-index uint`    | Optional extraction report record                                          |
| `get-extraction-report-count`| `permit-id uint`                         | `{ count: uint }` — total reports for the permit                           |
| `get-compliance-record`      | `permit-id uint`, `check-index uint`     | Optional compliance inspection record                                      |
| `get-compliance-check-count` | `permit-id uint`                         | `{ count: uint }` — total compliance checks for the permit                 |
| `get-royalty-payment`        | `permit-id uint`, `payment-index uint`   | Optional royalty payment record                                            |
| `get-royalty-payment-count`  | `permit-id uint`                         | `{ count: uint }` — total royalty payments for the permit                  |
| `get-outstanding-royalties`  | `permit-id uint`                         | `(ok uint)` — unpaid royalty balance in uSTX                               |
| `get-permit-status`          | `permit-id uint`                         | `(ok uint)` — effective status code, reflecting expiry even if stored as ACTIVE |
| `get-pending-transfer`       | `permit-id uint`                         | Optional pending transfer record                                           |
| `get-owner-parcel-count`     | `owner principal`                        | `{ count: uint }` — number of parcels registered by the owner              |
| `get-permittee-permit-count` | `permittee principal`                    | `{ count: uint }` — number of permits held by the permittee                |
| `get-registry-stats`         | none                                     | Aggregate registry statistics including totals, treasury balance, and current block |
| `is-permit-compliant`        | `permit-id uint`                         | `(ok bool)` — true when permit is active, score >= 60, < 3 violations, and checked within interval |
| `get-royalty-rate-for-mineral`| `mineral-type uint`                     | `(ok uint)` — default royalty rate in basis points for the given mineral   |
| `estimate-royalty`           | `quantity-kg uint`, `mineral-type uint`  | `(ok uint)` — estimated royalty in uSTX for the given quantity and mineral |

---

## Data Structures

### Parcel

```clarity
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
```

### Permit

```clarity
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
  compliance-score:      uint,
  violations:            uint,
  suspended-at:          uint,
  suspension-reason:     (string-ascii 256),
  notes:                 (string-ascii 256)
}
```

### Compliance Record

```clarity
{
  inspector:      principal,
  check-date:     uint,
  score:          uint,
  passed:         bool,
  findings:       (string-ascii 512),
  remediation-by: uint,
  remediated:     bool
}
```

### Extraction Report

```clarity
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
```

### Environmental Bond

```clarity
{
  depositor:    principal,
  amount:       uint,
  deposited-at: uint,
  released:     bool,
  forfeited:    bool
}
```

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0.0 or later
- [Node.js](https://nodejs.org/) v18 or later (for integration tests)
- [Stacks CLI](https://github.com/hirosystems/stacks.js) (optional, for manual deployments)

### Clone and Initialize

```bash
git clone https://github.com/your-org/subsoil.git
cd subsoil
clarinet check
```

### Project Structure

```
subsoil/
├── contracts/
│   └── subsoil.clar          # Main contract
├── tests/
│   └── subsoil.test.ts       # Clarinet test suite
├── Clarinet.toml             # Project configuration
└── README.md
```

### Clarinet.toml Configuration

```toml
[project]
name = "subsoil"
authors = []
telemetry = false
cache_location = "./.clarinet"

[contracts.subsoil]
path = "contracts/subsoil.clar"
clarity_version = 3
epoch = "3.0"
```

---

## Testing

Run the full test suite using the Clarinet console or test runner:

```bash
# Check contract syntax and type correctness
clarinet check

# Run all unit tests
clarinet test

# Run tests with verbose output
clarinet test --reporter verbose

# Open the interactive REPL with the contract loaded
clarinet console
```

### Example REPL Session

```clarity
;; Register a regulator
(contract-call? .subsoil register-regulator 'ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG "Inspector General")

;; Register a land parcel
(contract-call? .subsoil register-parcel 0 0 100 100 u500 "Northern Basin" "Exploratory zone A")

;; Query registry statistics
(contract-call? .subsoil get-registry-stats)

;; Estimate royalty for 1000 kg of gold
(contract-call? .subsoil estimate-royalty u1000 u1)
```

---

## Deployment

### Testnet Deployment

1. Configure your deployer wallet in `~/.stacks-cli/config.json` or via environment variables.

2. Deploy to the Stacks testnet using Clarinet:

   ```bash
   clarinet deployments generate --testnet
   clarinet deployments apply -p deployments/testnet.plan.yaml
   ```

3. Verify the deployment by querying registry stats:

   ```bash
   curl https://api.testnet.hiro.so/v2/contracts/call-read/<deployer-address>/subsoil/get-registry-stats \
     -X POST \
     -H "Content-Type: application/json" \
     -d '{"sender": "<deployer-address>", "arguments": []}'
   ```

### Mainnet Deployment

1. Review and audit all contract constants, especially `MIN-ENV-BOND` and royalty defaults, to align with regulatory requirements.

2. Generate and inspect the mainnet deployment plan:

   ```bash
   clarinet deployments generate --mainnet
   ```

3. Apply the deployment plan after review:

   ```bash
   clarinet deployments apply -p deployments/mainnet.plan.yaml
   ```

4. After deployment, register the first regulator using the deployer key:

   ```bash
   stx call <contract-address>.subsoil register-regulator \
     --arg <regulator-address> \
     --arg "Primary Regulator"
   ```

### Post-Deployment Checklist

- [ ] Contract owner address confirmed and keys secured
- [ ] At least one regulator registered and verified
- [ ] Inspector fee set to the appropriate value via `set-inspector-fee`
- [ ] Registry tested with a pilot parcel registration and permit issuance on testnet
- [ ] Treasury withdrawal address documented and access controlled
- [ ] Emergency pause procedure (`set-registry-paused`) documented and tested

---

## Security Considerations

**Role separation** — Three privilege levels exist: contract owner (admin), regulators (operational authority), and permittees/parcel owners (end users). No single user type can perform all actions.

**Royalty gating** — Permit transfers and bond releases both require a zero outstanding royalty balance, preventing parties from escaping financial obligations.

**Automatic suspension** — Three failing compliance inspections suspend a permit without requiring manual intervention, reducing the risk of enforcement delays.

**Bond forfeiture** — Environmental bonds are held in escrow within the contract and forfeited to the treasury on revocation, creating a financial disincentive for permit violations.

**Transfer window** — The two-step permit transfer with a 144-block acceptance window prevents unauthorized transfers while giving recipients adequate time to respond.

**Pause mechanism** — The contract owner can halt all write operations immediately in the event of a discovered vulnerability or regulatory halt.

**Price oracle note** — The royalty calculation in this contract uses a simplified 1 uSTX per kilogram valuation. Production deployments should integrate an external price oracle to supply accurate market values per kilogram for each mineral type, or adjust the `calculate-royalty` function to accept a market price parameter.

---

## License

This project is released under the MIT License. See `LICENSE` for the full text.