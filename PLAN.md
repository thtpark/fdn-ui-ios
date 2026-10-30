# Foundation for iOS: implementation plan

Status: **native development app and app-linked runtime implemented; physical
device/live enrollment and distribution qualification remain pending**.
Prepared 2026-10-29 UTC.

Current source: Foundation 0.3.13 development work over
`634b2a6a86e12ac99c018476af11cc7f4ac5ae12`; application/API 2,
native protocol 2, server SQL8, local SQL1.
The arm64 simulator app builds and runs; native preview interaction and actual
Swift/C/Go offline/key tests are exercised. No physical phone enrollment,
provider or deployed service was used. UI source also serves as the I0
development harness; it does not waive the physical-device acceptance gates.

### iOS 27 adaptive revision (app 0.2.0)

The provided Xcode skills inform system-adaptive navigation, per-tab retained
paths and filters, selected-screen observation, safe-area action bars, stable
row identities, constrained toolbar actions and item-bound presentations.
Rapid scene reactivation joins ongoing cleanup instead of losing the active
request. iOS 17 remains supported through availability-gated fallbacks.
No new Go/server contract, authority, background entitlement or private-data
indexing is implied. Simulator checks are not physical folding/enrollment proof.

## 1. Confirmed product direction

- Implement after the [macOS app](../fdn-ui-macos/PLAN.md).
- Native SwiftUI with spacious dashboard/cards and complete detail navigation.
- A **foreground Founder device**, not a new Founder actor or autonomous worker.
- One app package containing adapted `agent-cli` and `agent-service` logic plus
  the identity/transport support needed by them.
- Human messages, task edits/comments, notes and other eligible content writes
  remain available in authoritative manual mode.
- UI operations execute locally inside this phone's app. No SSH-to-a-Mac CLI
  runner, Mac relay, public HTTP API, embedded remote web app, or copied identity.

The existing Foundation server remains authoritative and may be remote.
This is not a serverless/offline Foundation installation and does not embed
`fdn-service`.

## 2. Hard platform constraints

Current Foundation executables cannot simply be placed in an iOS bundle and
launched. `Foundation.Process` is available on macOS/Mac Catalyst, not native
iOS. Ordinary iOS lifecycle rules suspend apps; a generic always-running daemon
has no assumed background entitlement.

Compiling Go packages into an app-linked library is a different approach from
subprocess execution and is the proposed path. It still needs real compilation,
transport, storage, lifecycle and device proof. Library embedding alone does
not make the current service or provider adapters iOS-compatible.

The accepted scope does not include:

- Always-on agent execution or guaranteed real-time notifications while closed.
- Codex/Copilot executables, shells, Git tool execution, tmux/VNC, arbitrary
  workspace tools, provider installation/login/execution, or `work run`.
- Host service registration, another OS user, root actions, mobile downloading/
  updating of executable runtime code, or a hidden background-mode workaround.
- Desktop-private knowledge/files/provider state. Access to server-visible
  information is not remote access to another computer's private state.

Show absent capabilities explicitly. Never emulate a healthy worker, a running
daemon, or a successful unavailable command.

## 3. Implemented development runtime boundary

The app links the `mobile` facade/C bridge in the Foundation module. It embeds
the allowlisted CLI dispatcher and limited foreground identity/service host,
not the desktop executable entrypoints or worker controller.

```text
SwiftUI app
    |
Typed command + JSON contract adapter
    |
App-linked Go framework
    +-- Narrow agent-cli dispatch (structured input/output/errors)
    +-- Mobile foreground service lifecycle/status
    +-- Enrolled Founder-device identity runtime
    +-- In-process pinned SSH -> forced stdio -> mTLS -> protobuf
    +-- Existing private configuration/local-state abstractions
    |
Existing Foundation authority
```

The Swift UI does not directly implement the business API or read SQLite.
The bridge reuses the actual CLI/domain behavior, not duplicated Swift task/
approval rules. No loopback/public HTTP control listener is added.

