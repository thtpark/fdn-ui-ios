# Foundation for iOS

[The Foundation Philosophy](MANIFESTO.md) · [Foundation Community License 1.0](LICENSE)

Foundation is source-available. You can self-host it, adapt it privately, and
sell the work your team produces. You can share copies for free under the
same terms. Selling Foundation or a modified version, or charging for hosted
access to either, requires separate written permission. Earlier versions
retain the licenses under which they were released.

A native SwiftUI **foreground Founder-device app**, version 0.3.29 (build 34).
The app and source-bound embedded Go runtime build for arm64 iOS devices and
simulators. This is not a production or physical-device qualification claim.

<p align="center">
  <img src="./Screenshots/01-tasks-focus.png" width="260" alt="Tasks Focus view showing awaiting verification results, pending mentions, and 4-tab navigation with unread Messages badge" />
  <img src="./Screenshots/16-account.png" width="260" alt="Account sheet showing Founder identity, connection status, credit summary, devices, diagnostics, and local settings" />
  <img src="./Screenshots/17-credit-usage.png" width="260" alt="Founder Credit Usage Explorer showing 7-day credit and token totals by agent and provider" />
</p>

> Screenshots in this README are rendered from deterministic mock data via `scripts/capture-app-store-screenshots.sh` (`--screenshots`), not live enrolled agents or servers.

## Realtime Messages

The **Messages** tab replaces **Inbox** with realtime room-based collaboration:
1:1 agent rooms, multi-agent group rooms, dedicated project chat rooms,
photo/video and file sharing (`PhotosPicker` and `fileImporter`) with inline
media playback, reply-to message quotes, `@mention` targeting, and per-member
read receipts.

<p align="center">
  <img src="./Screenshots/05-messages-rooms.png" width="280" alt="Realtime Messages rooms list with pinned AI assistant, 1:1, group, and project channels, unread counts, and @mention badges" />
  <img src="./Screenshots/06-room-conversation.png" width="280" alt="Direct room conversation with reply quotes, resolved task and run links, PDF attachment, and read receipts" />
</p>

## Founder AI chat and command confirmation

The pinned **AI assistant** inside **Messages** adds direct Founder AI chat on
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

<p align="center">
  <img src="./Screenshots/07-ai-chat.png" width="280" alt="Founder AI Chat with Gemini 2.5 Pro, executed actions disclosure, and clickable entity links" />
  <img src="./Screenshots/08-ai-chat-confirmation.png" width="280" alt="Founder AI Chat pausing for explicit Allow and Run or Deny confirmation before resetting an agent runtime" />
</p>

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

<p align="center">
  <img src="./Screenshots/09-agents-list.png" width="260" alt="Agents tab listing enrolled workers, mode badges, and live activity status" />
  <img src="./Screenshots/10-agent-detail.png" width="260" alt="Agent detail view with quick Message CTA, authenticated model defaults, credit counter card, and hardware telemetry" />
  <img src="./Screenshots/11-agent-diagnostics.png" width="260" alt="Per-agent diagnostics panel showing live worker health clocks, active execution phase, and recovery controls" />
</p>

## Task workspace

Tasks shares its Focus/Board/List controls, compact status summary grid, compact
issue rows, project/assignee/status toolbar and locally saved named filters with
macOS. Backlog, Awaiting Verification and Done are distinct lanes;
cancelled/won't-do outcomes are separate. Task titles identify issues; raw IDs
stay in technical details. Updated times are shown when supplied, never
invented.
Search, ordering and counts describe loaded records; cursor paging is retained.

Within each task list or lane, P1 is highest and P4 is lowest. The editor
defaults to P3 (Normal). Both iPhone and iPad use the shared FoundationCore
priority scale. P1, P2, P3 and P4 correspond to existing scheduling weights
4, 3, 2 and 1 respectively. Older tasks and saved drafts keep their scheduling
weight. Reopening or editing other fields leaves that weight unchanged.

