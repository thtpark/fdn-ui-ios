# Foundation for iOS

A native SwiftUI **foreground Founder-device app**, development version 0.3.15.
The app and source-bound embedded Go runtime build for arm64 iOS devices and
simulators. This is not a production or physical-device qualification claim.

## Realtime Messages

The **Messages** tab replaces **Inbox** with realtime room-based collaboration:
1:1 agent rooms, multi-agent group rooms, dedicated project chat rooms,
photo/video and file sharing (`PhotosPicker` and `fileImporter`) with inline
media playback, reply-to message quotes, `@mention` targeting, and per-member
read receipts.

## Founder AI chat and command confirmation

The primary **Chat** tab (and **More -> AI Chat**) adds direct Founder AI chat on
iPhone and iPad, consistent with macOS. Founder can configure a Google Gemini
(`GEMINI_API_KEY`, matching Antigravity CLI), OpenAI, Anthropic, or
HTTPS-compatible API key stored exclusively in the device's Keychain
(`AfterFirstUnlockThisDeviceOnly`), verify Gemini keys and live model catalogs
(including Gemini 4 Carbon/Neon/Argon/Hydrogen), inspect Foundation records,
navigate screens, filter tasks, open prefilled editors, and execute `agent-cli`
and typed mutations. Non-destructive commands run automatically; destructive
actions (`runtimeReset`, `nativeRestart`, `fileDelete`, revoking devices/grants,
cancelling/archiving tasks, clearing shared notes) pause and require explicit
in-app confirmation (`Allow & Run` / `Deny`).

## Local Qwen 3.8 27B models and Founder initialization

Compatible Foundation 0.3.57 source adds support for managed on-device `local`
model catalogs (`Qwen 3.8 27B`) in computer-bound provider/model pickers and
preferences, plus **Initialize local model...** in Agent details and **Agent
diagnostics**. Founder can select quantized weights (`auto`, `q8_0`, `q4_K_M`)
or unquantized `bf16` to fit available VRAM/memory, optionally apply the
verified local model as the target's preferred default, and inspect the 60-minute
`local-model-init` `AgentOperation` result (runtime version, memory source,
detected GPUs, catalog publication, and preference status) directly from the
phone.

## Per-agent diagnostics and Founder recovery

More and each Agent detail offer **Agent diagnostics** for a selected agent.
Full safe health, component problems, provider observations, reasons/next actions
and separate liveness/progress/deadline/server clocks replace generic record
counts. Private saved snapshots stay readable offline for their original
connection/identity/device/key generation; missing/stale data is never healthy.
Back retains the originating agent/navigation stack.

Founder-only fresh inspection, exact proven closed-session recovery, runtime
reset and independently supervised native restart use the shared durable proposal/
result flow. Recovery/reset/restart require explicit reasoned confirmation.
Controls need live foreground Founder authority, even though the diagnostic
view remains readable offline; ordinary publishing retains its manual-mode gate.
Queued/checking/expired outcomes never imply recovery. Unknown submissions
replay only their original operation and input, without another native effect.

The new in-memory controls and native restart need compatible Foundation
**0.3.41** source. Native restart additionally needs administrator-provisioned
Foundation root receiver routes and target restart policy; no SSH keys, paths
or shell commands enter the phone request. Keys, sign-in, journals, history,
budgets and fences remain, and only unchanged verified prior mode can be
restored. Policy provisioning/deployment and physical-device qualification
remain separately authorized; this source change does not restart Agent1.

## Task workspace

Tasks shares its Board/List controls, compact issue rows, project/assignee/status
toolbar and locally saved named filters with macOS. Backlog, Awaiting Verification
and Done are distinct lanes; cancelled/won't-do outcomes are separate. Task titles
identify issues; raw IDs stay in technical details. Updated times are shown when
supplied, never invented.
Search, ordering and counts describe loaded records; cursor paging is retained.

