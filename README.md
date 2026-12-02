# SweatBook

A workout tracker for iPhone, built with SwiftUI and SwiftData.

## Features

- **Plan** workouts and build an exercise and equipment library
- **Log sessions live**: big numbers, one-handed controls, rest timer; the session survives backgrounding and relaunch
- **Home**: weekly volume and recent history at a glance
- **Coach**: an optional AI coach powered by Claude (see [AI coach setup](#ai-coach-setup))
- **Profile and settings**: body details, units and the day your week starts

## Requirements

- Xcode 27 with the iOS 27 SDK
- iPhone or iPhone simulator running iOS 27

## Getting started

1. Clone the repo and open `Sweatbook.xcodeproj`.
2. Under **Signing & Capabilities**, select your own development team (and change the bundle identifier if needed).
3. Build and run the `Sweatbook` scheme.

## AI coach setup

The coach is set up for **Claude in Amazon Bedrock** by default, so you need an **Amazon Bedrock API key** to use it.

1. In the AWS console, enable access to the Anthropic Claude models in Amazon Bedrock in `us-east-1`. The app calls the `bedrock-runtime.us-east-1.amazonaws.com` endpoint.
2. Create a Bedrock API key in the Amazon Bedrock console.
3. In the app, open **Settings → Coach**, keep the provider set to **Bedrock**, and paste the key.

The key is stored in the iPhone's Keychain and is sent only to Amazon Bedrock when the coach answers. To use the Anthropic API directly instead, switch the provider to **Anthropic** and enter an Anthropic API key from console.anthropic.com.

The rest of the app works without a key.

## Project layout

| Path | Contents |
|---|---|
| `Sweatbook/App` | Sample data and UI-test launch setup |
| `Sweatbook/Data` | SwiftData models and persistence |
| `Sweatbook/Features` | One folder per screen or feature |
| `Sweatbook/DesignSystem` | Color, type, spacing tokens and shared components |
| `Sweatbook/Agent`, `Sweatbook/Coach` | The Claude-powered coach |
| `SweatbookTests` | Unit tests (Swift Testing) |
| `SweatbookUITests` | UI tests (XCUITest) |

Design rules live in [DESIGN.md](DESIGN.md) and the code tokens in [DESIGN-TOKENS.md](DESIGN-TOKENS.md).

## Tests

```sh
# Unit tests
xcodebuild test -scheme Sweatbook -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -only-testing:SweatbookTests

# UI tests, split across two simulators
scripts/ui-tests.sh

# Check that UI code uses design tokens only
scripts/check-tokens.sh
```
