# LearnWhatYouOwn for iPhone

Open `LearnWhatYouOwn.xcodeproj` in Xcode and select the LearnWhatYouOwn scheme and an iPhone simulator. Press Run. The deployment target is iOS 17. The project has no external Swift packages. A physical device requires a development team and a unique bundle identifier.

The app connects to the existing LearnWhatYouOwn service. It does not run a second backend. Cloudflare deploys the website. Installing a new iPhone build requires Xcode or a signed distribution build.

## Using the app

- Search listed or OTC companies. Read the thesis, risks and filing values. Follow a citation to the original source or open the full web dossier.
- Use an existing email and password to sign in. Registration, recovery and account settings open the website. Completing sign-in in Safari does not sign the app in. Stay signed in is off by default. If enabled, the app stores a rotating refresh token in this iPhone’s unlocked, device-only Keychain. The password stays out of persistent storage. Sign out clears local credentials.
- Find a member by exact username or browse contributors. Follow their research, send private messages, reply, block a member or submit a report.
- Save a watchlist or add a position from a dossier. Portfolio values depend on available quotes. Open a holding to inspect its source or remove it. Changes affect the real account.
- To share, select up to 20 tickers, add your perspective and disclose conflicts. The default audience is followers. The app sends the preview to publication review only after explicit submission. It never copies private amounts or notes into the post. Text you enter is shared. Posts are snapshots. See Community → Mine for status and withdrawal.

## Validation

From the repository root on macOS, run the following read-only public API checks and local privacy fixtures.

```sh
swiftc ios/Owner/Models.swift ios/Tests/Contracts.swift -o /tmp/lwyo-contracts
/tmp/lwyo-contracts
```

Run Product → Test in Xcode to exercise public navigation and signed-out screens on the simulator. These checks use live public data. For account testing use two designated test accounts. Confirm that a private message is visible only to the participants, blocked contacts cannot send, a pending showcase is hidden from other users, and withdrawal removes access. Do not run these actions against real members as a test.

Before distribution, verify account flows on devices, review privacy and moderation requirements, configure Apple signing and prepare TestFlight. Push delivery requires the configuration below. There is no brokerage connection.

## Guided stock studies

Start the four-part Apple study from Research, or open any company and choose **Study the business**.

1. **Business** asks who pays, why they buy again and how the company earns revenue. Select sources to carry into your thesis.
2. **Numbers** charts up to five available full-year periods for each supported measure. It uses dated SEC figures with matching units and HTTPS sources, excludes partial years, and uses the newest filing for each period. The question compares the last two available periods. A missing period does not imply zero.
3. **Debate** presents the available published bull and bear cases. Identify a result that would disprove your view and question the assumptions behind the price.
4. **Thesis** lets members preview a private draft or submit a sourced argument for editorial review. The study selections are temporary. A saved private draft appears under Community → Mine. Reopen an unsubmitted single-company private draft there to revise it. Changing the audience to followers or public requires evidence, both cases, valuation, a disproof condition and disclosures.

Readers can bookmark published research and find it under Community → Saved. Comments are separate from editorial research. They are visible to the publication’s audience immediately after confirmation. Members can report a comment, open its author's profile or block the author.

### Before inviting testers

Use designated test accounts and a test backend for write-path validation. Confirm that the author can save, reopen and edit a private thesis while another account cannot read it. Submit it for followers-only review. Confirm it becomes readable only after approval and only for followers. Verify bookmark removal and comment visibility, then test reporting and withdrawal. The automated contract tests use local examples for these payloads. Simulator navigation uses live public data and performs no account writes.

## Investor profiles and discovery

In Research, open a company and choose **Prioritize in For you**. Community → For you lists starred companies and sorts recent accessible posts by the number of matching tickers. Ties keep the server order. Guest stars stay in memory. Signed-in members use their private website watchlist for this ranking. A guest’s stars never transfer into an account. Watchlist and notification data refresh on foreground entry, roughly once a minute while active, and on Community pull-to-refresh.

Use the Feed menu to browse **Latest** or **Portfolio showcases**. The service returns up to 200 recent publications before applying access controls. The showcase filter recognizes the iPhone editor’s standard self-reported disclosure because the service has no separate showcase type. Posts with other wording may be missed. Discovery never requests portfolio positions.

Open a contributor to browse public connections, approved research activity, corrections with available sources, and posts visible to you. Connection lists show up to 100 entries each. Coverage reflects up to 250 contributions and corrections show up to 25 entries.

Signed-in members can use **Community → My profile → Edit public profile** to preview and save their public identity and approach. The editor leaves the username unchanged and omits credentials and external links. Use designated test accounts on a test backend to check editing, canceling, following and audience restrictions before distribution.

## Saved lessons and alerts

In a guided study, choose **Save this lesson as a private note**. Each explicit save adds a task to the existing website notebook for that company. The study offers to resume the most recently updated active checkpoint. Archive a checkpoint on the website to exclude it. Answers, unsaved text and selected citations stay local. The compact reads use `/api/notebook?study=AAPL` and `/api/watchlist?compact=1` and require a signed-in member.

Community → Notifications displays the latest 100 website notices and the account-wide unread count. Marking one or all read updates the website. Signing out clears the local session, stops device notifications and attempts server deregistration. A failed network removal can leave a server registration until expiry.

## TestFlight and optional push rollout

1. Deploy the reviewed API changes first. The feed, inbox and lesson notes work with push disabled. No push secrets belong in Git or the iPhone app.
2. In the intended Apple Developer team, confirm the App Store Connect record and bundle ID `com.learnwhatyouown.iphone`. Enable Push Notifications for that ID. Configure signing and distribution profiles in Xcode. Increment the build number for subsequent uploads. Archive for a generic iOS device, validate in Organizer, and upload to App Store Connect for internal TestFlight testing.
3. Check the exact Supabase target, take a backup and test `supabase/migrations/20261215000000_iphone_alerts.sql` in staging. Verify member roles cannot read registrations. Review and apply it under the repository release procedure before enabling delivery. The migration adds one server-only device table and a view. Existing notices stay unchanged.
4. Configure Worker secrets `APNS_PRIVATE_KEY` (multiline PKCS#8), `APNS_KEY_ID`, and `APNS_TEAM_ID`. Verify the existing service-role and cron secrets. Set `APNS_ENABLED=1` only for the release environment when ready. Unset it to pause. The dispatch endpoint uses the production Apple host for TestFlight and App Store builds. Simulator and development pushes are outside this release path.
5. On a TestFlight iPhone, opt into persistent login and enable push under Notifications. Verify using designated accounts that an unread test notice yields a generic alert with no personal data. Check marking read, signing out, account switching, disabling push, and revoking OS permission. Check notification and watchlist changes on a second device. Keep test activity off real member accounts.

The existing five-minute schedule handles up to 12 pending devices per run. It groups unread notices from the last 24 hours, skips pre-registration history and delays retries for 10 minutes. Registrations expire after 30 days without renewal while dispatch is active. Monitor batch throughput before widening the beta.
