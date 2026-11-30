//
//  HyperVaultRelayTurboModule.mm
//  Hyperswitch
//
//  Created by Pradeep Kumar on 22/10/26.
//

#import <React/RCTBridgeModule.h>
#import <React/RCTLog.h>
#import <React/RCTSurfacePresenter.h>
#import <React/RCTSurfacePresenterStub.h>

#if __has_include(<ReactCodegen/HyperswitchClientCoreSpec/HyperswitchClientCoreSpec.h>)
#import <ReactCodegen/HyperswitchClientCoreSpec/HyperswitchClientCoreSpec.h>
#else
#import "HyperswitchClientCoreSpec/HyperswitchClientCoreSpec.h"
#endif

#import "HyperReactPrelude.h"
#import "Hyperswitch-Swift.h"

@interface HyperVaultRelay : NativeHyperVaultRelaySpecBase <NativeHyperVaultRelaySpec, HyperVaultRelayShim>
@end

@implementation HyperVaultRelay {
  HyperVaultRelayImpl *_impl;
  __weak RCTSurfacePresenter *_surfacePresenter;
}

RCT_EXPORT_MODULE()

- (void)setSurfacePresenter:(id<RCTSurfacePresenterStub>)surfacePresenter
{
  _surfacePresenter = (RCTSurfacePresenter *)surfacePresenter;
}

+ (BOOL)requiresMainQueueSetup
{
  return YES;
}

- (dispatch_queue_t)methodQueue
{
  return dispatch_get_main_queue();
}

#pragma mark - HyperVaultRelayShim

- (void)attachImpl:(HyperVaultRelayImpl *)impl
{
  _impl = impl;
}

- (id)surfaceForRootTag:(NSNumber *)rootTag
{
  return [_surfacePresenter surfaceForRootTag:rootTag.intValue];
}

#pragma mark - NativeHyperVaultRelaySpec

- (void)openVaultForm:(NSInteger)rootTag descriptorJson:(NSString *)descriptorJson
{
  [_impl openVaultForm:@(rootTag) descriptorJson:descriptorJson];
}

- (void)tokenizeVaultForm:(NSInteger)rootTag
                   formId:(NSString *)formId
                  resolve:(RCTPromiseResolveBlock)resolve
                   reject:(RCTPromiseRejectBlock)reject
{
  if (_impl == nil) {
    resolve(@"{\"ok\":false,\"message\":\"No card form is open for this widget.\"}");
    return;
  }
  [_impl tokenizeVaultForm:@(rootTag) formId:formId resolve:^(NSString *reply) {
    resolve(reply);
  }];
}

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:
    (const facebook::react::ObjCTurboModule::InitParams &)params
{
  if (_impl == nil) {
    // Every exported module class resolves in every React host. Only the payments host
    // attaches this module's implementation; elsewhere its methods do nothing.
    RCTLogWarn(@"[Hyperswitch] HyperVaultRelay was requested from a React host that does not serve it; calls to it are ignored.");
  }
  return std::make_shared<facebook::react::NativeHyperVaultRelaySpecJSI>(params);
}

@end