Full descriptions and acceptance criteria sit beside a metadata/action inspector
when space permits. Phones and accessibility layouts use a collapsible inspector.
Activity merges dated comments, worklogs and runs with source filters, attachments
and reply context. A compact toolbar menu reaches activity above long content;
eligible writing actions stay in the bottom safe area. Revisions, generations
and raw JSON are collapsed disclosures. Existing manual/independent verification
rules are unchanged, and the board never performs a status mutation.
This presentation uses existing CLI reads and needs no backend schema upgrade.

## Named entity links

`@ID` and `@{ID}` display the entity's actual name as an internal link; legacy bare
IDs in prose also render correctly. Messages/comments/worklogs use their first
nonempty Markdown block as a title; runs use their summary or kind/attempt.
Names and content come only from the connected identity's authorized reads.
Code, structured IDs and technical JSON remain literal.

Strict `foundation://entity/ID` routes open tasks/agents/projects or exact record
pages for messages, comments, runs, notes, files, devices, approvals and publication
versions, including records absent from loaded pages. Links push onto the current
navigation stack so Back preserves the originating screen. Name lookups never
acknowledge messages; displaying a message retains the existing receipt rules.
Missing/denied records are explicit, not guessed names or silent empty pages.

The shared parser/rendering and embedded `run` read require compatible Foundation
**0.3.36 development source** and server/identity proxies. No schema migration,
provider execution, native upgrade, signing or deployment is implied.

## Preferred models and private message recipients

Compatible Foundation 0.3.42 source adds authenticated computer-scoped provider/
model pickers, self-managed defaults and **Ask agent to choose a model** in Agent
details. Only fresh provider-reported authenticated models are choices; unverified
credentials, signed-out providers and stale catalogs stay explicitly unavailable.
Selections bind the actual computer/key generation, not another device's login.
The ordinary private model-choice request grants no approval or inference bypass.
Founder or self may change preferred defaults; task pins and running calls stay
unchanged. Antigravity is a standalone CLI provider, not a phone controller or
IDE automation.

The
shared editor/policy/proposal implementation preserves independent preference
revisions and exact replay. Missing models/catalogs delegate session selection
to the same provider; defaults do not change mode or running sessions.

The phone excludes its own actor from message recipients, rejects self-targeted
restored drafts, and hides replies on historical self-threads without deleting
history. Shared Adhoc tasks receive safe meaningful scope/results and automatic
lifecycle worklogs from the desktop controller/server, not a phone controller.
These source features require a compatible server/proxy/embedded runtime and
do not imply a deployed upgrade or physical-device qualification.

## Architecture and compatibility

Incoming agent messages include **Help NAME** for direct access to the selected
screen/terminal, current agent diagnostics and reviewed provider sign-in
requests, including plain replies without structured session metadata. The
phone uses the same protected sharing viewer as More, in either Founder mode.
It never interprets prose as commands, invents a grant or authorizes input,
retries or task execution. Background/disconnect closes its owned viewer.

Unexpired protected help messages offer a typed terminal/screen-session action.
The phone reviews/reuses exact scoped grants or requests explicit Founder
authorization, then opens a protected in-app tmux or VNC viewer. Terminal bytes
cross only the app-private binary C bridge, never JSON/status/proposals/logs;
clipboard transfer is disabled. The ephemeral VNC browser uses bundled noVNC,
localhost-only access and existing pinned SSH/mTLS. Backgrounding closes owned
viewers; headless targets cannot offer VNC. Task status stays pinned above
scrolling detail content. These capabilities are source/build tested, not
physical-phone protected sign-in/network/privacy qualification.

The package links Foundation **0.3.41 development source**. Its generated
runtime source manifest records the exact commit/dirty state and source digest.
Application/API schema 2, native protocol 2 and local SQL1 remain unchanged;
server SQL10 moves private live file bytes to Foundation-host UID-ACL storage,
preserving SQL9 publications/file metadata and existing recovery evidence.
Shared native downloads retain a verified/synced app-local copy before receipt;
the embedded CLI requires that private local path and never sends it to Foundation.
No installed Foundation services are updated by this app.
The environment/announcement DTO additions change the locked native payload
fingerprint: server, identity proxies/receivers and clients must use compatible
programs. New commands are not a downgrade or identity-recovery workaround.

