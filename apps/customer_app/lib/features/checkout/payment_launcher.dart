import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import '../orders/models.dart';

enum PaymentLaunchOutcome { notAvailable, completed, cancelled, failed }

class PaymentLaunchResult {
  const PaymentLaunchResult(this.outcome, [this.message]);
  final PaymentLaunchOutcome outcome;
  final String? message;
}

/// Opens the payment provider's checkout widget (Razorpay Standard Checkout). The app NEVER marks anything paid: "completed" only means the
/// provider's widget reported a submission. The order becomes "paid" when the backend receives Razorpay's verified webhook, and the app then
/// just polls the payment status.
abstract class PaymentLauncher {
  Future<PaymentLaunchResult> launch(
    BuildContext context, {
    required Payment payment,
    required Map<String, dynamic> clientPayload,
  });
}

/// Used when the backend payload names no supported provider (or in tests): says so honestly instead of simulating success.
class UnavailablePaymentLauncher implements PaymentLauncher {
  const UnavailablePaymentLauncher();
  @override
  Future<PaymentLaunchResult> launch(
    BuildContext context, {
    required Payment payment,
    required Map<String, dynamic> clientPayload,
  }) async => const PaymentLaunchResult(PaymentLaunchOutcome.notAvailable);
}

/// Razorpay Standard Checkout via the `razorpay_flutter` SDK. `clientPayload` comes from the backend and holds only public values
/// (key id, Razorpay order id, amount in paise, currency); the key secret never reaches the app.
class RazorpayPaymentLauncher implements PaymentLauncher {
  RazorpayPaymentLauncher({
    this.merchantName = 'My Cycle Clinic',
    Razorpay Function()? razorpayFactory,
  }) : _factory = razorpayFactory ?? Razorpay.new;

  final String merchantName;
  final Razorpay Function() _factory;

  @override
  Future<PaymentLaunchResult> launch(
    BuildContext context, {
    required Payment payment,
    required Map<String, dynamic> clientPayload,
  }) async {
    final key = clientPayload['key_id'];
    final orderId = clientPayload['order_id'];
    final amount = clientPayload['amount'];
    if (key is! String ||
        key.isEmpty ||
        orderId is! String ||
        orderId.isEmpty ||
        amount is! num) {
      return const PaymentLaunchResult(
        PaymentLaunchOutcome.failed,
        'The payment could not be started. Please try again.',
      );
    }
    final completer = Completer<PaymentLaunchResult>();
    final razorpay = _factory();
    void finish(PaymentLaunchResult r) {
      if (!completer.isCompleted) completer.complete(r);
    }

    razorpay.on(
      Razorpay.EVENT_PAYMENT_SUCCESS,
      (PaymentSuccessResponse r) =>
          finish(const PaymentLaunchResult(PaymentLaunchOutcome.completed)),
    );
    razorpay.on(Razorpay.EVENT_PAYMENT_ERROR, (PaymentFailureResponse r) {
      // code 0 (PAYMENT_CANCELLED) = the customer closed the widget; anything else is a real failure
      if (r.code == Razorpay.PAYMENT_CANCELLED) {
        finish(const PaymentLaunchResult(PaymentLaunchOutcome.cancelled));
      } else {
        finish(
          PaymentLaunchResult(
            PaymentLaunchOutcome.failed,
            (r.message?.trim().isNotEmpty ?? false)
                ? r.message
                : 'The payment did not go through.',
          ),
        );
      }
    });
    // An external wallet (e.g. Paytm) takes the customer out of the app; its outcome arrives by webhook, so treat it as submitted.
    razorpay.on(
      Razorpay.EVENT_EXTERNAL_WALLET,
      (ExternalWalletResponse r) =>
          finish(const PaymentLaunchResult(PaymentLaunchOutcome.completed)),
    );

    try {
      razorpay.open({
        'key': key,
        'order_id': orderId,
        'amount': amount,
        'currency': clientPayload['currency'] ?? 'INR',
        'name': merchantName,
        'description': 'Order payment',
        'timeout': 600,
        'theme': {'color': '#0B6E5C'},
      });
      return await completer.future;
    } catch (_) {
      return const PaymentLaunchResult(
        PaymentLaunchOutcome.failed,
        'The payment window could not be opened.',
      );
    } finally {
      razorpay.clear();
    }
  }
}

/// Picks the launcher for the provider the backend reported in `client_payload.provider`.
class ProviderPaymentLauncher implements PaymentLauncher {
  ProviderPaymentLauncher({PaymentLauncher? razorpay})
    : _razorpay = razorpay ?? RazorpayPaymentLauncher();
  final PaymentLauncher _razorpay;

  @override
  Future<PaymentLaunchResult> launch(
    BuildContext context, {
    required Payment payment,
    required Map<String, dynamic> clientPayload,
  }) {
    final provider = (clientPayload['provider'] ?? payment.provider)
        ?.toString()
        .toLowerCase();
    if (provider == 'razorpay') {
      return _razorpay.launch(
        context,
        payment: payment,
        clientPayload: clientPayload,
      );
    }
    return const UnavailablePaymentLauncher().launch(
      context,
      payment: payment,
      clientPayload: clientPayload,
    );
  }
}

final paymentLauncherProvider = Provider<PaymentLauncher>(
  (ref) => ProviderPaymentLauncher(),
);
