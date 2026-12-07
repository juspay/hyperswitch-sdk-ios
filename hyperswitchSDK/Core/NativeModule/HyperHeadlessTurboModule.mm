//
//  HyperHeadlessTurboModule.mm
//  Hyperswitch
//
//  Created by Harshit Srivastava on 01/08/26.
//

#import <React/RCTBridgeModule.h>
#import <React/RCTLog.h>
#import <React/RCTFabricSurface.h>
#import <React/RCTSurfacePresenter.h>
#import <React/RCTSurfacePresenterStub.h>
#import <React/RCTSurfaceView.h>

#if __has_include(<ReactCodegen/HyperswitchClientCoreSpec/HyperswitchClientCoreSpec.h>)
#import <ReactCodegen/HyperswitchClientCoreSpec/HyperswitchClientCoreSpec.h>
#else
#import "HyperswitchClientCoreSpec/HyperswitchClientCoreSpec.h"
#endif

#import "HyperReactPrelude.h"
#import "Hyperswitch-Swift.h"

@interface HyperHeadless : NativeHyperHeadlessSpecBase <NativeHyperHeadlessSpec, HyperHeadlessShim>
@end

@implementation HyperHeadless {
  HyperHeadlessImpl *_impl;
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

#pragma mark - HyperHeadlessShim

- (void)attachImpl:(HyperHeadlessImpl *)impl
{
  _impl = impl;
}

- (UIView *)viewForRootTag:(NSNumber *)rootTag
{
  return [[_surfacePresenter surfaceForRootTag:rootTag.intValue] view];
}

- (id)surfaceForRootTag:(NSNumber *)rootTag
{
  return [_surfacePresenter surfaceForRootTag:rootTag.intValue];
}

#pragma mark - NativeHyperHeadlessSpec

- (void)getPaymentSession:(NSInteger)rootTag
        paymentIntentData:(NSDictionary *)paymentIntentData
     defaultPaymentMethod:(NSDictionary *)defaultPaymentMethod
      savedPaymentMethods:(NSArray *)savedPaymentMethods
                 callback:(RCTResponseSenderBlock)callback
{
  [_impl getPaymentSession:@(rootTag)
         paymentIntentData:paymentIntentData
      defaultPaymentMethod:defaultPaymentMethod
       savedPaymentMethods:savedPaymentMethods
                  callback:callback];
}

- (void)updateWalletSupport:(NSInteger)rootTag isSupported:(BOOL)isSupported
{
  [_impl updateWalletSupport:@(rootTag) isSupported:isSupported];
}

- (void)exitHeadless:(NSInteger)rootTag result:(JS::NativeHyperHeadless::PaymentExitResult &)result
{
  [_impl exitHeadless:@(rootTag) status:result.status() type:result.type() code:result.code() message:result.message()];
}

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:
    (const facebook::react::ObjCTurboModule::InitParams &)params
{
  if (_impl == nil) {
    // Every exported module class resolves in every React host. Only the payments host
    // attaches this module's implementation; elsewhere its methods do nothing.
    RCTLogWarn(@"[Hyperswitch] HyperHeadless was requested from a React host that does not serve it; calls to it are ignored.");
  }
  return std::make_shared<facebook::react::NativeHyperHeadlessSpecJSI>(params);
}

@end
