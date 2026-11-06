# iOS UI draft

Status: **native development app implemented; physical/live qualification is
separate**. The linked SVGs and preview names/messages/states remain fictional.

See the [six-screen visual draft](designs/screens.svg) and
[platform/embedded-runtime plan](PLAN.md).

## 1. Experience

Composers upload private attachments without delivering a standalone transfer or
enabling delete-after-receipt. Send grants attachment access; Files & transfers
retains the separate immediate-transfer/automatic-deletion workflow.

Only initial resource reads use inline spinners. Background observation/read
acknowledgements retain visible content and layout, including successful empty
results; errors remain explicit. A connected terminal/screen session is not a
loading operation.

Routine successes never require dismissing a system alert. Show non-critical
operation warnings inline with an accessible dismiss action; reserve operation
alerts for errors and uncertain outcomes requiring attention. Keep destructive
and unsaved-change confirmations.

Use system typography, touch-sized controls and the same clear nouns and action
labels as macOS. Group related values without a border around every group.
Subtitles, introductions and helper text are optional: retain a sentence only
when it prevents a specific mistake. Keep privacy, destructive consequences and
recovery instructions at the relevant action; optional education belongs in help.
A small screen must not mean a reduced-information app.

Summaries open full details, technical information and histories. Long documents
scroll/reflow; do not replace instructions with abbreviated summaries. Human
writing uses full-screen sheets and a normal keyboard, not an imitation terminal.

Minimum: iOS 17+. Support the actual available scene space, including compact/
expanded iPhone Duo and resizable iPad layouts, not a phone/tablet model check.

## 2. Navigation

Five tabs:

```text
Home     Tasks     Inbox     Notes     More
```

- Home: identity, mode, needs-attention cards, current work, quick actions.
- Tasks: filters/list, project context, all task details and discussion.
- Inbox: Pending/Received/Sent, original-root conversations and per-message receipts.
- Notes: shared scopes, context/history and local-knowledge shortcut.
- More: Agents, Projects, Activity & mentions, Founder devices, This iPhone,
  Local knowledge, Sessions & assistance, Diagnostics/maintenance, Help,
  Connection/runtime information.

Each More destination is a real full view, not a placeholder "coming soon"
used to conceal data that the supported CLI can already expose. Platform-
unsupported information/actions have a labelled explanation.

Use standard stack navigation. A detail can push related project/agent/task
views while Back retains scroll/filter/draft context.
On iOS 18+, keep one system-adaptive `TabView` hierarchy rather than replacing
it on a size-class change. Retain each tab's typed navigation path and current
filters/section outside the layout. iOS 17 keeps a tab/split fallback sharing
the same navigation state. A size change is not a disconnect or identity switch.
The visible destination alone selects entity subscriptions.

## 3. Screen A: Home

Visual hierarchy:

1. Header: Home, with the connected actor's name and actual role.
2. Explicit **Foreground connection** state and connection/identity link.
3. Passive mode value: authoritative Manual or AI; explicit
   Founder mode actions stay in agent details, not a global AI button.
4. One attention group: loaded pending inbox, assigned tasks and pending mentions.
   Each row opens the matching list/filter, not an unrelated retained detail.
   Unloaded/failed reads show their state, never a made-up zero.
5. Assigned tasks: real titles, project and state, with an explicit successful
   empty state. These are shared-agent assignments, not phone execution.
6. Quick actions in manual: New message and Create task, without an introductory
   card or heading.

Never imply that this phone ran an observed desktop task or has its own
independent Founder work slot. Agent mode changes apply to all Founder devices.

Review populated, empty and error screens in the simulator, including narrow
and accessibility-size layouts. A failed refresh with retained content must say
that saved data is being shown. Design rationale belongs in review notes.
Read-only label/value pairs stack at accessibility sizes instead of splitting
words into cramped columns. Identical failed original-message/thread reads show
one error without an empty Replies section.

## 4. Screen B: Tasks

- Native Board/List selection and compact project/assignee/status/saved filters.
- Me is an assignee filter, not an assumption that all work is local. Named
  filters persist locally per actor; their menu also controls archive inclusion.
- Compact issue rows show the linked title, exact state, project,
  assignee, numeric priority and updated time (or explicit missing-time state).
- Backlog, To Do, In Progress, Awaiting Verification and Done have separate
  board lanes. Cancelled/won't-do outcomes and unknown statuses stay separate.
