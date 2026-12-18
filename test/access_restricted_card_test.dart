import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:quickboom_crm_customer/shared/widgets/auth/access_restricted_dialog.dart';

void main() {
  testWidgets('customer restriction never shows the workforce-only badge', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AccessRestrictedCard(
          title: 'Account Not Eligible',
          message: 'Your account is not activated yet.',
          onTryAnotherAccount: () {},
        ),
      ),
    ));
    expect(find.text('Account Not Eligible'), findsOneWidget);
    expect(find.textContaining('Workforce'), findsNothing);
  });
}
