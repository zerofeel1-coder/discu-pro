# DiscuPro Mediation Assistant — Product Requirements and Current State

## 1. Purpose

This document describes the product goals, implemented requirements, known limitations, and potential future work for the current DiscuPro release. It is intended to guide maintenance and acceptance testing.

## 2. Product Overview

DiscuPro is a single-user web tool for civil mediators. It supports case intake, preparation for mediation, follow-up task tracking, and post-mediation review. The interface is designed for mobile browsers and can also be used from a desktop browser.

The tool assists a mediator; it does not replace professional judgment, the parties' voluntary decisions, or qualified legal advice. AI-generated content is a working aid and must be checked against the source information.

## 3. Users and Operating Context

- **Primary user:** One mediator using the application independently.
- **Devices:** Mobile phones first; desktop browsers are also supported.
- **Access:** Remote browser access through HTTPS, with an application password.
- **Deployment:** Windows host, with Nginx configured as an HTTPS reverse proxy.
- **Current scale:** Personal use. Multi-user registration, organizations, roles, and cross-mediator sharing are out of scope.
- **Typical workflow:** Enter case information → generate preparation guidance → manage follow-up tasks → enter the mediation outcome and notes → generate and save a review.

## 4. Scope and Implementation Status

| Area | Requirement | Current status |
|---|---|---|
| Access | Mobile-friendly web application, password protection, single-user operation | Implemented |
| Localization | Simplified Chinese and English interface; AI output follows the selected language | Implemented, with the language safeguards and limits in section 5.1 |
| Case intake | Record dispute type, party aliases, known background, requests, evidence, and items to verify | Implemented |
| Preparation | Analyze possible requests, communication priorities, negotiation options, and suggested wording for both parties | Implemented; mediator must verify the output |
| Work plan | Create, edit, complete, and save follow-up tasks with a case | Implemented; maximum 20 saved tasks per case |
| Case archive | Save, load, delete, and start a new case; confirm before replacing unsaved form content | Implemented |
| Comparable cases | Search recent online cases and display sources, solutions, and outcomes | Not implemented; the application has no connected web-search service or case library |
| In-session assistance | User-initiated microphone transcription in short segments | Implemented; about 8-second segments, without WebSocket streaming or live conversation analysis |
| Post-mediation review | Enter a transcript or notes, outcome, and follow-up details; generate and save a review | Implemented |
| Audio import | Import local audio, transcribe it, and switch between Chinese transcript and English translation | Implemented; browser-side chunking uses the short-recognition endpoint; translation requires Xing4.1-Preview access |
| Model service | Configure a personal HTTPS OpenAI-compatible Chat Completions endpoint, model, and API token | Implemented; settings are stored in the current browser |
| Hosting | Serve the application through Nginx HTTPS and run it at Windows startup without VS Code | Implemented; deployment configuration is managed by the operator |

## 5. Functional Requirements

### 5.1 Interface Language and AI Output

- The user can switch between Simplified Chinese and English on the login screen and in the application.
- The selected language is stored in the current browser's `localStorage` and is restored on later visits.
- System labels, instructions, status messages, and generated interface elements use the selected language.
- Analysis, work-plan fields, and post-mediation review prompts request output in the selected language. English analysis and review use prescribed English headings.
- In English mode, a response containing Chinese, Japanese, or Korean characters, or missing required English headings, is rejected and is not saved or displayed. This is a practical safeguard, not a perfect language detector; the mediator must still review model output.
- Saved AI analyses and reviews retain their generation-language metadata. When the interface language differs, the AI text and work plan are not shown directly. The user can switch to the generation language or generate a new result.
- Older case records without language metadata are treated as Simplified Chinese.
- User-entered case information and source transcripts are preserved as entered; the application does not translate or rewrite them.

### 5.2 Case Intake

The intake form supports:

- Dispute type and aliases for Party A and Party B.
- Known background and event chronology.
- Requests already expressed by each party.
- Evidence, disputed facts, and items that need verification.
- Prior communication, mediation goals, and additional notes.

The mediator should distinguish party statements, verified facts, and unresolved questions. Use aliases and avoid entering personal identifiers that are not necessary for the task.

### 5.3 Pre-Mediation Analysis

Based only on the information supplied, the model is asked to produce:

