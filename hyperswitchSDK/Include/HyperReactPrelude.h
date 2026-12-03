//
//  HyperReactPrelude.h
//  Hyperswitch
//
//  Created by Harshit Srivastava on 26/09/26.
//
//  Imported by the SDK's ObjC++ (TurboModules, Fabric views) ahead of its framework's generated
//  <Module>-Swift.h, which names these system and React types without importing them. Compiled
//  as one module (as the React Native wrapper does), that header also carries the React Native
//  host plumbing's classes, hence the surface header.
//

#import <PassKit/PassKit.h>
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>
#import <React/RCTBridge.h>
#import <React/RCTSurfaceDelegate.h>
// Prebuilt React Native and framework builds spell the module's headers with an underscore (the
// header Swift's `import React_RCTAppDelegate` reads); static builds from source with a hyphen.
#if __has_include(<React_RCTAppDelegate/RCTDefaultReactNativeFactoryDelegate.h>)
#import <React_RCTAppDelegate/RCTDefaultReactNativeFactoryDelegate.h>
#else
#import <React-RCTAppDelegate/RCTDefaultReactNativeFactoryDelegate.h>
#endif
