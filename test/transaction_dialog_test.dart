import 'dart:async';

import 'package:chainvault/core/wallet.dart';
import 'package:chainvault/features/transfers/transaction_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ReceiptService extends ChainService {
  ReceiptService() : super(Chain.all.first);
  final receipt = Completer<Map<String, dynamic>>();
  @override
  Future<Map<String, dynamic>> tron(
    String path,
    Map<String, dynamic> data,
  ) async {
    if (path == 'gettransactioninfobyid') return receipt.future;
    return {
      'raw_data': {
        'contract': [
          {
            'type': 'TriggerSmartContract',
            'parameter': {'value': {}},
          },
        ],
      },
      'ret': [
        {'contractRet': 'SUCCESS'},
      ],
    };
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final failure in [false, true]) {
    testWidgets('Transfer summary before receipt, failure=$failure', (
      tester,
    ) async {
      final service = ReceiptService();
      addTearDown(service.dispose);
      final hash = 'a' * 64;
      await tester.pumpWidget(
        ShadApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ShadButton(
                onPressed: () => showShadDialog<void>(
                  context: context,
                  builder: (_) => TransactionDialog(
                    service: service,
                    accounts: const [
                      Account('钱包 A', 'sender', true, Family.tron),
                    ],
                    transaction: {
                      'hash': hash,
                      'tokenAddress': 'contract',
                      'from': 'sender',
                      'to': 'recipient',
                      'amount': '3500.000001',
                      'symbol': 'USDT',
                      'incoming': false,
                      'status': '待确认',
                    },
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('TRC20 通证转账 · 待确认'), findsOneWidget);
      expect(find.text('-3,500.000001 USDT'), findsOneWidget);
      expect(find.text('钱包 A'), findsOneWidget);
      expect(find.text('recipient'), findsOneWidget);
      expect(find.text(hash), findsOneWidget);
      expect(find.text('手续费'), findsNothing);
      if (failure) {
        service.receipt.completeError(StateError('offline'));
      } else {
        service.receipt.complete({
          'blockNumber': 123,
          'fee': 200000,
          'receipt': {'net_usage': 345, 'energy_usage_total': 64000},
        });
      }
      await tester.pumpAndSettle();
      if (failure) {
        expect(find.textContaining('查询失败'), findsOneWidget);
        expect(find.text('手续费'), findsNothing);
      } else {
        expect(find.text('TRC20 通证转账 · 成功'), findsOneWidget);
        expect(find.text('345 带宽    64,000 能量'), findsOneWidget);
        expect(find.text('0.2 TRX'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('关闭'));
      await tester.pumpAndSettle();
    });
  }
}
