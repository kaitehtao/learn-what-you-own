# LearnWhatYouOwn for iPhone

Open `LearnWhatYouOwn.xcodeproj` in Xcode and select the LearnWhatYouOwn scheme and an iPhone simulator. Press Run. The deployment target is iOS 17. The project has no external Swift packages. A physical device requires a development team and a unique bundle identifier.

The app connects to the existing LearnWhatYouOwn service. It does not run a second backend. Cloudflare deploys the website. Installing a new iPhone build requires Xcode or a signed distribution build.

## Using the app

- Search listed or OTC companies. Read the thesis, risks and filing values. Follow a citation to the original source or open the full web dossier.
- Use an existing email and password to sign in. Registration, recovery and account settings open the website. Completing sign-in in Safari does not sign the app in. Sessions are in memory only. Sign in again after expiration or termination.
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

Before distribution, verify account flows on devices, review privacy and moderation requirements, configure Apple signing and prepare TestFlight. There is no background push delivery or brokerage connection in this build.

## Guided stock studies

Start the four-part Apple study from Research, or open any company and choose **Study the business**.

1. **Business** asks who pays, why they buy again and how the company earns revenue. Select sources to carry into your thesis.
2. **Numbers** charts up to five available full-year periods for each supported measure. It uses dated SEC figures with matching units and HTTPS sources, excludes partial years, and uses the newest filing for each period. The question compares the last two available periods. A missing period does not imply zero.
3. **Debate** presents the available published bull and bear cases. Identify a result that would disprove your view and question the assumptions behind the price.
4. **Thesis** lets members preview a private draft or submit a sourced argument for editorial review. The study selections are temporary. A saved private draft appears under Community → Mine. Reopen an unsubmitted single-company private draft there to revise it. Changing the audience to followers or public requires evidence, both cases, valuation, a disproof condition and disclosures.

Readers can bookmark published research and find it under Community → Saved. Comments are separate from editorial research. They are visible to the publication’s audience immediately after confirmation. Members can report a comment, open its author's profile or block the author.

### Before inviting testers

Use designated test accounts and a test backend for write-path validation. Confirm that the author can save, reopen and edit a private thesis while another account cannot read it. Submit it for followers-only review. Confirm it becomes readable only after approval and only for followers. Verify bookmark removal and comment visibility, then test reporting and withdrawal. The automated contract tests use local examples for these payloads. Simulator navigation uses live public data and performs no account writes.
