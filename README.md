# Hyperswitch iOS SDK

## Usage

Add the package with Swift Package Manager (Xcode: File > Add Package Dependencies…). It needs
iOS 15.1 or later and Xcode 27.1 or later:

```swift
.package(url: "https://github.com/juspay/hyperswitch-sdk-ios-spm", from: "1.0.0")
```

Then add the products your app uses and import the SDK you use: `import Hyperswitch` or
`import HyperswitchPaymentMethods`.

| Product | Adds |
| :-- | :-- |
| `Hyperswitch` | Payment sheet, widgets, headless payments | 
| `HyperswitchPaymentMethods` | Card form and card fields for tokenization  |
| `HyperswitchScanCard` | Card scanning | 
| `HyperswitchNetcetera3DS` | Netcetera 3DS | 
| `HyperswitchSentry` | Crashlytics |
<!-- | `HyperswitchPayPal` | PayPal |  -->
<!-- | `HyperswitchAirborne` | Over-the-air updates of the SDK's JavaScript | -->

## License

- [Hyperswitch iOS SDK License](LICENSE)

## Development

This repository is the `ios` submodule of
[hyperswitch-client-core](https://github.com/juspay/hyperswitch-client-core), which holds the
JavaScript. From the client-core checkout (after `yarn install`):

```shell
ios/frameworkgen/build.sh bootstrap   # generates Hyperswitch.xcodeproj, runs pod install and codegen
open ios/Hyperswitch.xcworkspace
```

The demo app and its App Clip link the SDK frameworks exactly as a merchant app links the released
ones. [frameworkgen/products.yml](frameworkgen/products.yml) lists the frameworks and products:

| Framework | Sources | Builds on |
| :-- | :-- | :-- |
| `HyperswitchShared` | `hyperswitchSDK/Shared` | |
| `HyperswitchReactNative` | `hyperswitchSDK/ReactNative`, React Native, codegen, the packages every SDK's JS uses | Shared |
| `Hyperswitch` | `hyperswitchSDK/Core` | ReactNative |
| `HyperswitchPaymentMethods` | `hyperswitchSDK/PaymentMethods` | ReactNative |
<!-- | `HyperswitchPaymentMethodManagement` | `hyperswitchSDK/PaymentMethodManagement` | ReactNative | -->
<!-- | `HyperswitchAirbornePlugin` | `hyperswitchSDK/Plugins/Airborne` | Shared | -->
<!-- | `HyperswitchLite` | `hyperswitchSDK/CoreLite` | Shared | -->
<!-- | `HyperswitchLiteScanCard` | `hyperswitchSDK/LitePlugins/ScanCard` | Lite | -->
<!-- | `HyperswitchAuthentication` | `hyperswitchSDK/AuthenticationModule` | Shared | -->
<!-- | `HyperswitchAuthenticationNetcetera3DS` | `hyperswitchSDK/AuthenticationProviders/Netcetera3DS` | Authentication | -->
<!-- | `HyperswitchAuthenticationTrident3DS` | `hyperswitchSDK/AuthenticationProviders/Trident3DS` | Authentication | -->

## Code Formatting

This project uses [swift-format](https://github.com/swiftlang/swift-format) to enforce consistent code style. Before committing, install and run it with:

```shell
brew install swift-format
swift-format format -i -r .
```
