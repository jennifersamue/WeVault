# WeVault

WeVault is a Clarity smart contract that manages a delayed, multi-signer treasury flow for STX transfers. It supports signer configuration, transaction proposal/approval, a mandatory delay before execution, and cancellation during the delay window.

## Contract State

- Constants: `delay-blocks` (u144), `max-signers` (u20), states (`state-pending`, `state-canceled`, `state-executed`), and error codes.
- Data vars:
  - `admin` (optional principal)
  - `signer-count` (uint)
  - `required-sigs` (uint)
  - `next-tx-id` (uint)
- Maps:
  - `signers` (principal => bool)
  - `tx-approvals` ({ tx-id, signer } => bool)
  - `pending-tx` (tx-id => { target, amount, unlock-height, proposer, approvals, state })

## Public Functions

- `bootstrap`: Initializes `admin` to the caller if not set.
- `transfer-admin`: Changes admin to a new principal (admin only).
- `add-signer`: Adds a signer (admin only), enforcing `max-signers`.
- `remove-signer`: Removes a signer (admin only), ensuring `required-sigs` is still satisfiable.
- `set-required-sigs`: Sets the approval threshold (admin only).
- `initiate-tx`: Creates a pending transfer and records the proposer�s approval (signer only).
- `approve-tx`: Adds a signer�s approval to a pending transaction.
- `revoke-approval`: Removes a signer�s approval from a pending transaction.
- `cancel-tx`: Cancels a pending transaction before it unlocks (admin or signer).
- `finalize-tx`: Executes a pending transaction after the delay and required approvals; performs `stx-transfer?` as the contract.

## Events

The contract emits `print` events for key actions:
- `tx-initiated`, `tx-approved`, `tx-approval-revoked`, `tx-canceled`, `tx-executed`.

## Behavior Notes

- Transfers are delayed by `delay-blocks` and require at least `required-sigs` approvals.
- Only signers can propose, approve, revoke, and finalize transactions.
- Only pending transactions can be approved, canceled, or executed.
