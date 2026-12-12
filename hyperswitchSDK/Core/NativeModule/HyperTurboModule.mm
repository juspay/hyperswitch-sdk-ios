//
//  HyperTurboModule.mm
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

@interface HyperModule : NativeHyperModuleSpecBase <NativeHyperModuleSpec, HyperModuleShim>
@end

@implementation HyperModule {
  HyperModuleImpl *_impl;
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

#pragma mark - HyperModuleShim

- (void)attachImpl:(HyperModuleImpl *)impl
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

- (void)emitEventWithName:(NSString *)name payload:(NSDictionary<NSString *, id> *)payload
{
  if (!_eventEmitterCallback) {
    return;
  }
  if ([name isEqualToString:@"confirm"]) {
    [self emitConfirm:payload];
  } else if ([name isEqualToString:@"widget"]) {
    [self emitWidget:payload];
  } else if ([name isEqualToString:@"confirmEC"]) {
    [self emitConfirmEC:payload];
  }
}

#pragma mark - NativeHyperModuleSpec

- (void)launchApplePay:(NSString *)requestObj callback:(RCTResponseSenderBlock)callback
{
  [_impl launchApplePay:requestObj callback:callback];
}

- (void)startApplePay:(NSString *)requestObj callback:(RCTResponseSenderBlock)callback
{
  [_impl startApplePay:requestObj callback:callback];
}

- (void)presentApplePay:(NSString *)requestObj callback:(RCTResponseSenderBlock)callback
{
  [_impl presentApplePay:requestObj callback:callback];
}

- (void)launchGPay:(NSString *)requestObj callback:(RCTResponseSenderBlock)callback
{
  [_impl launchGPay:requestObj callback:callback];
}

- (void)exitPaymentsheet:(NSInteger)rootTag
                  result:(JS::NativeHyperModule::PaymentExitResult &)result
                   reset:(BOOL)reset
{
  [_impl exitPaymentsheet:@(rootTag)
                    status:result.status()
                      type:result.type()
                      code:result.code()
                   message:result.message()
                     reset:reset];
}

- (void)exitPaymentMethodManagement:(NSInteger)rootTag result:(NSString *)result reset:(BOOL)reset
{
  [_impl exitPaymentMethodManagement:@(rootTag) result:result reset:reset];
}

- (void)exitWidgetPaymentsheet:(NSInteger)rootTag
                        result:(JS::NativeHyperModule::PaymentExitResult &)result
                         reset:(BOOL)reset
{
  [_impl exitWidgetPaymentsheet:@(rootTag)
                          status:result.status()
                            type:result.type()
                            code:result.code()
                         message:result.message()
                           reset:reset];
}

- (void)exitWidget:(JS::NativeHyperModule::PaymentExitResult &)result widgetType:(NSString *)widgetType
{
  [_impl exitWidget:result.status() code:result.code() message:result.message() widgetType:widgetType];
}

- (void)exitCardForm:(NSString *)result
{
  [_impl exitCardForm:result];
}

- (void)onAddPaymentMethod:(NSString *)data
{
  [_impl onAddPaymentMethod:data];
}

- (void)updateWidgetHeight:(NSInteger)height
{
  [_impl updateWidgetHeight:@(height)];
}

- (void)notifyWidgetPaymentResult:(NSInteger)rootTag result:(JS::NativeHyperModule::PaymentExitResult &)result
{
  [_impl notifyWidgetPaymentResult:@(rootTag)
                             status:result.status()
                               type:result.type()
                               code:result.code()
                            message:result.message()];
}

- (void)emitPaymentEvent:(NSInteger)rootTag eventType:(NSString *)eventType payload:(NSDictionary *)payload
{
  [_impl emitPaymentEvent:@(rootTag) eventType:eventType payload:payload];
}

- (void)emitMessageAction:(NSInteger)rootTag
              paymentMethod:(NSString *)paymentMethod
          paymentMethodType:(NSString *)paymentMethodType
                      index:(NSInteger)index
                       text:(NSString *)text
{
  [_impl emitMessageAction:@(rootTag)
             paymentMethod:paymentMethod
         paymentMethodType:paymentMethodType
                     index:@(index)
                      text:text];
}

- (void)onUpdateIntentEvent:(NSInteger)rootTag
                  eventType:(NSString *)eventType
                     result:(JS::NativeHyperModule::PaymentExitResult &)result
{
  NSNumber *attempt = result.attempt().has_value() ? @((NSInteger)result.attempt().value()) : nil;
  [_impl onUpdateIntentEvent:@(rootTag) eventType:eventType status:result.status() code:result.code() message:result.message() attempt:attempt];
}

- (void)onPaymentConfirmButtonClick:(NSInteger)rootTag
                            payload:(NSString *)payload
                           callback:(RCTResponseSenderBlock)callback
{
  [_impl onPaymentConfirmButtonClick:@(rootTag) payload:payload callback:callback];
}

- (void)openIframeBridge:(NSString *)url timeoutMs:(NSInteger)timeoutMs callback:(RCTResponseSenderBlock)callback
{
  [_impl openIframeBridge:url timeoutMs:@(timeoutMs) callback:callback];
}

- (std::shared_ptr<facebook::react::TurboModule>)getTurboModule:
    (const facebook::react::ObjCTurboModule::InitParams &)params
{
  if (_impl == nil) {
    // Every exported module class resolves in every React host. Only the payments host
    // attaches this module's implementation; elsewhere its methods do nothing.
    RCTLogWarn(@"[Hyperswitch] HyperModule was requested from a React host that does not serve it; calls to it are ignored.");
  }
  return std::make_shared<facebook::react::NativeHyperModuleSpecJSI>(params);
}

@end
