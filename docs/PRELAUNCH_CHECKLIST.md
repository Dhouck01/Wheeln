# Wheeln pre-launch checklist

Things to finish before public launch. Tick a box (`[x]`) when done.

## Legal review (by someone qualified)
- [ ] Terms of use, including rules for what people may post (draft: `web/terms.html`)
- [ ] Privacy policy (what is collected, how to delete it) (draft: `web/privacy.html`)
- [ ] Permission or advice for the imported place lists: RiderPlanet (pages say "All Rights Reserved") and NHRA (terms not reviewed)
- [ ] Check the name "Wheeln" for existing trademarks
- [ ] Reporting, blocking and account deletion meet Apple and Google rules

## Domain and email
- [x] Buy a domain (wheeln.app, registered at Cloudflare)
- [x] Set up a contact email address on it: support@wheeln.app (Cloudflare Email Routing forwards it to the owner; tested). Receive only
- [ ] Be able to reply as support@wheeln.app (mailbox or sending service), then add a DMARC record
- [x] Show the contact address in the app
- [ ] Put the contact address in the store listings
- [ ] Fill in operator name, state and date; publish the pages on wheeln.app; set the final version in `src/constants/legal.ts`
- [x] A way to delete an account for someone who asks by email (`docs/ADMIN_ACCOUNT_DELETION.md`)

## App store requirements
- [x] People agree to the terms in the app
- [x] Filter for objectionable content (text only; review the word list now and then)
- [x] A way to be told about new reports (email alerts via Resend). Still needed: a habit of acting on them within 24 hours, as the draft terms promise
- [ ] Web page for requesting account deletion (Google Play)
- [x] App icon, splash image and adaptive icon (placeholder artwork; replace with a designed logo if wanted; check on the first development build)
- [ ] Remove the unused Android RECORD_AUDIO permission (added by expo-image-picker) before store submission
- [ ] Once subscriptions exist, tell people deleting an account to cancel them separately

## Ads and the subscription (stage 2, needs a development build)
- [ ] Accounts: Apple Developer, Google Play Console, AdMob, RevenueCat; create the $1/month product in both stores
- [ ] Install react-native-google-mobile-ads and react-native-purchases (RevenueCat); replace the placeholders in `AdBanner.tsx`, `InterstitialAd.tsx` and the Coming soon button in `SubscribeScreen.tsx`
- [ ] Deploy `supabase/functions/revenuecat-webhook` (steps at the top of that file); set RevenueCat app user id to the login id
- [ ] A Restore purchases button (Apple requires it) and subscription terms shown before buying (price, renewal, how to cancel)
- [ ] Ad consent screen for the EU/UK and California; Apple tracking prompt (App Tracking Transparency) and privacy answers for both stores
- [ ] Update the privacy page: Google AdMob and RevenueCat, and what they collect
- [ ] Use test ads and sandbox purchases only until launch

## Events
- [ ] Re-run every SQL test in `supabase/tests/` once (event posts changed the posts table and two counter triggers)
- [ ] Privacy page: say the camera is used only to scan event QR codes (nothing is saved)
- [ ] Event badge artwork (badges are plain hexagons for now)

## Before the organizer portal opens
- [ ] Turn Supabase email confirmation ON
- [ ] Stop featured events exposing `organizer_email` and Stripe ids

## Data clean-up
- [ ] Delete the `[TEST]` and `[RANK-TEST]` posts, then recount badges
- [ ] Fix known closed or unclear places (Bandimere Speedway, Atlanta Dragway)
- [ ] Hand out the Early Adopter badge at launch
