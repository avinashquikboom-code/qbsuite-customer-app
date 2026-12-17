import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickboom_crm_customer/roles/customer/models/customer_plan_entry.dart';
import 'package:quickboom_crm_customer/roles/customer/widgets/customer_plan_entry_card.dart';

Map<String, dynamic> json(Map<String, dynamic> over) => {
  'key': 'sub-1',
  'entryType': 'SUBSCRIPTION',
  'subscriptionId': 1,
  'planName': 'Growth',
  'features': ['12 Reels', 'Ads'],
  'source': 'POS',
  'sourceLabel': 'POS',
  'invoiceNo': 'INV-5',
  'purchaseDate': '2026-12-01T00:00:00.000Z',
  'totalAmount': 1180,
  'paidAmount': 1180,
  'balanceAmount': 0,
  'paymentStatus': 'PAID',
  'subscriptionStatus': 'ACTIVE',
  'isActive': true,
  'startDate': '2026-12-01T00:00:00.000Z',
  'endDate': '2027-01-01T00:00:00.000Z',
  'canPayNow': false,
  'canRetryPayment': false,
  'payAction': null,
  'receipts': [{}],
  ...over,
};

Future<void> pump(WidgetTester t, CustomerPlanEntry e, {VoidCallback? onPay}) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  await t.pumpWidget(
    MaterialApp(home: Scaffold(body: SingleChildScrollView(child: CustomerPlanEntryCard(entry: e, onPay: onPay, onDownloadReceipt: (_) {})))),
  );
}

void main() {
  testWidgets('paid POS plan shows PAID + ACTIVE and no Pay Now', (t) async {
    await pump(t, CustomerPlanEntry.fromJson(json({})));
    expect(find.text('PAID'), findsOneWidget);
    expect(find.text('ACTIVE'), findsOneWidget);
    expect(find.text('₹1,180'), findsWidgets);
    expect(find.textContaining('Pay Now'), findsNothing);
  });

  testWidgets('partially paid plan shows balance and Pay Now for the server amount', (t) async {
    var tapped = false;
    await pump(
      t,
      CustomerPlanEntry.fromJson(json({
        'paymentStatus': 'PARTIALLY_PAID',
        'subscriptionStatus': 'PENDING_PAYMENT',
        'isActive': false,
        'paidAmount': 500,
        'balanceAmount': 680,
        'nextDueDate': '2026-12-26T00:00:00.000Z',
        'nextDueAmount': 680,
        'payments': [
          {'id': 'ph-1', 'receiptId': 'POS-5-1', 'amount': 500, 'date': '2026-12-02T00:00:00.000Z', 'method': 'UPI', 'status': 'SUCCESS'},
          {'id': 'ph-2', 'amount': 680, 'date': '2026-12-03T00:00:00.000Z', 'method': 'RAZORPAY', 'status': 'FAILED'},
        ],
        'canPayNow': true,
        'payAction': {'type': 'BALANCE', 'amount': 680},
      })),
      onPay: () => tapped = true,
    );
    expect(find.text('PARTIALLY PAID'), findsOneWidget);
    expect(find.text('AWAITING PAYMENT'), findsOneWidget);
    expect(find.text('Next Payment Date'), findsOneWidget);
    expect(find.text('50% paid'), findsNothing); // 500/1180 -> 42%
    expect(find.text('42% paid'), findsOneWidget);
    expect(find.text('Payment history (2)'), findsOneWidget);
    await t.tap(find.text('Payment history (2)'));
    await t.pumpAndSettle();
    expect(find.text('Failed'), findsOneWidget);
    expect(find.byTooltip('Download receipt'), findsOneWidget); // only the successful payment has a receipt
    await t.tap(find.text('Pay Remaining Amount ₹680'), warnIfMissed: false);
    expect(tapped, isTrue);
  });

  testWidgets('cancelled plan is historical with no payment action', (t) async {
    await pump(t, CustomerPlanEntry.fromJson(json({'subscriptionStatus': 'CANCELLED', 'isActive': false, 'paymentStatus': 'PAYMENT_PENDING', 'balanceAmount': 0})));
    expect(find.text('CANCELLED'), findsOneWidget);
    expect(find.textContaining('Pay Now'), findsNothing);
  });
}
