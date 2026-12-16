import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../core/wallet.dart';
import '../../core/token.dart';
import '../../core/token_transfer_quote.dart';
import '../../shared/theme_context.dart';
import '../../shared/widgets/logos.dart';
import '../../shared/widgets/token_logo.dart';

class TransferReview extends StatefulWidget {
  final Account account;
  final Chain chain;
  final TokenDefinition? token;
  final String recipient;
  final BigInt amount;
  final TransferQuote? quote;
  final bool estimating;
  const TransferReview({
    super.key,
    required this.account,
    required this.chain,
    required this.recipient,
    required this.amount,
    required this.quote,
    required this.estimating,
    this.token,
  });
  @override
  State<TransferReview> createState() => _TransferReviewState();
}

class _TransferReviewState extends State<TransferReview> {
  bool expanded = false;
  Widget address(String label, String address, String? name) => ShadCard(
    padding: const EdgeInsets.all(12),
    backgroundColor: context.palette.muted.withValues(alpha: .5),
    shadows: const [],
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        SelectableText(
          address,
          style: TextStyle(
            fontSize: 12,
            color: context.palette.mutedForeground,
          ),
        ),
        if (name != null) ...[
          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: context.palette.mutedForeground,
            ),
          ),
        ],
      ],
    ),
  );
  Widget row(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: context.palette.mutedForeground,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final token = widget.token;
    final symbol = token?.symbol ?? widget.chain.symbol;
    final q = widget.quote;
    final resources = q is TokenTransferQuote ? q : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Center(
          child: token == null
              ? ChainLogo(chain: widget.chain, size: 44)
              : TokenLogo(token: token, size: 44),
        ),
        const SizedBox(height: 12),
        Text(
          '${formatEther(widget.amount, token?.decimals ?? widget.chain.decimals)} $symbol',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 20),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: address(
                '转出账户',
                widget.account.address,
                widget.account.name,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 34),
              child: Icon(
                Icons.arrow_forward,
                size: 20,
                color: context.palette.mutedForeground,
              ),
            ),
            Expanded(child: address('接收账户', widget.recipient, null)),
          ],
        ),
        const SizedBox(height: 16),
        row('网络', '${widget.chain.name} 主网'),
        if (token != null) ...[
          const SizedBox(height: 8),
          Text(
            '代币合约 / Mint',
            style: TextStyle(
              fontSize: 12,
              color: context.palette.mutedForeground,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(token.address, style: const TextStyle(fontSize: 12)),
        ],
        const SizedBox(height: 20),
        const Text(
          '预估费用',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        ShadCard(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          shadows: const [],
          backgroundColor: context.palette.muted.withValues(alpha: .5),
          child: widget.estimating
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('正在模拟交易并查询手续费…', style: TextStyle(fontSize: 13)),
                    const SizedBox(height: 12),
                    const ShadProgress(minHeight: 4),
                  ],
                )
              : q == null
              ? const Text('尚未获得费用估算，请重试。', style: TextStyle(fontSize: 13))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (resources?.estimatedEnergy != null)
                      row('预计消耗能量', '${resources!.estimatedEnergy}'),
                    if (resources?.estimatedBandwidth != null)
                      row('预计消耗带宽', '≈ ${resources!.estimatedBandwidth}'),
                    if (resources?.availableEnergy != null)
                      row(
                        '当前可用能量 / 带宽',
                        '${resources!.availableEnergy} / ${resources.availableBandwidth}',
                      ),
                    row(
                      '费用预留上限',
                      '${formatEther(q.fee, widget.chain.decimals)} ${widget.chain.symbol}',
                    ),
                    if (resources?.estimatedEnergy != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        '已抵扣可用资源，估算包含能量余量。实际扣费以链上执行为准。',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.palette.mutedForeground,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        if (q != null) ...[
          const SizedBox(height: 8),
          if (resources != null && resources.feeNote.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: ShadButton.ghost(
                onPressed: () => setState(() => expanded = !expanded),
                child: Text(expanded ? '收起费用说明' : '查看费用说明'),
              ),
            ),
          if (expanded && resources != null)
            Text(
              resources.feeNote,
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: context.palette.mutedForeground,
              ),
            ),
          const SizedBox(height: 8),
          Text(
            '请核对完整地址。费用估算完成后方可确认发送，预览 45 秒内有效。',
            style: TextStyle(
              fontSize: 12,
              color: context.palette.mutedForeground,
            ),
          ),
        ],
      ],
    );
  }
}