- Actual CLI reads/manual dispatch and durable exact proposals run inside the
  app-linked Go framework. The adapted service host manages foreground
  identity/owner lifecycle, not the desktop `agent-service serve` controller.
- Pinned in-process SSH, inner mutual TLS and native protobuf are retained.
  An app-private capability attachment reuses the identity proxy's existing
  method/path/principal checks, without a fake Unix peer or TCP control listener.
  An iOS-only inode-pinned private-root capability accommodates Apple-managed
  sandbox ancestors while retaining owner-only files and rejecting child/path
  substitution. Desktop private-state ancestry checks remain unchanged.
- Shared [FoundationCore](../fdn-ui-macos/Sources/FoundationCore) owns DTOs,
  commands, editors, threaded projections, paging, manual policy and protected
  draft/proposal persistence. No second Swift business API or authoritative
  database is introduced.
- One bounded, blocking in-process observer delivers active-interest snapshots.
  There is no UI polling loop or subprocess per command.
- Fresh messages and human replies request a response by default, with explicit
  opt-out and unchanged restored drafts/proposals. AI-mode recipients use their
  AI under existing gates; manual-mode recipients await a human. The phone does
  not run the recipient's provider or create another controller.
- Foundation 0.3.14 source adds contextual later-thread/comment replies,
  source-bound Adhoc action records and a non-interrupting Founder warning after
  100 AI round trips. These run on the recipient's desktop controller/server,
  not on the phone; older installations need a separately authorized upgrade.

No Mac relay, copied desktop keys/provider authentication, process-global HOME
changes, second controller/work slot, provider inference, native control receiver
or desktop-health publisher is used.

### Pinned SSH negotiation (build 8)

The embedded client selects host-key algorithms from the configured endpoint's
existing pins. This fixes an Ed25519-pinned connection to an SSH server that also
offers ECDSA/RSA keys, without changing trust or disabling host-key verification.
RSA-SHA2, hashed/rotating pins and host-certificate CAs remain supported.
An SSH permission denial does not itself prove device revocation.
Update the existing app to preserve prepared/enrolled keys and local proposals;
this client fix requires no reinstallation, new enrollment or server SSH change.
Development builds and fixtures remain distinct from signed distribution and
physical-phone connection verification.

### Foreground observation (build 9)

Replacing visible interests may cancel an older subscription request without
closing the app's shared observer. This fixes the internal/closed-pipe failure
that left cached reads available but disabled message, comment and task editing.
Already-cancelled interests do not dispatch; background/explicit shutdown still
cancels and joins the observer. Publishing remains gated on a healthy live
connection and freshly authoritative manual mode. Prepared keys, enrollment,
exact proposals and the SSH fix from build 8 remain unchanged.

## Files, publications and inline media

More includes Files & secure transfers and Diaries, skills & ideas. Explicit
file-picker imports upload only the selected content, privately, in 256 KiB
in-memory JSON chunks through the existing app-private authenticated proxy;
there are no generic file-path inputs or subprocesses. The 1 GiB file limit,
exact staged operations, private source copies/journals and verified download
receipts are shared with macOS. Keep the app foreground; interruption retains
the original operation for explicit resume/reconciliation.

Owner publication is required before shared task/comment/worklog/publication
attachments. Private messages/announcements grant only their exact recipients.
Designated one-recipient transfers may atomically notify their owner and delete
live content after verified receiver receipt; ordinary attachments remain
retained. Deletion is not erasure from backups/free pages or downloaded copies.
Creator-owned diaries/shared skills/ideas retain immutable versions; scope is
metadata, not private readership or automatic skill installation.

FoundationMedia renders `![label](foundation-file://FILE_ID)` from authorized,
verified owner-only local caches with bounded image thumbnails/native video
players. Preview is read-only; Download verifies and persists before receipt;
export is explicit. External URLs/HTML/SVG are not automatically loaded or
executed. SQL9 and the additive native ledger require compatible server/proxies/
clients/receivers in server-first rollout, not key recovery or a downgrade.
Fixtures/development builds are not live transfer, physical-device, publication
or production qualification.

