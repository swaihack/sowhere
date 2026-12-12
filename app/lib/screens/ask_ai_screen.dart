import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/dummy_data.dart';
import '../data/models.dart';
import '../state/app_state.dart';
import '../theme/app_type.dart';
import '../theme/tokens.dart';
import '../widgets/app_icon.dart';
import '../widgets/controls.dart';

/// A-5 AI에게 묻기 · 현재 시나리오 안에서만 답함
/// AI 호출 자리: [Dummy.cannedAnswer]가 정해진 답을 돌려줘요.
class AskAiScreen extends StatefulWidget {
  const AskAiScreen({super.key});

  @override
  State<AskAiScreen> createState() => _AskAiScreenState();
}

class _AskAiScreenState extends State<AskAiScreen> {
  final _messages = <ChatMessage>[...Dummy.chatSeed];
  final _input = TextEditingController();
  final _scroll = ScrollController();
  bool _waiting = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(String text) {
    final q = text.trim();
    if (q.isEmpty || _waiting) return;
    setState(() {
      _messages.add(ChatMessage(mine: true, text: q));
      _waiting = true;
    });
    _input.clear();
    _toBottom();
    _timer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      setState(() {
        _messages.add(ChatMessage(mine: false, text: Dummy.cannedAnswer(q)));
        _waiting = false;
      });
      _toBottom();
    });
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = AppScope.of(context);
    final maxBubble = MediaQuery.sizeOf(context).width * 0.84 - 27;
    return AppPage(
      nav: NavBar(
        leading: CircleIconButton(icon: AppIconKind.back, label: '상세로', onTap: () => context.pop()),
        title: 'AI에게 묻기',
      ),
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          const Center(child: Icon3d(Icons3d.question, size: 64)),
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 14, 2, 20),
            child: Text('${s.basisOption.desc} 기준', style: AppType.sub.copyWith(color: c.text2)),
          ),
          for (final m in _messages) _Bubble(message: m, maxWidth: maxBubble),
          if (_waiting) _Bubble(message: const ChatMessage(mine: false, text: '…'), maxWidth: maxBubble),
        ],
      ),
      foot: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final q in Dummy.quickQuestions)
                ChipPill(label: q, small: true, toggleable: false, onTap: () => _send(q)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _send,
                  decoration: InputDecoration(
                    hintText: '질문을 입력하세요',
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
                label: '보내기',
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
  const _Bubble({required this.message, required this.maxWidth});

  final ChatMessage message;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final mine = message.mine;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        margin: const EdgeInsets.only(bottom: 14),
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
        child: Text(message.text, style: AppType.text.copyWith(color: mine ? c.onInkBtn : c.text, height: 1.5)),
      ),
    );
  }
}