1. Known information and facts to verify.
2. Possible core requests of each party, clearly marked as hypotheses.
3. Communication priorities and suggested questions.
4. Negotiable options, including assumptions, benefits, and drawbacks, without deciding for the parties.
5. Respectful suggested wording for Party A and Party B.
6. Comparable-case research status and search keywords.
7. Mediator workflow and follow-up plan.

The model must not invent facts, legal grounds, precedents, promises, or search results. The application has no online case search; the model is instructed to say that research remains to be done rather than fabricate sources or outcomes. Guidance should remain neutral, concise, and non-coercive, and should remind the mediator to verify key facts and consider safety and voluntary participation.

### 5.4 Work-Plan Management

- A task includes a title and may include an owner, suggested timing, and follow-up details or completion criteria.
- AI-generated work plans are requested as structured data. The application can also extract tasks from supported text lists when structured output is unavailable.
- The mediator can add, edit, remove, and mark tasks complete.
- Tasks are saved with the case and restored when that case is loaded.
- A saved case can contain at most 20 tasks. The model prompt requests no more than six initial tasks.
- If an AI work plan was generated in a different language from the current interface, its task values are hidden until the mediator switches language or generates a new analysis.

### 5.5 Case Archive and Lifecycle

- The mediator can save, load, and delete cases in the server-side case archive.
- The archive provides a separate “New case” action, including after a historical case has been loaded.
- Before a case switch or new-case action discards unsaved form content, the application asks for confirmation.
- Cases, analysis language metadata, work plans, and post-mediation records are associated with their case.

### 5.6 Post-Mediation Review

The review form accepts a proofread transcript or process notes, the mediation outcome, and unresolved or follow-up items. The model is asked to organize the review under these headings:

1. Mediation process summary.
2. Main positions, concerns, and areas of agreement.
3. Confirmed outcomes or agreement terms, restating only the supplied information.
4. Unresolved issues or items requiring verification.
5. Follow-up actions, including owner, task, and deadline where provided.
6. Mediator's reflection and suggestions for the next conversation.

The review must not invent facts, agreement terms, or promises. A generated review is saved with its source fields after a successful model response. If generation fails, the new review is not written to the server.

The separate speech tool supports explicitly started microphone transcription in roughly 8-second segments and local audio transcription in chunks of up to 45 seconds. It does not provide live conversation analysis or WebSocket streaming. Audio is sent to Xingchen MaaS; raw audio and transcript are not persisted by the page. English display translates the transcript through the MaaS `Xing4.1-Preview` Chat Completions endpoint using the same API key, which must have access to that model. Obtain consent before recording or uploading audio.

### 5.7 Personal Model Configuration

- The user supplies an HTTPS endpoint compatible with OpenAI Chat Completions, a model name, and a personal API token.
- The endpoint and model settings are stored in the current browser's `localStorage`. The token is sent to the application backend only for an analysis or review request, then forwarded to the chosen provider.
- The application does not write the personal token to case JSON, server configuration, or application logs. The token can be cleared from the browser settings.
- The backend accepts public HTTPS model API endpoints and rejects addresses that resolve to loopback, private, or reserved networks. HTTP redirects are disabled.
- API usage, billing, provider-side retention, and token permissions remain subject to the selected provider's policies.

## 6. Non-Functional Requirements

### 6.1 Usability and Compatibility

- The application must remain usable on narrow mobile screens without unnecessary horizontal scrolling.
- Save, load, validation, generation, and error states should provide clear feedback.
- Long AI output should be readable without overwhelming the workflow; work-plan tasks should remain editable and actionable.
- Language changes should update the interface immediately and persist in the current browser.

### 6.2 Privacy and Security

- Remote access must use HTTPS and the application password. The application listener should be restricted to loopback and exposed through Nginx, not directly to the public internet.
- Browser `localStorage` is not an encrypted vault. Other users of the browser profile and malicious same-origin scripts may be able to read a saved token. Save tokens only on trusted devices.
- Case files are stored as plaintext JSON on the server. HTTPS does not encrypt data at rest or replace access controls, backup, retention, deletion, or compliance procedures.
- Before sending case text or transcripts to a model provider, inform the user and remove unnecessary identifying information. Do not enter real case data until appropriate access controls, data protection, and backup measures are in place.
- The current prototype is intended for fictional test data until the deployment's privacy, security, and operational requirements have been assessed.
- Recording and transcription require consent, data minimization, retention, and deletion safeguards; the current speech page keeps its transcript only in page memory.

### 6.3 Reliability and Operations