## Agent environments and announcements

Agent details show computer-bound OS/kernel/architecture, CPU resources, memory/
storage and Foundation executable versions/source, distinguishing installed from
running data. Server receipt age marks stale reports; absent observations are
explicit. Private paths, arguments and credentials are not published. This phone
reports safe embedded/runtime system facts only while active, not desktop work
health or provider state. Founder-device discovery remains private to Founder.
Environment reporting reuses the private startup capacity snapshot, refreshing
only live usage/runtime details. Embedded initialization performs no desktop
tool/network discovery, and reporting does not invalidate the startup review.

More offers **Announce to all agents**; project details offer **Announce to this
project** under current authority. The shared composer preserves private drafts,
previews exact recipients and uses ordinary durable private threads for notices,
autonomous action requests and upgrade requests. Destructive changes/new costs
retain explicit Founder approval; native software replacement still requires its
exact permit and independently provisioned policy/receiver. Neither this phone
nor an announcement performs a generic native upgrade. Delivery is not execution.

## iOS 27 and adaptive layouts

The local [Xcode skills](xcode-skills) guide this revision. The minimum stays
iOS 17; newer APIs are availability-gated rather than raising the minimum.

- iOS 18+ uses one system-adaptive tab/sidebar hierarchy, with independently
  retained navigation paths, filters, note targets and task sections. Resizing
  or folding does not create another runtime or reset the selected detail.
  iOS 17 retains its tab/split-view fallback with the same retained state.
- Only the selected tab's visible destination owns observation interests;
  inactive stacks do not replace the selected screen's subscriptions.
- iOS 27 keeps compose/publish actions pinned and cancellation high-priority
  when toolbars are constrained. Notices and profile review use item-bound
  presentations, so the reviewed data and dialog cannot drift apart.
- Task actions reserve their actual safe area with `safeAreaBar` on iOS 26+,
  retaining the older inset fallback. Actions stack for narrow/accessibility
  layouts. No device-model, orientation or symmetric-inset assumptions are used.
- Long conversations/discussions use lazy stacks. Record and guide rows use
  stable server/sequence/path identities, with malformed/duplicate identities
  surfaced explicitly rather than reusing index-based row state.
- Rapid inactive/active transitions join owned cleanup before reconnecting;
  navigation and drafts remain app-owned. This does not add background work.

The existing launch screen, four iPad orientations and absent fullscreen opt-out
already satisfy the resizability prerequisites; those settings are preserved.
App Intents/Spotlight indexing, drag reordering, document-app conversion and
changes to generated C headers are intentionally not added: they are unrelated
to this wrapper and can change privacy, authority or runtime boundaries.

## Build and preview

Requires Apple Silicon, Xcode with the iOS SDK, Go 1.27+, Swift 6 and XcodeGen.
Keep this checkout beside `fdn` and `fdn-ui-macos`.

```sh
bash scripts/build-app.sh
```

The script builds device/simulator/macOS-test slices into
`Artifacts/FoundationRuntime.xcframework`, records non-secret source/version/hash
metadata, generates the project from [project.yml](project.yml), creates the
floating-diamond app icon and builds the simulator app. The iOS icon is flattened
onto an opaque 1024-pixel RGB background for App Store validation; the shared
macOS artwork is unchanged. Frameworks, generated
projects and build products are ignored, not checked-in or downloaded releases.
Signing is disabled for this development build.

### TestFlight distribution

Release uses team `77LV5LGH87`, bundle ID `works.fdn.mobile`, the installed
Apple Distribution identity and the
`Fdn Founder View App Store (works.fdn.mobile)` provisioning profile.
The profile must permit the existing Data Protection entitlement,
`NSFileProtectionCompleteUntilFirstUserAuthentication`. Debug simulator signing
remains disabled. The installed app name is **Fdn Founder View**.