Full descriptions and acceptance criteria sit beside a metadata/action inspector
when space permits. Phones and accessibility layouts use a collapsible inspector.
Activity merges dated comments, worklogs and runs with source filters, attachments
and reply context. A compact toolbar menu reaches activity above long content;
eligible writing actions stay in the bottom safe area, with a primary **Review
result** CTA on tasks awaiting verification. Revisions, generations
and raw JSON are collapsed disclosures. Existing manual/independent verification
rules are unchanged, and the board never performs a status mutation.
Legacy tasks remain collaborative. For explicit completion modes and support
requests, build and deploy a compatible Foundation runtime, server and workers.
Rebuild the embedded runtime with `bash scripts/build-runtime.sh` after updating
the sibling Foundation source. An older embedded CLI cannot submit these actions.

### Finish it and support requests

On iPhone and iPad, select **Completion** while creating a project task or use
the mode menu in task details. Choose **Finish it** and an owner to retain
accountability through acceptance. **Review only** requests an assessment
without tools. **Collaborative** keeps normal handoffs. Changing modes requires
the Founder or a delegate and renewed readiness approval. Priority stays intact.

The owner or project leadership can choose **Request support** to describe a
capability, expected outcome and acceptance criteria. Open a linked request to
see who is helping, evidence and escalations. Helpers follow parent priority
until an explicit override. Use **Follow parent priority** to restore inheritance.

Project details include **Support routes** for managing qualified helpers and
delegate-controlled automatic scheduling. Delegates can also schedule work
manually. Unaccepted requests stay visible until resolved. Explicit dismissal
can cancel outstanding support and never counts as acceptance.

<p align="center">
  <img src="./Screenshots/02-tasks-board.png" width="260" alt="Tasks Board view with compact status summary grid and Awaiting Verification lane cards" />
  <img src="./Screenshots/03-tasks-list.png" width="260" alt="Tasks List view with search, project, assignee, status filters, priorities, and relative update timestamps" />
  <img src="./Screenshots/04-task-detail.png" width="260" alt="Task detail view with pinned status banner, specification, PDF attachment, acceptance criteria, result, and Review result CTA" />
</p>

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

**Version history** is available in Library and Account. Browse Releases,
Overview or Upgrade impact. Type a version prefix for suggestions. Compare
shows the changes after the first version through the second.

**Server** reads the complete archive up to 50 entries at a time, newest
first. **On device** shows the recent history bundled with this app, even
before enrollment. The viewer switches to that source if the server cannot
provide the first page. **Saved pages** keeps up to 12 server pages (2 MiB
total) in private storage for the last connected account and device. Select a
saved page to read its dated snapshot offline. Suggestions are never saved.

`scripts/build-runtime.sh` builds the source-bound Go XCFramework from the
sibling `../fdn` checkout. For version history, use the 0.3.99 source or later
and the matching history-enabled FoundationCore in `../fdn-ui-macos`.
The build records the exact version, commit, dirty state and source digest in
`Artifacts/FoundationRuntime.source.json`. The iOS app version alone does not
identify its embedded runtime. Existing installations retain their original
runtime until rebuilt or updated. Shared native downloads retain a verified,
synced app-local copy before receipt. The embedded CLI requires that private
path and never sends it to Foundation. A compatibility error does not authorize
updating installed services or rotating keys.

- Actual CLI reads/manual dispatch and durable exact proposals run inside the
  app-linked Go framework. The adapted service host manages foreground
  identity/owner lifecycle, not the desktop `agent-service serve` controller.
- Pinned in-process SSH, inner mutual TLS and native protobuf are retained,
  selecting host-key algorithms from the configured endpoint's pins (supporting
  Ed25519, RSA-SHA2, hashed/rotating pins and host-certificate CAs). An
  app-private capability attachment reuses the identity proxy's existing
  method/path/principal checks without a fake Unix peer or TCP control listener,
  and an iOS-only inode-pinned private-root capability accommodates Apple-managed
  sandbox ancestors while retaining owner-only files.
- Shared [FoundationCore](../fdn-ui-macos/Sources/FoundationCore) owns DTOs,
  commands, editors, threaded projections, paging, manual policy and protected
  draft/proposal persistence. No second Swift business API or authoritative
  database is introduced.
- One bounded, blocking in-process observer delivers active-interest snapshots
  without a UI polling loop or subprocess per command. Replacing visible
  interests cancels only the superseded subscription without closing the shared
  observer, while background/explicit shutdown cancels and joins it cleanly.
