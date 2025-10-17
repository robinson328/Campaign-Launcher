# Decentralized Crowdfunding Platform

A trustless crowdfunding solution built on the Stacks blockchain enabling creators to launch campaigns with automatic fund distribution, contributor refunds for failed campaigns, and platform fee collection on successful campaigns.

## Overview

This smart contract implements a fully decentralized crowdfunding platform where creators can launch campaigns with defined funding goals and deadlines. Contributors back campaigns with STX tokens, and funds are automatically distributed based on campaign outcomes. Failed campaigns trigger automatic refund eligibility for all contributors.

## Key Features

- **Campaign Creation**: Creators can launch campaigns with custom titles, descriptions, funding goals, and durations
- **Flexible Contributions**: Users can back campaigns with any amount of STX
- **Automatic Fund Management**: Successful campaigns release funds to creators minus platform fees
- **Refund Mechanism**: Failed campaigns allow contributors to claim full refunds
- **Platform Fee System**: Configurable fee structure (default 2.5%) on successful campaigns
- **Contribution Tracking**: Comprehensive tracking of user contributions and campaign statistics
- **Campaign Lifecycle Management**: Creators can cancel campaigns with zero contributions
- **Admin Controls**: Platform owner can adjust fees, durations, and pause campaigns in emergencies

## Contract Functions

### Public Functions

#### Campaign Management

**launch-campaign**
```clarity
(launch-campaign (title (string-ascii 100)) (description (string-ascii 500)) (goal uint) (duration uint))
```
Creates a new crowdfunding campaign. Returns the campaign ID.

Requirements:
- Funding goal must be greater than 0
- Duration must be between minimum and maximum configured blocks
- Title and description must be non-empty

**back-campaign**
```clarity
(back-campaign (campaign-id uint) (amount uint))
```
Contribute STX to an active campaign. Returns updated contribution total.

Requirements:
- Campaign must be active
- Campaign deadline must not have passed
- Contribution amount must be greater than 0

**claim-campaign-funds**
```clarity
(claim-campaign-funds (campaign-id uint))
```
Allows campaign creator to withdraw funds from a successful campaign. Returns payout amount.

Requirements:
- Caller must be campaign creator
- Campaign must have ended
- Funding goal must be met
- Funds not previously withdrawn

**claim-refund**
```clarity
(claim-refund (campaign-id uint))
```
Allows contributors to claim refunds from failed campaigns. Returns refund amount.

Requirements:
- Campaign must have ended
- Funding goal must not be met
- Caller must have contributed to the campaign

**terminate-campaign**
```clarity
(terminate-campaign (campaign-id uint))
```
Allows creator to cancel a campaign with zero contributions.

Requirements:
- Caller must be campaign creator
- Campaign must have no contributions
- Campaign must still be active

### Read-Only Functions

**get-campaign-details**
```clarity
(get-campaign-details (campaign-id uint))
```
Returns complete campaign information including creator, title, description, goal, deadline, funds raised, and status.

**get-contributor-amount**
```clarity
(get-contributor-amount (campaign-id uint) (contributor principal))
```
Returns the amount a specific contributor has backed for a campaign.

**get-user-lifetime-contribution-total**
```clarity
(get-user-lifetime-contribution-total (user principal))
```
Returns the total amount a user has contributed across all campaigns.

**get-campaigns-backed-by-user**
```clarity
(get-campaigns-backed-by-user (user principal))
```
Returns list of all campaign IDs a user has backed.

**get-all-campaign-contributors**
```clarity
(get-all-campaign-contributors (campaign-id uint))
```
Returns list of all contributors to a specific campaign.

**check-funding-goal-reached**
```clarity
(check-funding-goal-reached (campaign-id uint))
```
Returns true if campaign has met its funding goal.

**check-campaign-period-concluded**
```clarity
(check-campaign-period-concluded (campaign-id uint))
```
Returns true if campaign deadline has passed.

**check-refunds-claimable**
```clarity
(check-refunds-claimable (campaign-id uint))
```
Returns true if refunds are available for a campaign.

**get-total-campaigns-count**
```clarity
(get-total-campaigns-count)
```
Returns the total number of campaigns created.

**get-current-platform-fee-rate**
```clarity
(get-current-platform-fee-rate)
```
Returns current platform fee in basis points.

**compute-platform-fee**
```clarity
(compute-platform-fee (amount uint))
```
Calculates platform fee for a given amount.

**get-comprehensive-campaign-status**
```clarity
(get-comprehensive-campaign-status (campaign-id uint))
```
Returns detailed campaign status including active, ended, goal-met, success, and refundable flags.

### Admin Functions

**update-platform-fee-rate**
```clarity
(update-platform-fee-rate (new-fee-basis-points uint))
```
Updates the platform fee rate. Maximum 10% (1000 basis points).

**configure-minimum-duration**
```clarity
(configure-minimum-duration (new-minimum-blocks uint))
```
Sets the minimum allowed campaign duration in blocks.

**configure-maximum-duration**
```clarity
(configure-maximum-duration (new-maximum-blocks uint))
```
Sets the maximum allowed campaign duration in blocks.

**emergency-pause**
```clarity
(emergency-pause (campaign-id uint))
```
Immediately pauses any active campaign in case of emergency.

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-OWNER-ONLY | Action restricted to contract owner |
| u101 | ERR-NOT-FOUND | Campaign or data not found |
| u102 | ERR-UNAUTHORIZED-ACCESS | Caller not authorized for action |
| u103 | ERR-ALREADY-EXISTS | Resource already exists |
| u104 | ERR-INVALID-AMOUNT | Invalid amount provided |
| u105 | ERR-CAMPAIGN-ENDED | Campaign has already ended |
| u106 | ERR-CAMPAIGN-NOT-ENDED | Campaign has not ended yet |
| u107 | ERR-GOAL-NOT-MET | Funding goal not reached |
| u108 | ERR-GOAL-ALREADY-MET | Funding goal already met |
| u109 | ERR-ALREADY-WITHDRAWN | Funds already withdrawn |
| u110 | ERR-NO-CONTRIBUTIONS | No contributions found |
| u111 | ERR-REFUND-NOT-AVAILABLE | Refund not available |
| u112 | ERR-INVALID-DEADLINE | Invalid campaign deadline |
| u113 | ERR-CAMPAIGN-ACTIVE | Campaign is still active |
| u114 | ERR-TRANSFER-FAILED | Token transfer failed |

## Configuration Constants

| Constant | Value | Description |
|----------|-------|-------------|
| basis-points-denominator | 10000 | Denominator for fee calculations |
| maximum-fee-percentage | 1000 | Maximum fee (10%) |
| default-platform-fee | 250 | Default fee (2.5%) |
| blocks-per-day-approximate | 144 | Approximate blocks per day |
| blocks-per-year-approximate | 52560 | Approximate blocks per year |
| max-contributors-per-campaign | 500 | Maximum contributors per campaign |
| max-campaigns-per-contributor | 100 | Maximum campaigns per user |