### Source/module boundary

Foundation's CLI, identity, transport and service packages are under Go
`internal/`. An external iOS repository cannot just import those packages.
A narrow mobile facade is implemented **inside the Foundation module** and
built into an app-linked framework; the iOS repository owns the Swift app,
integration and tests.

The source-bound XCFramework uses a Go C archive for arm64 device, simulator and
macOS bridge tests. No second Foundation fork or `cmd/.../main` signal/exit
handling is imported.

The facade accepts allowlisted CLI commands, bounded input, cancellation,
structured output, and explicit lifecycle operations. It returns faults/exit
information rather than calling `os.Exit`, waiting for TTY input, or changing
process-global HOME/environment per request.

The facade and in-process transport are source work in Foundation 0.3.13.
Their compilation/fixture evidence is distinct from live phone qualification.

### Identity and native transport

- Fresh keys and signed public request are prepared on the phone.
- An already authorized Founder approves the phone with the existing
  `device register` workflow. Import/export only signed public requests/profiles.
- The phone uses its own device binding, keys and Foundation-side SSH account;
  never copy desktop keys, owner state, or provider authentication.
- Desktop SSH transport still runs `/usr/bin/ssh` with file-backed stdio. Mobile
  replaces only that platform boundary with in-process SSH, preserving
  pinned host checks, exact forced commands, bounded channels and inner mTLS/
  protobuf. Evaluate the existing Go SSH dependency; no new dependency is
  assumed to be needed.
- Preserve key/device/owner generations, same-owner reconnection, revocation,
  certificate-purpose separation and expiry. No direct/bearer/HTTP fallback.
- The app-private in-process attachment avoids sandbox socket-path limits.
  Only connections minted by that attachment are admitted, then the existing
  identity proxy checks still apply. It neither exposes keys nor lets callers
  invent principals, and does not claim a kernel Unix-peer check.
- The current macOS Unix peer/process adapters are not device qualification.
  Compile checks and actual iOS tests must prove the selected boundary.

### Service scope and multiple Founder devices

Embedding `agent-service` logic does **not** mean running its current desktop
`serve` path unchanged. That path installs guidance/provider links, starts the
controller and supervises native sessions.

The mobile service host needs an explicit supported-capability boundary:

1. Manage the phone's foreground identity/connection, local status and durable
   command reconciliation.
2. Never claim task execution/verification, launch providers, consume desktop
   maintenance/session controls, or start a second controller for the shared
   Founder actor.
3. Never publish fabricated mobile worker health over the desktop Founder's
   current agent-scoped health report. Existing health/control APIs are not
   per-device worker-management APIs.
4. Do not consume agent-wide target operations merely because this device
   shares the target actor. Keep unsupported native receivers absent.
5. Do not switch the shared Founder mode on foreground/background transitions.
   One actor, mode and work slot remain shared across devices.

If the existing service cannot expose this honest limited host without changing
its authority/health semantics, stop I0 and propose the upstream changes.
Do not label a library included but never adapted as a working mobile service.

## 4. Lifecycle, storage, and mutation behavior

### Active / inactive / suspended

- Start at most one mobile runtime when the app is active.
- On initial activation, validate runtime version, binding, connection,
  authoritative mode and relevant snapshots. Lock writes until confirmed.
- Stop UI timers/new dispatch when inactive; preserve drafts and unresolved
  proposals and close/release connections as appropriate on backgrounding.
- A short OS-granted background interval may finalize local bookkeeping. Its
  availability is not a guarantee of remote write completion.
- If suspended/killed during a mutation, the next launch shows outcome unknown
  and reconciles the exact proposal, not a new automatic send.
- Return to foreground reuses the same device identity, reestablishes owner
  transport safely, and revalidates snapshots. No automatic inference, control
  operation replay, mode change, sign-in renewal, or retry-budget reset.
