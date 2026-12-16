# Card Form demo for iOS

A small native app that uses the released Hyperswitch Card Form SDK: the `HyperswitchPaymentMethods`
product of the [`hyperswitch-sdk-ios-spm`](https://github.com/juspay/hyperswitch-sdk-ios-spm) Swift
package, from version 1.0.0. It follows the guide
[iOS with REST API Integration](https://docs.hyperswitch.io/integration-guide/payment-experience/payment-methods-sdk/mobile/ios/ios-with-rest-api-integration)
step by step.

It has two flows: **Save a card**, and **CVC for a saved card**. Both stop at the token. No payment is
confirmed and no money moves. Each screen has a **What happened** sheet with the server calls, the SDK
events, the `tokenize()` result and the request your server would send next. Secrets, tokens and ids
are masked there.

## Run it

You need Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen), Node.js 20.6 or later, and a
Hyperswitch **sandbox** account with the vault enabled for its profile.

1. Start the server. It listens on `http://localhost:5391`.

   ```sh
   cd server
   cp .env.example .env    # fill in the API key and the profile id
   npm install
   node --env-file=.env server.js
   ```

2. Give the app its publishable key and profile id. Never put the secret API key here.

   ```sh
   cp Config.example.xcconfig Config.xcconfig    # fill in both values
   xcodegen generate
   open CardFormDemo.xcodeproj
   ```

3. Run the `CardFormDemo` scheme on a simulator. The app calls `localhost`, so a real device cannot
   reach the server.

Test card: `4242 4242 4242 4242`, any future date, any CVC. The name is optional.

## The saved-card list

The CVC screen needs a customer who already has a saved card. A card is listed only after a
confirmed payment that sent `customer_acceptance`, and this demo never confirms. Set such a customer with `DEMO_CUSTOMER_ID` in the server's `.env` (see
`server/.env.example`). With a new customer, the screen shows its empty state.

## Where is what

**Everything you need to copy is in [`CardFormDemo/CardFormIntegration.swift`](CardFormDemo/CardFormIntegration.swift).**
It is the only file that creates and calls the SDK, and it follows the order of the guide:

| Part of `CardFormIntegration.swift` | Guide section |
| --- | --- |
| Keys and the `Hyperswitch` instance | 2.2 Initialize the SDK |
| `SessionVaultDetails`, `toVaultDetails`, `sessionConfiguration` | 2.3 Session options, Vault providers |
| `showCardForm` | 2.4 Save a card |
| `showCvcForm`, `updateCvcField` | 2.5 Re-collect CVC for a saved card |
| `keep`, `listen` | Events, and the Customization page |
| `tokenize`, `release`, `needsNewSession` | 3. Handle results and errors |
| `CardForm.Appearance.checkout` | Appearance |

The rest belongs to the demo:

| File | What it does |
| --- | --- |
| `server/server.js` | Your server: section 1 of the guide |
| `project.yml` | The Swift package: section 2.1 |
| `SaveCardViewController.swift`, `SavedCardCvcViewController.swift` | The two screens |
| `MerchantServer.swift` | The HTTP calls to the server |
| `Report.swift`, `ReportView.swift` | The "What happened" sheet |
| `CardScreenView.swift`, `Notice.swift`, `HomeViewController.swift` | Layout and texts |

## One difference from the guide

The guide's server calls `POST /v1/payment-method-sessions`, which does not return `vault_details`
today. This server calls `POST /payments` with the header `X-Integration-Type: server` instead. The
payment is created but never confirmed. The app still gets the reply that the guide describes:
`{ "vault_details": … }`.