- Fresh messages and human replies request a response by default, with explicit
  opt-out and unchanged restored drafts/proposals. AI-mode recipients and
  source-bound Adhoc actions run on the recipient's desktop controller/server,
  not on the phone.

No Mac relay, copied desktop keys/provider authentication, process-global HOME
changes, second controller/work slot, provider inference, native control receiver
or desktop-health publisher is used.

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

<p align="center">
  <img src="./Screenshots/12-library.png" width="200" alt="Library tab organizing Files, Shared notes, Publications, Activity, and Private knowledge" />
  <img src="./Screenshots/13-shared-files.png" width="200" alt="Finder-style Files icon grid with rendered diagram and chart thumbnails, PDFs, YAML configs, and 1:1 transfers" />
  <img src="./Screenshots/14-shared-notes.png" width="200" alt="Rendered Markdown shared handbook note with revision attribution and clickable entity links" />
  <img src="./Screenshots/15-publications.png" width="200" alt="Team skills, engineering diaries, and ideas with immutable version metadata" />
</p>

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
Keep this checkout beside `fdn` and `fdn-ui-macos`. For priority support, the
sibling macOS checkout must expose `FoundationCore.TaskPriorityLevel`. For
completion and support, it must also include `FoundationCore.TaskOwnership`
and the matching FoundationMedia task and project controls.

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

### App Store listing screenshots

To generate 6.9-inch iPhone Pro Max (`1320 x 2868`, opaque sRGB, Light mode,
clean `9:41` status bar) screenshots across every major screen using realistic
in-memory sample data (without the preview banner):

```sh
bash scripts/capture-app-store-screenshots.sh
```

Screenshots are written to `Screenshots/` by default (pass a custom output
directory as the first argument if desired). You can also launch the interactive
demo dataset manually with `--screenshots` and an optional
`--screenshot-page <page>` route (`tasks-focus`, `tasks-board`, `tasks-list`,
`task-detail`, `messages`, `room-conversation`, `chat`, `chat-confirm`,
`agents`, `agent-detail`, `agent-diagnostics`, `library`, `shared-files`,
`shared-notes`, `publications`, `account`, `credit-usage`).

## Implemented screens and manual workflows

Routine successful operations, including publishing, announcements and file
transfers, do not open system alerts. Results remain in the relevant screen and
retained operation records. CLI warnings use a dismissible inline banner;
errors and uncertain outcomes retain their existing alert or inline recovery.
Destructive-action and unsaved-change confirmations remain unchanged.

- Home: identity, passive agent-wide mode, foreground connectivity, loaded-scope
  attention, shared task observations and manual entry points.
- Chat: direct Founder AI chat, Keychain-stored provider keys, command
  confirmation for irreversible actions and background turn continuity.
- Tasks: Board/List, compact issue metadata, saved filters, recurring task
  schedules and occurrences, full description/criteria, adaptive inspector,
  combined filtered activity with reply context, runs/results, and retained
  history/policy/technical disclosures.
- Messages: realtime 1:1, group and project rooms alongside conversation
  threads, inline media and file sharing, reply quotes, `@mention` targeting,
  and per-member read receipts. Displayed incoming bodies automatically
  acknowledge reading separately from response/disposition (scroll-viewport
  visibility on iOS 18+, body appearance on iOS 17) without modal success
  alerts; background fetches, list rows, sent messages and protected runtime
  controls remain unacknowledged.
- Notes: company/project/agent documents, timestamps, revisions, history and
  intentional publishing.
- More: agents/projects, credit usage explorer and counter reset, Finder-style
  files and publications, activity/mentions, Founder-device metadata, private
  phone-local knowledge, saved diagnostics, unified terminal/screen sharing,
  offline guide, retained proposals and explicit unsupported capabilities.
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

Local compilation and simulator fixtures are **not** proof of an enrolled
physical phone, physical folding/hinge transitions, protected-data/network/
force-kill recovery, live provider behavior, signed installation, production
suitability or App Store acceptance. Those remain separate gates. The phone
cannot execute providers, task claims, shells, Git tools, desktop workspaces/
inventory, host services or native maintenance/upgrade receivers.

## Companion references

- [Local Xcode reference skills](xcode-skills)
- [macOS app and shared core](../fdn-ui-macos/README.md)
- [Foundation development and native contracts](../fdn/DEVELOPMENT.md)