- Search says "Search loaded tasks"; ordering, counts and pagination describe
  loaded scope, not a global server search.
- Create task is visible in manual and locked with explanation in ai.
- Completed has the secondary label "Awaiting verification", not Done.

## 5. Screen C: Full task detail and manual input

Show title and pinned exact state; raw IDs stay in technical details. Use two columns when space
permits: description/criteria/result/activity centrally; metadata/actions in an
inspector. Narrow and accessibility layouts collapse Details & actions.
Keep complete content reachable:

- Instructions and acceptance criteria.
- One descending-time Activity feed for comments, worklogs and runs, with
  All activity / Comments / Worklogs / Runs source filters.
- Replies and mentions retain collapsed earlier-parent context, resolved with
  `discussion show`; attachments and creator-only comment editing remain.
- Runs/result evidence and execution/recovery/verification remain distinguishable.
- Readiness, blockers/questions and approvals/policy in technical disclosure.
- Workspace reference, provider/model, parent/repetitive/archive/priority data.
- Lazily loaded retained history snapshots in Revision history.
- Generations, revision and redacted raw JSON in Technical details; never put
  raw generations above the description. Missing timestamps stay explicit.

Use a pinned bottom action area, not overlapping scrolling text:
Add comment (or Add worklog for Worklogs activity) and Edit details when eligible. The inspector exposes typed
assignment/provider/status/readiness/verification forms, never an arbitrary
status picker with in-progress/completed/done.
Reserve the bar's space with the native safe-area bar on iOS 26+, with the
existing inset fallback on older systems. Adapt the actions' axis for available
width and accessibility text without calculating safe-area offsets.
Keep the section's primary writing action in the bottom bar so long content
and landscape/accessibility layouts cannot hide Add worklog.
The activity filter also opens in a compact toolbar menu outside scrolling
content; choosing it brings the timeline into view without changing task state.

Editors:

- A full-screen sheet with Cancel, clear action title, and Publish/Save.
- Task edit includes full title/instructions/criteria, priority/importance and
  required reason; show the basis revision and approval invalidation warning.
  Priority is 1-4 and importance is 1-3, matching the shared task contract.
- Comment editor is a normal multiline input with reply/mention support.
- Current task/project/result context is reviewed before an approval decision.
- Keyboard-safe layout, text selection, local draft preservation, and an
  explicit unsent-changes decision on dismissal.
- Submit labels name the action (Send, Create task, Save changes, Post comment
  or Publish). Shared notes have an explicit Clear notes action and confirmation;
  cancelling it leaves the document unchanged. Dirty-draft dismissal uses a
  native alert so all three recovery choices remain visible with large text.
  Cancel also remains available in the keyboard toolbar while typing.
- Mode/authority loss preserves text and locks submission.
- On iOS 27, Publish stays pinned and Cancel has high toolbar visibility
  priority while resized; older systems retain standard action placements.

The static detail artboard shows entry points; it is not an editable native UI.

## 6. Screen D: Inbox and replies

- Pending/Received/Sent mailbox filters, urgent filtering and retained paging.
- Group by the actual starting message, not merely the other agent; fetch
  original context outside the current folder/page read-only.
- Background reads and mailbox rows never acknowledge reading. Displayed incoming
  bodies submit a separate recipient-only acknowledgement (scroll-viewport
  visibility on iOS 18+, body appearance on iOS 17).
- Thread view shows actual parties, exact kind, disposition, `read_at`, expiry
  and response lifecycle as separate fields.
- Explicit Mark read and Mark handled/Defer actions in manual when allowed.
  Read acknowledgement and exact reconciliation also work in AI mode without
  changing mode/disposition, invoking a provider or unlocking publishing. Hidden/
  background, sent and protected-control bodies do not trigger acknowledgement;
  uncertain proposals are never automatically replayed.
- Compose/reply sheet with recipient, message body, optional urgent and
  **Request a response** on by default for new messages and human replies.
  AI-mode recipients generate AI replies under their own gates; manual-mode
  recipients await a human. Allow explicit opt-out and preserve restored drafts.
- Reply retains the existing parties/reference, including consecutive replies
  after this actor's own preceding message. Sent uses real server history,
  not an artificial app-local archive.
- Retained messages can open by ID. Diagnose is read-only and party-private.
- Protected authentication/permission notices show safe metadata and actual
  expiry, not a credential form or copied secret-bearing sign-in URL.