- The application should start automatically after a Windows restart and must not depend on VS Code or an interactive terminal.
- Operators should be able to inspect the scheduled task state, last run result, restricted service logs, and application health.
- Model, format, and network failures must be reported explicitly; an empty or rejected response must not be presented as a successful result.
- A case-data backup and recovery process should be defined and tested before real operational use.

### 6.4 AI Output Quality

- Separate reported statements, verified facts, analytical hypotheses, and items requiring verification.
- Maintain a neutral, respectful, and non-coercive tone.
- Do not fabricate cases, sources, laws, agreements, or party commitments.
- Validate response structure and language safeguards before saving or displaying output. The mediator remains responsible for checking facts and conclusions.

## 7. Technical and Deployment Overview

- **Frontend:** HTML mediation app and a separate mobile-friendly speech-recognition page.
- **Backend:** Windows PowerShell 5.1 with the built-in `HttpListener`.
- **Case storage:** Local JSON file under the application's `data` directory.
- **Model requests:** Personal OpenAI-compatible Chat Completions API configured by the user; the application does not bundle a model API key or provide web search.
- **Speech requests:** A separate user-supplied MaaS API key is optionally stored in browser `localStorage` and temporarily proxied to fixed speech-recognition and translation endpoints; the server does not persist the key.
- **Reverse proxy:** Nginx HTTPS; the configured application route may be `/mediation/`.
- **Resident process:** Windows Task Scheduler starts the service at boot under `SYSTEM`, bound to `127.0.0.1:8765`.
- **Startup secret:** The service password is protected using machine-scoped DPAPI under a restricted ProgramData directory. This is distinct from the user's personal model API token.

## 8. Acceptance Criteria

### Current Release

- The application opens over HTTPS on a phone and presents a password-protected login.
- The language switch works on the login and application screens, updates visible system text, and persists after refresh.
- In English mode, interface text and generated task labels are English; user-entered case content remains unchanged.
- English analysis and review prompts use the required English headings. CJK output or output missing those headings is rejected rather than saved or shown.
- A mediator can create, save, load, and delete cases. Loading a historical case does not prevent starting a new case.
- Unsaved form data prompts for confirmation before a case switch or new-case action clears it.
- Analysis output and work-plan tasks can be reviewed; tasks can be edited, completed, and saved with the case.
- Post-mediation notes can be submitted to the configured model and the resulting review is saved with its case after successful generation.
- The user can save and clear personal model settings in the browser. The token does not appear in case records, server configuration, or application logs.
- Model API configuration rejects non-HTTPS endpoints and endpoints resolving to non-public networks.
- Invalid model output, missing configuration, and network failure produce clear errors rather than success-shaped empty results.
- From the mediation app, the user can open the authenticated speech tool. File recognition supports browser-decodable audio up to 100 MB, submits segments no longer than 45 seconds, and displays recognition errors.
- Microphone capture begins only after an explicit user action and consent confirmation, works on HTTPS mobile/desktop browsers, submits the final segment on stop, and stops all media tracks.
- Chinese transcript and English translation are switchable; translation failures are explicit. Speech API keys do not appear in logs, server files, or case data.
- The Windows service runs without VS Code, is reachable through the configured HTTPS reverse proxy, and does not expose port 8765 publicly.

### Future Capabilities

- Low-latency WebSocket streaming and speaker separation require implementing the documented frame protocol and testing accuracy, mobile networking, latency, interruptions, and deletion.
- Online case research requires source-by-source verification of publication date, link, and summary, plus clear behavior when search is unavailable or returns no results.
- Backup and recovery require a restoration test in an isolated environment.

## 9. Explicitly Out of Scope for the Current MVP

- Multi-user registration, organizations, role-based access, or sharing between mediators.
- Automated SMS or email, or contacting parties on the mediator's behalf.
- Automated liability findings, legal decisions, or agreements made on behalf of the parties.
- Covert or unconfirmed recording, background listening, or undisclosed data collection.
- Fabricated online cases, sources, or outcomes presented as real research.

## 10. Suggested Future Iteration Order

1. Stabilize the current MVP: validate startup, access control, case persistence, logging, and backup recovery.
2. Select a lawful and verifiable source for online case research; define citation and failure-handling rules.
3. Define consent, retention, and deletion requirements before implementing audio import or transcription.
4. Evaluate live mediation assistance only after the intake, transcription, and post-session workflows have been tested.
