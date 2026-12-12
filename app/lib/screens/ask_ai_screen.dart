import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api.dart';
import '../api/contracts.dart';
import '../i18n/strings.dart';
import '../state/app_store.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';
import '../widgets/sheets.dart';

/// AI에게 묻기 · 지금 받은 문자, 판정, 마지막 경로를 맥락으로 POST /api/chat
class AskAiScreen extends StatefulWidget {
  const AskAiScreen({super.key, this.alertId});

  /// 알림 상세에서 들어왔으면 그 문자
  final String? alertId;

  @override
  State<AskAiScreen> createState() => _AskAiScreenState();
}

class _Turn {
  const _Turn(this.message, {this.source, this.failed = false});

  final ChatMessage message;
  final TextSource? source;

  /// 답을 받지 못한 질문. 다음 요청에서는 빼요.
  final bool failed;
}

class _AskAiScreenState extends State<AskAiScreen> {
  final _turns = <_Turn>[];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _waiting = false;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final q = text.trim();
    if (q.isEmpty || _waiting) return;
    final store = AppScope.read(context);
    final question = ChatMessage(ChatRole.user, q);
    final history = [
      for (final t in _turns)
        if (!t.failed) t.message,
      question,
    ];
    setState(() {
      _turns.add(_Turn(question));
      _waiting = true;
    });
    _input.clear();
    _toBottom();
    _Turn answer;
    try {
      final res = await store.api.chat(store.chatRequest(history));
      answer = _Turn(ChatMessage(ChatRole.assistant, res.reply), source: res.source);
    } on ApiException {
      answer = _Turn(ChatMessage(ChatRole.assistant, S(store.lang).chatFailed), failed: true);
    }
    if (!mounted) return;
    setState(() {
      if (answer.failed) _turns[_turns.length - 1] = _Turn(question, failed: true);
      _turns.add(answer);
      _waiting = false;
    });
    _toBottom();
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = S.of(context);
    final store = AppScope.of(context);
    final maxBubble = MediaQuery.sizeOf(context).width * 0.84 - 27;
    return AppPage(
      nav: NavBar(
        leading: CircleIconButton(icon: AppIconKind.back, label: s.back, onTap: () => context.pop()),
        title: s.askTitle,
      ),
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          const Center(child: Icon3d(Icons3d.question, size: 64)),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 14, 2, 20),
            child: Text(
              '${s.basedOn(locationLabel(store, s))}\n${s.askIntro}',
              style: AppType.sub.copyWith(color: c.text2),
            ),
          ),
          for (final t in _turns) _Bubble(turn: t, maxWidth: maxBubble),
          if (_waiting) _Bubble(turn: const _Turn(ChatMessage(ChatRole.assistant, '…')), maxWidth: maxBubble),
        ],
      ),
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final q in s.suggested) ChipPill(label: q, small: true, toggleable: false, onTap: () => _send(q)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  maxLength: 500,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _send,
                  decoration: InputDecoration(
                    hintText: s.askHint,
                    counterText: '',
                    constraints: const BoxConstraints(minHeight: 46),
                    // 채팅 입력칸은 알약형
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: c.muteLine),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: c.muteLine),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(color: c.text, width: 2),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: s.send,
                child: Pressable(
                  onTap: () => _send(_input.text),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(color: c.inkBtn, shape: BoxShape.circle),
                    child: Center(child: AppIcon(AppIconKind.send, size: 18, color: c.onInkBtn)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn, required this.maxWidth});

  final _Turn turn;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final mine = turn.message.role == ChatRole.user;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        margin: const EdgeInsets.only(bottom: 14),
        child: Column(
          crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: mine ? c.inkBtn : c.fill,
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(mine ? 20 : 6),
                  bottomRight: Radius.circular(mine ? 6 : 20),
                ),
              ),
              child: Text(
                turn.message.content,
                style: AppType.text.copyWith(color: mine ? c.onInkBtn : (turn.failed ? c.text2 : c.text), height: 1.5),
              ),
            ),
            // AI가 아닌 규칙 답변이면 작게 알려요.
            if (turn.source == TextSource.fallback)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 3, 6, 0),
                child: Text(S.of(context).basicAnswer, style: AppType.tag.copyWith(color: c.text2, fontWeight: FontWeight.w400)),
              ),
          ],
        ),
      ),
    );
  }
}