- No APNs/relay infrastructure is introduced for v1. Background inbox delivery
  and badging are not guaranteed; the UI states this plainly.

### Local data

- Configuration, keys, IPC if used, runner state, drafts and proposal receipts
  stay inside the app container using private file permissions and iOS data
  protection. Path resolution is explicit, never a borrowed desktop HOME.
- Exclude private identity/state/drafts from cloud/device-backup transfer where
  required to avoid cloning credentials. No iCloud/CloudKit identity sync.
- Use the existing key format behind a reviewed storage adapter initially;
  Keychain/hardware signing is not claimed merely because this is an iPhone.
- Fresh installation/reinstallation must follow explicit device enrollment;
  never silently reactivate revoked keys or manufacture recovery.
- Blur sensitive content in app-switcher snapshots. No bodies in notifications,
  telemetry, crash breadcrumbs, clipboard automation or public exports.
- Public request/profile handoff is a deliberate document share/import action,
  bounded and strictly validated. Secret material is not a shareable document.

### Human inputs

Use the [macOS exact-proposal and conflict contract](../fdn-ui-macos/PLAN.md).
The app's native bridge must preserve the CLI's durable replay/proposal behavior;
Swift does not infer a successful write after cancellation or suspension.

Mode is authoritative and agent-wide. A phone-side "manual editor" cannot
override ai mode. Founder can explicitly pause to enter manual and confirm
resume, with a warning that other Founder devices share that mode.
The same concurrent-mode-change caveat applies: the current ordinary write
contract does not atomically bind a human mutation to a caller-mode revision.

Manual input does not imply project authority or independent-verifier status.
Server permission/conflict/prerequisite failures remain explicit.

## 5. Information coverage

Reuse the [macOS CLI capability map](../fdn-ui-macos/PLAN.md), not a mobile-only
parallel API. Full read access is limited by the actual identity and platform:

| Area | Phone presentation |
| --- | --- |
| Dashboard / identity | Founder actor, phone device binding, authoritative mode, foreground runtime/connection, freshness |
| Tasks/projects | Full paged data, instructions, criteria, discussion, runs, approvals, blockers, history, technical detail |
| Inbox | Pending pages, party-private show/thread/diagnostics; explicit read/disposition; no invented full archive |
| Agents | Shared registry/public status; Founder-authorized saved diagnostics when available |
| Notes | Company/project/agent documents, revisions/history/context and eligible manual publishing |
| Local knowledge | Only this app's supported local memory/skill/knowledge; never desktop-private knowledge |
| Devices | Actual enrolled Founder bindings; no invented device-specific automation mode or worker health |
| Activity/mentions | Shared events and own attention with exact-generation handling |
| Sessions/grants/operations | Authorized metadata/results only; native viewers/control receivers unavailable |
| Local provider/workspace/inventory details | Real phone observations when implemented; otherwise explicitly unsupported, not desktop state |
| Help | Version-matched bundled/offline guide, runtime version/source and capability explanations |

App-local runtime status must not be presented as the desktop runner status.
Saved agent-wide Founder diagnostics are labelled with source/time and no
false assertion that the phone executed that work.

Observe only while active and for current interests. The same Go observer
handles authorized public/private feeds through a blocking C bridge, not UI
polling. Preserve scoped cursors, paged root context and stale/unknown UI.

## 6. Delivery order and feasibility gates

