import 'package:material_ui/material_ui.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../core/tron_connection.dart';
import '../../shared/theme_context.dart';

class TronConnectionSettings extends StatefulWidget {
  const TronConnectionSettings({super.key});
  @override
  State<TronConnectionSettings> createState() => _TronConnectionSettingsState();
}

class _TronConnectionSettingsState extends State<TronConnectionSettings> {
  final store = TronConnectionStore.instance;
  late final node = TextEditingController(text: store.current.nodeUrl);
  late final history = TextEditingController(text: store.current.historyUrl);
  late final keyInput = TextEditingController(text: store.current.apiKey);
  bool saving = false;
  String? message;
  bool failed = false;
  Future<void> save() async {
    setState(() {
      saving = true;
      message = null;
    });
    try {
      final connection = TronConnection.validated(
        node.text,
        history.text,
        keyInput.text,
      );
      await store.save(connection);
      if (mounted) {
        setState(() {
          failed = false;
          message = '已保存。下次刷新使用新配置；若更换历史服务，请从第 1 页刷新。';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          failed = true;
          message = error is FormatException ? error.message : '保存失败，请检查钥匙串权限';
        });
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    node.dispose();
    history.dispose();
    keyInput.dispose();
    super.dispose();
  }

  Widget field(
    String label,
    TextEditingController controller, {
    bool secret = false,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: ShadTheme.of(context).textTheme.small),
      const SizedBox(height: 8),
      ShadInput(
        controller: controller,
        obscureText: secret,
        enabled: !saving,
        autocorrect: false,
        enableSuggestions: false,
      ),
      const SizedBox(height: 16),
    ],
  );
  @override
  Widget build(BuildContext context) => ShadCard(
    width: double.infinity,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'TRON 查询服务',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 12),
        Text(
          '配置你自己的 API Key，减少公共接口限流。节点与历史记录服务可分别配置；历史服务须支持 TronGrid V1 接口，普通 RPC 节点不提供地址历史记录。',
          style: TextStyle(color: context.palette.mutedForeground, height: 1.6),
        ),
        const SizedBox(height: 16),
        field('节点服务地址（FullNode HTTP）', node),
        field('历史记录服务地址（TronGrid V1）', history),
        field('API Key（TRON-PRO-API-KEY，可留空）', keyInput, secret: true),
        Text(
          '配置和 Key 保存在本机钥匙串。Key 会发送给上方配置的服务，与钱包私钥无关。留空时仍受匿名额度限制。',
          style: TextStyle(
            fontSize: 12,
            color: context.palette.mutedForeground,
            height: 1.6,
          ),
        ),
        if (store.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              store.error!,
              style: TextStyle(color: context.palette.destructive),
            ),
          ),
        if (message != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              message!,
              style: TextStyle(
                color: failed
                    ? context.palette.destructive
                    : context.palette.primary,
              ),
            ),
          ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ShadButton(
              onPressed: saving ? null : save,
              child: Text(saving ? '正在保存…' : '保存查询配置'),
            ),
            ShadButton.outline(
              onPressed: saving
                  ? null
                  : () => setState(() {
                      node.text = TronConnection.defaults.nodeUrl;
                      history.text = TronConnection.defaults.historyUrl;
                      keyInput.clear();
                      message = null;
                    }),
              child: const Text('恢复默认填写'),
            ),
          ],
        ),
      ],
    ),
  );
}
