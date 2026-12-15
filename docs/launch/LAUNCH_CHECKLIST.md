# ARC — Launch Checklist

Every item must be verified before paid public release.

## Technical readiness

- [ ] Clean Xcode build in Release configuration
- [ ] All P0 bugs resolved
- [ ] All P0 security issues resolved
- [ ] No placeholder URLs or emails in shipping code
- [ ] License enforcement tested end-to-end
- [ ] Trial flow works (start, countdown, expiry, activation)
- [ ] Subscription activation and renewal works
- [ ] Permanent license activation works
- [ ] Device deactivation works
- [ ] Offline grace period works
- [ ] Sparkle updates work from production feed
- [ ] DMG is properly signed with Developer ID
- [ ] App is notarized and stapled
- [ ] Gatekeeper accepts without bypass instructions
- [ ] Screen saver is properly signed
- [ ] All vendor frameworks are properly signed
- [ ] No private keys in the distributed app bundle

## Legal and compliance

- [ ] Privacy policy accurately reflects data flows
- [ ] Terms of service reviewed by qualified professional
- [ ] EULA reviewed
- [ ] Refund policy compliant with applicable consumer law
- [ ] Third-party notices complete and accurate
- [ ] Open-source attribution requirements met
- [ ] Trademark search completed for product name
- [ ] Apple Music / Spotify / YouTube usage compliant with terms

## Business

- [ ] Product name cleared (or rebranded)
- [ ] Business structure decided
- [ ] Payment provider onboarded (KYC complete)
- [ ] Tax registration (GST if required)
- [ ] Pricing finalized
- [ ] Contact email operational
- [ ] Support workflow defined

## Distribution

- [ ] Apple Developer ID obtained
- [ ] Production signing identity configured
- [ ] Production Sparkle feed configured
- [ ] Production licensing server deployed
- [ ] Production payment webhooks configured
- [ ] Existing users have migration path
- [ ] Website ready (separate phase)

## Quality

- [ ] All 16 activities manually verified
- [ ] Performance baselined (idle CPU < target)
- [ ] No crash on fresh install
- [ ] No crash on upgrade from previous version
- [ ] Light and dark mode verified
- [ ] Accessibility basic pass (VoiceOver, Reduce Motion)
- [ ] Permission denial handled gracefully for all features