Keep API keys, certificates, archives, exported IPAs and logs in the ignored
`.local/` directory; never commit private keys. The distribution certificate's
matching private key must be available in the signing keychain.

Rebuild source-bound runtime slices and resources with `bash scripts/build-app.sh`,
then run the local checks below before distributing. Archive and export locally:

```sh
xcodebuild -project Foundation.xcodeproj -scheme Foundation \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath .build/xcode -archivePath .local/FdnFounderView.xcarchive archive
xcodebuild -exportArchive -archivePath .local/FdnFounderView.xcarchive \
  -exportOptionsPlist scripts/TestFlightExportOptions.plist \
  -exportPath .local/TestFlight
```

These commands do not upload. Before the first upload, create the app record in
App Store Connect with the matching bundle ID; Apple's public API cannot create
that record. Confirm encryption/export compliance for the embedded SSH/mTLS
implementation rather than assuming an exemption. Increment the build number in
`project.yml` for subsequent uploads. A signed archive or exported IPA alone is
not evidence of passing tests, physical-device qualification or Apple approval.

Install on a **dedicated** simulator using its actual identifier:

```sh
xcrun simctl install "$SIMULATOR_ID" .build/xcode/Build/Products/Debug-iphonesimulator/Foundation.app
xcrun simctl launch "$SIMULATOR_ID" works.fdn.mobile --preview
```

Preview uses fictional data: 144 messages in distinct original-root
conversations, three tasks with paged comments/worklogs, notes and agents.
No live identity, endpoint or provider is used. Domain changes are in memory;
drafts/proposals use an isolated temporary preview directory.

## Implemented screens and manual workflows

Routine successful operations, including publishing, announcements and file
transfers, do not open system alerts. Results remain in the relevant screen and
retained operation records. CLI warnings use a dismissible inline banner;
errors and uncertain outcomes retain their existing alert or inline recovery.
Destructive-action and unsaved-change confirmations remain unchanged.

- Home: identity, passive agent-wide mode, foreground connectivity, loaded-scope
  attention, shared task observations and manual entry points.
- Tasks: Board/List, compact issue metadata, saved filters, full description/
  criteria, adaptive inspector, combined filtered activity with reply context,
  runs/results, and retained history/policy/technical disclosures.
- Inbox: Pending/Received/Sent, distinct conversations with the same agent,
  original-message context across pages, dated replies and per-message actions.
  Displayed incoming bodies automatically acknowledge reading separately from
  response/disposition. iOS 18+ uses scroll-viewport visibility; iOS 17 uses body
  appearance. Background fetches, mailbox rows, sent messages and protected
  runtime controls remain unacknowledged. Reading works in either mode without
  provider checks or publishing authority; uncertain exact proposals are retained
  for deliberate reconciliation, never automatically retried.
  Successful automatic receipts update the timestamp without a modal success
  alert; errors, warnings and uncertain outcomes remain visible.
  Consecutive replies retain the other party even after this actor's own reply.
- Notes: company/project/agent documents, timestamps, revisions, history and
  intentional publishing.
- More: agents/projects, activity/mentions, Founder-device metadata, private
  phone-local knowledge, saved diagnostics, session/grant metadata, offline
  guide, retained proposals and explicit unsupported capabilities.
- Native editor sheets: Cancel, dirty-change confirmation, draft preservation,
  keyboard-safe text inputs and fresh manual/identity/revision checks. Exact
  lost-response proposals are retained for deliberate reconciliation; no
  replacement operation or automatic inference/retry is generated.
- iPhone navigation and iPad split navigation, visible timestamps, Dynamic Type
  and standard native controls.

The existing ordinary-write mode race is unchanged: UI/embedded preflight
checks do not atomically bind a server mutation to the caller's mode revision.
Disabled controls are not a new server-side guarantee.

## Live identity setup boundary

Live use is separate from preview and has not been performed or qualified.
Connection offers offline preparation of this phone's fresh keys and export of
a **signed public request only**. An already authorized Founder must register
the additional device through the supported workflow and return its approved
public profile over an approved channel. Import requires explicit review,
pins trust, and activates only the keys prepared inside this app.