Delivery/read/handled/completed are never collapsed into one checkmark.

Messages, discussions, publications, shared notes and guides use the shared
native Markdown renderer: headings, paragraphs, lists, quotes, tables and code
blocks retain their structure. Plain-text newlines are preserved; literal escaped
text is not silently rewritten. Inbox previews retain inline formatting without
raw Markdown markers or nested link actions. Remote images/HTML are not fetched
or executed; authorized Foundation attachments retain their explicit media path.

## 7. Screen E: Notes

Shared scopes: Company, Projects, Agents.
Display **Shared with the team**, exact scope/target, author/time and revision.

Read view shows complete Markdown and context ordering. Write opens a large
native editor, preview toggle, UTF-8 byte budget, revision basis, change reason
and Publish. No auto-save to server, automatic clear, silent conflict overwrite,
remote image fetch or skill/reference installation.

History says "Latest three retained snapshots." Clear document is explicit.
Explain that publication applies to future new invocations, not a current
pinned call or task approval.

Local knowledge is separately labelled **Private to this iPhone** with actual
memory/skill/knowledge kind, selection/archive/revision. Do not display a Mac's
private knowledge as if it were synchronized to this phone.

## 8. Screen F: More and complete information access

- **Agents:** full shared registry and public details; saved authorized diagnostics,
  never unrelated private inboxes.
- **Projects:** all project details, authority/delegation, epoch/revision/archive,
  scoped task/note navigation and eligible manual editing.
- **Activity & mentions:** shared changes and own exact-generation attention.
- **Founder devices:** current enrolled/revoked bindings and phone identity;
  no imaginary per-device mode or worker-health API.
- **This iPhone:** app/runtime version/source/capabilities, connection, supported
  local state; mobile foreground host is not a desktop daemon.
- **Local knowledge:** complete phone-local supported writing/history.
- **Sessions & assistance:** authorized metadata and retained grant/expiry;
  terminal/VNC opening is unavailable.
- **Diagnostics/maintenance:** safe saved results/operation states where allowed;
  no reset/repair/native upgrade controls.
- **Help/connection:** offline guide, enrolled public identity and explicit
  configuration/profile workflow. No arbitrary remote-Mac CLI endpoint.

Additional agent-scoped saved diagnostics are labelled as shared-agent reports,
not per-device observations. Every unsupported platform feature explains why.

## 9. Mode, offline, conflict and lifecycle states

Use the same authoritative mode/write rules as macOS:

- AI: viewing and incoming-message read acknowledgement only; human publishing
  stays locked and Founder can deliberately pause.
- Manual: writing available only with current identity/mode/operation authority.
- Unknown/offline/revoked: retain local drafts, lock dispatch, show exact reason.
- Pending pause: don't optimistically unlock or claim native work stopped.
- Conflict: full-screen current-versus-draft comparison and deliberate new
  proposal/revision after review.
- Interrupted send: Outcome unknown with the retained action reference and
  explicit reconciliation; no automatic send on return to foreground.
- Empty data: only after successful empty response, not an error fallback.
- Foreground return: reconnect/revalidate; cached data clearly labelled stale.
- Background: preserve drafts/proposals and show no promise of continuous
  daemon operation, inbox delivery, badging or provider execution.

Do not add an independent local "manual mode" switch. State the shared-device
effect before changing Founder mode. The server's existing concurrent-mode
mutation caveat remains; the UI does not invent an atomic mode-bound command.

## 10. Native/accessibility/privacy rules

- System light/dark appearance and semantic colors; the visual draft shows light.
- At least 44-point touch targets, readable body typography, Dynamic Type,
  VoiceOver labels/headings, sufficient contrast, text+icon statuses.
- Real safe areas, sheet detents where appropriate, keyboard avoidance and
  landscape/iPad reflow. Large text may turn grids into stacked cards.
- No color-only state, swipe-only critical action, automatic shared publishing,
  hidden response-request behavior, or destructive gesture without confirmation.
- Privacy overlay for app switcher, body-free notification previews, deliberate
  redacted export, no default telemetry or secret clipboard transfer.

The SVG is a review board, not working SwiftUI or a clickable prototype.
Native keyboard/sheets, dark mode and error variants are specified requirements
for later implementation and validation, not features proved by these images.