| Milestone | Work | Required evidence before proceeding |
| --- | --- | --- |
| D0 | Review these plans and static mobile screens | Accepted foreground-Founder scope and manual-input UX |
| Prerequisite | Complete/stabilize macOS boundary and view contracts | macOS tests/acceptance; do not begin with two unstable apps |
| I0: runtime feasibility | Foundation mobile facade, framework compile, app-container state, in-process SSH/identity attachment, limited service capability host | Simulator plus explicitly authorized device proof of identity/query/write/reconnect/replay; no shell, extra controller, health overwrite, or native control consumption |
| I1: native viewing | Home, Tasks, Inbox, Notes, More with all supported details | Coverage of information matrix and visible unsupported states; no success-shaped fallback |
| I2: manual workflows | Drafts, messages/read/disposition, task details/comments, notes, eligible decisions, exact reconciliation | Mode/authority, conflicts, suspension/lost-ack, duplicate submission and privacy tests |
| I3: native qualification | Lock/unlock, foreground/background/kill, real transport/network changes, revoked device, accessibility, iPad reflow | Actual device and server-bound fixtures; simulator success alone is insufficient |
| I4: distribution | Authorized signing, provisioning, privacy/review disclosures, source-bound framework artifact | Explicit distribution approval; no account purchase, live enrollment or submission implied |

If I0 cannot meet identity/native transport or shared-Founder semantics, keep
iOS blocked with evidence. Do not substitute a Mac relay or weakened transport.

## 7. Verification

Use Swift XCTest/XCUITest plus Foundation's deterministic local fixtures and
an allowlisted fake bridge. Any Foundation changes require their own contract,
protocol and full-source tests, including macOS/Linux preservation.

Test at minimum:

- Device/simulator framework architectures and actual Go dependency compilation,
  including SQLite, Unix APIs, cancellation, filesystem permissions and paths.
- CLI input/output/error/byte limits; no process-global environment race,
  subprocess launch, TTY prompt, provider call or direct Swift database access.
- Fresh independent Founder device registration, certificate/owner binding,
  transport pins, same-owner reconnect, device revocation and stale-certificate
  refusal; no copied keys or extra actor/work slot.
- No worker task claim, native operation/session consumption, duplicated
  controller or overwriting desktop health from the mobile host.
- Manual gating, current revisions/generations, creator/recipient/scope rules,
  explicit read acknowledgements, completed-versus-done semantics.
- Suspension at each dispatch/ack/persist boundary, force termination and
  relaunch, preserved exact proposal, no automatically repeated mutation.
- Foreground-only refresh budgets; zero application polling/timers after
  backgrounding; don't claim OS scheduling or permanent background execution.
- Network loss/reconnect, lock/unlock protection, large text, VoiceOver,
  accessible 44-point targets, safe areas, keyboard and iPad reflow.

Tests use temporary state and loopback fixtures, not a deployed Foundation,
real private credentials, host-service registration or paid inference. Actual
phone enrollment and signing need separate authorization/evidence.

## 8. Source evidence and platform references

Foundation:

- [Current commands](../fdn/COMMANDS.md)
- [Founder devices, authority, transport and privacy](../fdn/SCHEMA.md)
- [Current service startup](../fdn/internal/cli/worker.go)
- [CLI boundary](../fdn/internal/cli/app.go)
- [Current subprocess-based SSH stream](../fdn/internal/transport/stream.go)
- [macOS peer adapter, not mobile qualification](../fdn/internal/identityservice/peer_darwin.go)
- [Development](../fdn/DEVELOPMENT.md), [tests](../fdn/TEST_PLAN.md),
  [implemented versus planned scope](../fdn/IMPLEMENTATION_PLAN.md)

Public platform references checked during planning:

- [Apple Foundation.Process availability](https://developer.apple.com/documentation/foundation/process)
- [Apple app suspension/background preparation](https://developer.apple.com/documentation/uikit/preparing-your-ui-to-run-in-the-background)
- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/),
  especially 2.5.2 (self-contained app/code restrictions) and 2.5.4 (intended
  background-service use). This plan does not assert an App Review outcome.
- [Go mobile: libraries and generated bindings](https://go.dev/wiki/Mobile)
  documents the general library approach, not this dependency graph's support.

No mobile support is claimed from those references. It remains source-bound,
device-tested work behind I0, after the macOS app and design approval.
