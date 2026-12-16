import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../core/address_book.dart';
import '../../core/wallet.dart';
import '../../shared/theme_context.dart';

class TransactionDialog extends StatefulWidget {
  const TransactionDialog({
    super.key,
    required this.service,
    required this.transaction,
    required this.accounts,
  });
  final ChainService service;
  final Map<String, dynamic> transaction;
  final List<Account> accounts;
  @override
  State<TransactionDialog> createState() => _TransactionDialogState();
}

class _TransactionDialogState extends State<TransactionDialog> {
  Chain get chain => widget.service.chain;
  String get hash => widget.transaction['hash'] as String;
  late Future<Map<String, String>> request = widget.service.transactionDetails(
    hash,
  );
  final names = <String, String>{};
  String keyFor(String address) =>
      chain.family == Family.evm ? address.toLowerCase() : address;

  @override
  void initState() {
    super.initState();
    for (final a in widget.accounts.where((a) => a.supportsChain(chain))) {
      names[keyFor(a.address)] = a.name;
    }
    loadContacts();
  }

  Future<void> loadContacts() async {
    try {
      final contacts = await AddressBookRepository().load();
      if (!mounted) return;
      setState(() {
        for (final a in contacts.where((a) => a.chainId == chain.id)) {
          names.putIfAbsent(keyFor(a.address), () => a.name);
        }
      });
    } catch (_) {
      // Contact names are optional. Keep the full addresses visible.
    }
  }

  Widget copyable(String value, String label) => Row(
    children: [
      Expanded(
        child: SelectableText(value, style: const TextStyle(fontSize: 13)),
      ),
      ShadButton.ghost(
        width: 30,
        height: 30,
        padding: EdgeInsets.zero,
        onPressed: () async {
          try {
            await Clipboard.setData(ClipboardData(text: value));
            if (!mounted) return;
            ShadSonner.of(context).show(ShadToast(title: Text('$label已复制')));
          } catch (_) {
            if (!mounted) return;
            ShadSonner.of(context)
                .show(const ShadToast.destructive(title: Text('复制失败，请重试')));
          }
        },
        child: Icon(
          LucideIcons.copy,
          size: 15,
          semanticLabel: '复制$label',
          color: context.palette.mutedForeground,
        ),
      ),
    ],
  );

  Widget label(String text) => Text(
    text,
    style: TextStyle(fontSize: 12, color: context.palette.mutedForeground),
  );
  Widget account(String title, String address) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      label(title),
      if (names[keyFor(address)] case final name?)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            name,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      copyable(address, '地址'),
    ],
  );

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, String>>(
    future: request,
    builder: (context, snapshot) {
      final loading = snapshot.connectionState != ConnectionState.done;
      final data = snapshot.data ?? const <String, String>{};
      final t = widget.transaction;
      final raw = data['状态'] ?? t['status']?.toString() ?? '待确认';
      final success = const {
        'SUCCESS',
        '已确认',
        '成功',
        'OK',
        'CONFIRMED',
        'FINALIZED',
      }.contains(raw.toUpperCase());
      final pending = const {
        '待确认',
        'PENDING',
        'PROCESSED',
        'UNCONFIRMED',
      }.contains(raw.toUpperCase());
      final failed = !pending && !success;
      final status = success
          ? '成功'
          : failed
          ? '失败'
          : '待确认';
      final palette = context.palette;
      final color = success
          ? palette.primary
          : failed
          ? palette.destructive
          : palette.mutedForeground;
      final token = t['tokenAddress'] as String?;
      final type = chain.family == Family.tron && token != null
          ? 'TRC20 通证转账'
          : t['assetId'] != null
          ? 'TRC10 通证转账'
          : t['amount'] != null
          ? '${t['symbol']} 转账'
          : data['交易类型'] ?? '交易';
      final from = t['from'] as String? ?? data['发送地址'];
      final to = t['to'] as String? ?? data['接收地址'];
      final incoming = t['incoming'] as bool?;
      final sign = incoming == null
          ? ''
          : incoming
          ? '+'
          : '-';
      final amount = t['amount'] == null
          ? data['金额']
          : '$sign${groupAmount(t['amount'].toString())} ${t['symbol']}';
      final time =
          data['交易时间'] ??
          DateTime.tryParse('${t['timestamp']}')
              ?.toLocal()
              .toString()
              .split('.')
              .first;
      final resources = [
        for (final unit in ['带宽', '能量'])
          if (data[unit] != null) '${groupAmount(data[unit]!)} $unit',
      ];
      final fields = {
        '网络': chain.name,
        '交易时间': ?time,
        if (data['手续费'] != null) '手续费': data['手续费']!,
        if (resources.isNotEmpty) '消耗资源': resources.join('    '),
        for (final k in ['区块高度', '区块高度（Slot）', '资产标识'])
          if (data[k] != null) k: data[k]!,
      };
      return ShadDialog(
        title: const Text('交易详情'),
        constraints: const BoxConstraints(maxWidth: 536),
        actions: [
          ShadButton.outline(
            onPressed: loading
                ? null
                : () => setState(
                    () => request = widget.service.transactionDetails(hash),
                  ),
            child: const Text('重新查询'),
          ),
          ShadButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .65,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  success
                      ? LucideIcons.circleCheck
                      : failed
                      ? LucideIcons.circleX
                      : LucideIcons.clock,
                  size: 40,
                  color: color,
                ),
                const SizedBox(height: 8),
                Text(
                  '$type · $status',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (amount != null)
                  SelectableText(
                    amount,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: !success
                          ? palette.mutedForeground
                          : incoming == false
                          ? palette.destructive
                          : palette.primary,
                    ),
                  ),
                if (failed && raw != '失败')
                  Text(
                    raw,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: color),
                  ),
                if (from != null || to != null)
                  Container(
                    margin: const EdgeInsets.only(top: 18),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: palette.muted,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      children: [
                        if (from != null) account('发送账户', from),
                        if (from != null && to != null)
                          Divider(color: palette.border, height: 20),
                        if (to != null) account('接收账户', to),
                      ],
                    ),
                  ),
                const SizedBox(height: 16),
                label('交易哈希'),
                copyable(hash, '交易哈希'),
                for (final e in fields.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Row(
                      children: [
                        label(e.key),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SelectableText(
                            e.value,
                            textAlign: TextAlign.end,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (token != null) ...[
                  const SizedBox(height: 14),
                  label('代币合约'),
                  copyable(token, '合约地址'),
                ],
                if (data['交易数据'] case final json?) ...[
                  label('交易数据'),
                  SelectableText(json),
                ],
                if (loading) ...[
                  const SizedBox(height: 14),
                  const ShadProgress(),
                ],
                if (snapshot.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      '链上详情查询失败，当前显示交易记录。请稍后重新查询。',
                      style: TextStyle(
                        color: palette.destructive,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