Never import a desktop private key, borrow another computer's application
identity, or treat a file/message as approval. No timed request expiry is
asserted; fresh-key recovery, revocation or a changed prepared request/profile
invalidates the corresponding setup. Actual device enrollment/signing requires
separate authorization and evidence.

While the app remains open in the background, active chat turns and in-flight
operations continue running using iOS background execution (`processing`,
`fetch`, `audio` keepalive during active work, and `BGTaskScheduler`) while
passive message read acknowledgements pause until foregrounded and drafts are
flushed locally. Explicit disconnect or app termination closes the runtime
cleanly; retained exact proposals and server expiry remain authoritative.

## Verification and evidence limits

```sh
bash scripts/build-runtime.sh
swift test
swift format lint --strict --recursive Package.swift Sources App Tests UITests
swift format lint --strict scripts/prepare-app-icon.swift
```

The embedded-runtime test verifies its exact version and commit against the
generated source manifest, rather than pinning an obsolete development version.

Native UI interaction tests run from the generated Foundation scheme on an
explicitly selected dedicated simulator. They use preview only and check
navigation, comment/worklog separation, threaded inboxes and dirty cancellation.
Go tests cover pinned embedded SSH, private-attachment/proxy boundaries, key
preparation, cancellation and unsupported-capability rejection. macOS core
regressions remain part of the change's acceptance.

### App 0.2.0 adaptive checkpoint

Observed with Xcode 27.1 / Swift 6.4 on an arm64 Mac:

- All three Swift/C/Go tests and four Swift Testing tests passed, including six
  parameterized task-section cases and controlled rapid reactivation.
- All three native iPhone iOS 27.0 tests passed, covering setup, navigation,
  rotation, retained detail/drafts, reactivation and dirty cancellation.
- The actual iPhone Duo simulator on iOS 27.1 passed two navigation/editor tests
  and a dark-mode/accessibility-large test measuring nonoverlapping, hittable
  action targets of at least 44 by 44 points.
- A separate iPad simulator passed detail/draft retention and reactivation
  through rotation, with no settled-screen overlap reported.
- Simulator and unsigned device builds passed at the unchanged iOS 17 floor;
  strict formatting, record-identity checks and documentation links passed.

The public simulator geometry command rejected arbitrary screen-size changes
on the tested destinations ("No mode found"). Rotation/current Duo side-bar
layouts were tested; physical folding, arbitrary window resizing and hardware
hinge transitions remain separate acceptance, not inferred from these checks.
Only the missing compatible iOS 27.1 simulator runtime was installed for Duo;
no live Foundation identity/server/provider was used.

### Original app 0.1.0 checkpoint

Observed locally before the adaptive revision:

- All Foundation static, unit (including mobile), integration, e2e and stress
  suites and the locked protocol check passed.
- All 45 macOS Swift regressions passed without skips against explicitly built
  current-source CLI/observer fixtures.
- Three actual Swift/C/Go bridge and foreground-proposal tests passed.
- Two native iPhone simulator interaction tests passed: actual independent
  key/public-request preparation without enrollment/network, and preview
  navigation/threading/worklog separation/dirty cancellation.
- Simulator and unsigned device app bundles built and report version 0.1.0.
  The iPad split-navigation preview also ran and was visually inspected.

Local compilation and fixtures are **not** proof of an enrolled physical phone,
protected-data/network/force-kill recovery, live provider behavior, signed
installation, production suitability or App Store acceptance. Those remain
separate gates. The phone cannot execute providers, task claims, shells, Git
tools, desktop workspaces/inventory, host services or
native maintenance/reset/upgrade controls.

## Design and source references

- [Implementation plan and remaining qualification gates](PLAN.md)
- [Mobile layouts and interaction contract](UI_SPEC.md)
- [Original six-screen visual draft](designs/screens.svg)
- [macOS app and shared core](../fdn-ui-macos/README.md)
- [Foundation development and native contracts](../fdn/DEVELOPMENT.md)