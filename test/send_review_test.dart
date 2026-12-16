import 'dart:async';
import 'package:chainvault/core/wallet.dart';
import 'package:chainvault/features/transfers/send_dialog.dart';
import 'package:chainvault/features/transfers/transfer_review.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class PreviewService extends ChainService {
  PreviewService() : super(Chain.all.first);
  final pending = Completer<TransferQuote>();
  int broadcasts = 0;
  @override
  Future<BigInt> balance(String address) async => BigInt.from(100000000);
  @override
  Future<TransferQuote> quote(String from, String to, BigInt amount) =>
      pending.future;
  @override
  Future<String> send(
    String secret,
    String to,
    BigInt amount,
    TransferQuote quote,
  ) async {
    broadcasts++;
    return 'hash';
  }
}

void main() {
  Future<void> open(WidgetTester tester, PreviewService service) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ShadApp(
        home: Scaffold(
          body: Center(
            child: SendDialog(
              account: const Account(
                'My wallet',
                'T9yD14Nj9j7xAB4dbGeiX9h8unkKHxuWwb',
                true,
                Family.tron,
              ),
              chain: Chain.all.first,
              store: WalletStore(),
              service: service,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final inputs = find.byType(ShadInput);
    await tester.enterText(inputs.at(0), 'T9yD14Nj9j7xAB4dbGeiX9h8unkKHxuWwb');
    await tester.enterText(inputs.at(1), '10');
    await tester.tap(find.text('预览交易'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets(
    'Confirmation appears immediately while fees load; sending stays disabled',
    (tester) async {
      final service = PreviewService();
      await open(tester, service);
      expect(find.byType(TransferReview), findsOneWidget);
      expect(find.text('10 TRX'), findsOneWidget);
      expect(find.text('转出账户'), findsOneWidget);
      expect(find.text('接收账户'), findsOneWidget);
      expect(find.text('正在模拟交易并查询手续费…'), findsOneWidget);
      final estimatingButton = tester.widget<ShadButton>(
        find.widgetWithText(ShadButton, '估算中…'),
      );
      expect(estimatingButton.onPressed, isNull);
      service.pending.complete(
        TransferQuote(BigInt.one, BigInt.from(1000), BigInt.from(100000000)),
      );
      await tester.pumpAndSettle();
      expect(find.text('确认并发送'), findsOneWidget);
      expect(find.text('0.001 TRX'), findsOneWidget);
      expect(service.broadcasts, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'Editing during an estimate prevents its late result changing the form',
    (tester) async {
      final service = PreviewService();
      await open(tester, service);
      await tester.tap(find.text('修改'));
      await tester.pumpAndSettle();
      service.pending.complete(
        TransferQuote(BigInt.one, BigInt.one, BigInt.from(100)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TransferReview), findsNothing);
      expect(find.text('预览交易'), findsOneWidget);
      expect(service.broadcasts, 0);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'A failed estimate keeps transfer details visible and allows retry',
    (tester) async {
      final service = PreviewService();
      await open(tester, service);
      service.pending.completeError(StateError('查询服务正在限流'));
      await tester.pumpAndSettle();
      expect(find.text('10 TRX'), findsOneWidget);
      expect(find.text('查询服务正在限流'), findsOneWidget);
      expect(find.text('重试费用估算'), findsOneWidget);
      expect(find.text('确认并发送'), findsNothing);
      expect(service.broadcasts, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
