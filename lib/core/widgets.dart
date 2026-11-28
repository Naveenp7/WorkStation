import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'icons.dart';
import 'mascot.dart';
import 'theme.dart';
import 'voice.dart';

// ───────────────────────── Surfaces ─────────────────────────

class AppCard extends StatefulWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final Color? borderColor;
  final double radius;
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.onLongPress,
    this.color,
    this.borderColor,
    this.radius = 20,
  });

  @override
  State<AppCard> createState() => _AppCardState();
}

class _AppCardState extends State<AppCard> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final card = Material(
      color: widget.color ?? AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(widget.radius),
        side: BorderSide(color: widget.borderColor ?? AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress,
        onHighlightChanged: _set,
        child: Padding(padding: widget.padding, child: widget.child),
      ),
    );
    if (widget.onTap == null) return card;
    return AnimatedScale(
      scale: _down ? 0.975 : 1,
      duration: Duration(milliseconds: _down ? 90 : 260),
      curve: _down ? Curves.easeOut : Curves.easeOutBack,
      child: card,
    );
  }
}

// ───────────────────────── Motion ─────────────────────────

bool reduceMotion(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// Fades + slides its child in once, after [index] * stagger.
class FadeIn extends StatefulWidget {
  final Widget child;
  final int index;
  final double offset;
  final Duration duration;
  const FadeIn({super.key, required this.child, this.index = 0, this.offset = 14, this.duration = const Duration(milliseconds: 420)});
  @override
  State<FadeIn> createState() => _FadeInState();
}

class _FadeInState extends State<FadeIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  late final Animation<double> _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    final delay = Duration(milliseconds: 40 * widget.index.clamp(0, 10));
    Future.delayed(delay, () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reduceMotion(context)) return widget.child;
    return AnimatedBuilder(
      animation: _a,
      child: widget.child,
      builder: (_, child) => Opacity(
        opacity: _a.value,
        child: Transform.translate(offset: Offset(0, widget.offset * (1 - _a.value)), child: child),
      ),
    );
  }
}

/// Wraps each child of a list in a staggered [FadeIn].
List<Widget> staggered(List<Widget> children, {int start = 0}) =>
    [for (var i = 0; i < children.length; i++) FadeIn(index: start + i, child: children[i])];

/// Number that counts up/down smoothly when it changes.
class AnimatedCount extends StatelessWidget {
  final num value;
  final TextStyle? style;
  final String Function(num v)? format;
  const AnimatedCount(this.value, {super.key, this.style, this.format});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: value.toDouble()),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text(format != null ? format!(v) : v.round().toString(), style: style),
      );
}

/// Cross-fades between children when [child]'s key changes.
class Swap extends StatelessWidget {
  final Widget child;
  const Swap({super.key, required this.child});
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (c, a) => FadeTransition(
          opacity: a,
          child: SizeTransition(sizeFactor: a, axisAlignment: -1, child: c),
        ),
        child: child,
      );
}

/// Soft pulsing dot for live/online states.
class PulseDot extends StatefulWidget {
  final Color color;
  final double size;
  const PulseDot(this.color, {super.key, this.size = 8});
  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s * 2.4,
      height: s * 2.4,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(alignment: Alignment.center, children: [
          Container(
            width: s + s * 1.4 * _c.value,
            height: s + s * 1.4 * _c.value,
            decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: 0.35 * (1 - _c.value))),
          ),
          Dot(widget.color, size: s),
        ]),
      ),
    );
  }
}

/// Shimmering placeholder block shown while content loads.
class Skeleton extends StatefulWidget {
  final double height;
  final double? width;
  final double radius;
  const Skeleton({super.key, this.height = 16, this.width, this.radius = 8});
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Container(
          height: widget.height,
          width: widget.width,
          decoration: BoxDecoration(
            color: Color.lerp(AppColors.surface2, AppColors.border, _c.value),
            borderRadius: BorderRadius.circular(widget.radius),
          ),
        ),
      );
}

/// Large title used at the top of every main tab.
class PageHeader extends StatelessWidget {
  final String title;
  final String? eyebrow;
  final List<Widget> actions;
  const PageHeader(this.title, {super.key, this.eyebrow, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (eyebrow != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(eyebrow!, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w500)),
                ),
              Text(title, style: t.headlineMedium),
            ]),
          ),
          ...actions,
        ],
      ),
    );
  }
}

class HeaderButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  const HeaderButton(this.icon, {super.key, this.onTap, this.tooltip});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Tooltip(
          message: tooltip ?? '',
          child: Material(
            color: AppColors.surface,
            shape: CircleBorder(side: BorderSide(color: AppColors.border)),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(width: 42, height: 42, child: Icon(icon, size: 20, color: AppColors.text)),
            ),
          ),
        ),
      );
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;
  const SectionHeader(this.title, {super.key, this.action, this.onAction, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 2, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(title,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: AppColors.muted, letterSpacing: -0.1)),
          ),
          if (trailing != null) trailing!,
          if (action != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Text(action!, style: TextStyle(color: AppColors.text, fontWeight: FontWeight.w600, fontSize: 13.5)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Inset grouped list, iOS-settings style.
class ListGroup extends StatelessWidget {
  final List<Widget> children;
  const ListGroup({super.key, required this.children});
  @override
  Widget build(BuildContext context) {
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      items.add(children[i]);
      if (i < children.length - 1) items.add(Divider(indent: 52, color: AppColors.border));
    }
    return AppCard(padding: EdgeInsets.zero, child: Column(children: items));
  }
}

class ListRow extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final String? value;
  final VoidCallback? onTap;
  final bool destructive;
  final bool chevron;
  const ListRow({
    super.key,
    this.icon,
    this.iconColor,
    required this.title,
    this.subtitle,
    this.trailing,
    this.value,
    this.onTap,
    this.destructive = false,
    this.chevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.danger : AppColors.text;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(children: [
          if (icon != null) ...[
            Icon(icon, size: 21, color: destructive ? AppColors.danger : (iconColor ?? AppColors.muted)),
            const SizedBox(width: 15),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color)),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(subtitle!, style: TextStyle(fontSize: 12.5, color: AppColors.muted, height: 1.3)),
              ],
            ]),
          ),
          if (value != null) Text(value!, style: TextStyle(fontSize: 14.5, color: AppColors.muted)),
          if (trailing != null) trailing!,
          if (chevron) ...[const SizedBox(width: 6), Icon(Ic.chevron, size: 16, color: AppColors.faint)],
        ]),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Mood? mood;
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.actionLabel, this.onAction, this.mood});

  Mood get _mood {
    if (mood != null) return mood!;
    final t = title.toLowerCase();
    if (t.contains('no match') || t.contains('nothing found') || t.contains('couldn') || t.contains('can’t') || t.contains('rejected')) return Mood.sad;
    if (t.contains('nothing due') || t.contains('clear') || t.contains('have a date') || t.contains('empty')) return Mood.happy;
    if (t.contains('nothing planned') || t.contains('no tasks here')) return Mood.sleeping;
    return Mood.idle;
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 36),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Mascot(mood: _mood, size: 112),
            const SizedBox(height: 10),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Text(message, style: TextStyle(color: AppColors.muted, height: 1.45, fontSize: 14), textAlign: TextAlign.center),
            if (actionLabel != null) ...[
              const SizedBox(height: 20),
              FilledButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}

// ───────────────────────── Small bits ─────────────────────────

class Pill extends StatelessWidget {
  final String label;
  final Color? color;
  final IconData? icon;
  final bool filled;
  const Pill(this.label, {super.key, this.color, this.icon, this.filled = false});

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.muted;
    final neutral = color == null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: filled ? c : (neutral ? AppColors.surface2 : c.withValues(alpha: AppColors.dark ? 0.18 : 0.10)),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: filled ? Colors.white : c),
            const SizedBox(width: 4),
          ],
          Text(label,
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: filled ? Colors.white : (neutral ? AppColors.muted : c))),
        ],
      ),
    );
  }
}

class Dot extends StatelessWidget {
  final Color color;
  final double size;
  const Dot(this.color, {super.key, this.size = 8});
  @override
  Widget build(BuildContext context) =>
      Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

/// Quiet rounded square with an icon. Neutral by default.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  const IconBadge(this.icon, {super.key, this.color, this.size = 40});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color == null ? AppColors.surface2 : color!.withValues(alpha: AppColors.dark ? 0.18 : 0.10),
          borderRadius: BorderRadius.circular(size * 0.3),
        ),
        child: Icon(icon, color: color ?? AppColors.text, size: size * 0.5),
      );
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final Color? color;
  final String? sub;
  final VoidCallback? onTap;
  const StatTile({super.key, required this.label, required this.value, this.icon, this.color, this.sub, this.onTap});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (icon != null) ...[Icon(icon, size: 16, color: color ?? AppColors.muted), const SizedBox(width: 6)],
            Expanded(child: Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w500))),
          ]),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, letterSpacing: -0.7, color: AppColors.text)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub!, style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ],
        ],
      ),
    );
  }
}

/// Secondary action used for AI-backed actions. Quiet, not flashy.
class AiButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;
  final bool compact;
  final bool primary;
  const AiButton({super.key, required this.label, this.onPressed, this.loading = false, this.icon, this.compact = false, this.primary = false});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final bg = primary ? AppColors.ink : AppColors.surface;
    final fg = primary ? AppColors.onInk : AppColors.text;
    final h = compact ? 36.0 : 48.0;
    return Opacity(
      opacity: onPressed == null && !loading ? 0.45 : 1,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: primary ? bg : AppColors.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: enabled
              ? () {
                  HapticFeedback.selectionClick();
                  onPressed!();
                }
              : null,
          child: SizedBox(
            height: h,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 14 : 18),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (loading)
                    SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8, color: fg))
                  else if (icon != null)
                    Icon(icon, size: compact ? 16 : 18, color: fg),
                  if (loading || icon != null) SizedBox(width: compact ? 7 : 9),
                  Flexible(
                    child: Text(loading ? 'Working…' : label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: compact ? 13.5 : 14.5, letterSpacing: -0.1)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MarkdownView extends StatelessWidget {
  final String data;
  final bool selectable;
  final double fontSize;
  const MarkdownView(this.data, {super.key, this.selectable = true, this.fontSize = 14.5});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).textTheme.bodyMedium!.copyWith(fontSize: fontSize, height: 1.55, color: AppColors.text);
    return MarkdownBody(
      data: data,
      selectable: selectable,
      onTapLink: (text, href, title) {
        if (href != null) launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
      },
      styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
        p: base,
        listBullet: base,
        strong: base.copyWith(fontWeight: FontWeight.w600),
        a: base.copyWith(color: AppColors.info, decoration: TextDecoration.underline),
        code: mono(size: fontSize - 1.5, color: AppColors.text).copyWith(backgroundColor: AppColors.surface2),
        codeblockPadding: const EdgeInsets.all(12),
        codeblockDecoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(12)),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: AppColors.border, width: 3)),
        ),
        blockquotePadding: const EdgeInsets.only(left: 12),
        h1: base.copyWith(fontSize: fontSize + 5, fontWeight: FontWeight.w600, letterSpacing: -0.4),
        h2: base.copyWith(fontSize: fontSize + 3, fontWeight: FontWeight.w600, letterSpacing: -0.3),
        h3: base.copyWith(fontSize: fontSize + 1, fontWeight: FontWeight.w600),
        h1Padding: const EdgeInsets.only(top: 6),
        h2Padding: const EdgeInsets.only(top: 6),
        h3Padding: const EdgeInsets.only(top: 4),
        horizontalRuleDecoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
      ),
    );
  }
}

/// Card that shows a generated answer / summary.
class AiResultCard extends StatelessWidget {
  final String title;
  final String text;
  final VoidCallback? onClose;
  final List<Widget> actions;
  const AiResultCard({super.key, this.title = 'Summary', required this.text, this.onClose, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 10, 8, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Dot(AppColors.accent, size: 7),
              const SizedBox(width: 8),
              Expanded(child: Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.muted, fontSize: 13))),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(Ic.copy, size: 18, color: AppColors.muted),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: text));
                  toastMsg(context, 'Copied');
                },
              ),
              if (onClose != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Ic.close, size: 18, color: AppColors.muted),
                  onPressed: onClose,
                ),
            ],
          ),
          Padding(padding: const EdgeInsets.only(right: 10), child: MarkdownView(text)),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: actions),
          ],
        ],
      ),
    );
  }
}

void toastMsg(BuildContext context, String msg) {
  final m = ScaffoldMessenger.maybeOf(context);
  m?.hideCurrentSnackBar();
  m?.showSnackBar(SnackBar(content: Text(msg)));
}

class NoKeyBanner extends StatelessWidget {
  final VoidCallback onOpenSettings;
  const NoKeyBanner({super.key, required this.onOpenSettings});
  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onOpenSettings,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      child: Row(
        children: [
          const Dot(AppColors.accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Connect Gemini', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14.5, color: AppColors.text)),
              const SizedBox(height: 2),
              Text('Add your API key to turn on planning, summaries and chat.',
                  style: TextStyle(fontSize: 13, color: AppColors.muted, height: 1.35)),
            ]),
          ),
          Icon(Ic.chevron, size: 16, color: AppColors.faint),
        ],
      ),
    );
  }
}

Future<bool> confirmDialog(BuildContext context, String title, String message,
    {String confirm = 'Delete', bool danger = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Cancel', style: TextStyle(color: AppColors.muted))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.white, minimumSize: const Size(0, 44)) : FilledButton.styleFrom(minimumSize: const Size(0, 44)),
          onPressed: () => Navigator.pop(c, true),
          child: Text(confirm),
        ),
      ],
    ),
  );
  return r ?? false;
}

Future<String?> promptText(BuildContext context, String title,
    {String initial = '', String hint = '', int maxLines = 1, String action = 'Save'}) {
  final c = TextEditingController(text: initial);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => SheetScaffold(
      title: title,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: c,
          autofocus: true,
          maxLines: maxLines,
          minLines: 1,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(suffixIcon: MicButton(controller: c), hintText: hint),
          onSubmitted: maxLines == 1 ? (v) => Navigator.pop(ctx, v) : null,
        ),
        const SizedBox(height: 14),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(action)),
      ]),
    ),
  );
}

class UsageBar extends StatelessWidget {
  final double value; // 0..1
  final Color? color;
  final double height;
  const UsageBar(this.value, {super.key, this.color, this.height = 6});
  @override
  Widget build(BuildContext context) {
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    final c = color ?? (v > 0.9 ? AppColors.danger : v > 0.75 ? AppColors.warning : AppColors.ink);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: v),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        builder: (_, val, _) => LinearProgressIndicator(
          value: val,
          minHeight: height,
          backgroundColor: AppColors.surface2,
          valueColor: AlwaysStoppedAnimation(c),
        ),
      ),
    );
  }
}

class RingGauge extends StatelessWidget {
  final double value; // 0..1
  final String label;
  final String center;
  final Color? color;
  final double size;
  final double stroke;
  const RingGauge({super.key, required this.value, required this.label, required this.center, this.color, this.size = 84, this.stroke = 7});
  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.ink;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: size,
          height: size,
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: value.isNaN ? 0 : value.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: 1,
                  strokeWidth: stroke,
                  valueColor: AlwaysStoppedAnimation(AppColors.surface2),
                ),
                CircularProgressIndicator(
                  value: v,
                  strokeWidth: stroke,
                  strokeCap: StrokeCap.round,
                  valueColor: AlwaysStoppedAnimation(c),
                ),
                Center(
                  child: Text(center,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: size * 0.2, letterSpacing: -0.6, color: AppColors.text)),
                ),
              ],
            ),
          ),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(label, style: TextStyle(color: AppColors.muted, fontSize: 12.5, fontWeight: FontWeight.w500)),
        ],
      ],
    );
  }
}

class SheetScaffold extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget> actions;
  const SheetScaffold({super.key, required this.title, required this.child, this.actions = const []});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
                ...actions,
              ]),
              const SizedBox(height: 14),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

Future<T?> showAppSheet<T>(BuildContext context, Widget child) => showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => child,
    );

/// Horizontal scroller of choice chips with consistent spacing.
class ChipRow extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  const ChipRow({super.key, required this.children, this.padding = EdgeInsets.zero});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 40,
        child: ListView.separated(
          padding: padding,
          scrollDirection: Axis.horizontal,
          itemCount: children.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) => Center(child: children[i]),
        ),
      );
}

class SelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;
  final IconData? icon;
  const SelectChip({super.key, required this.label, required this.selected, required this.onTap, this.count, this.icon});
  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onInk : AppColors.text;
    return Material(
      color: selected ? AppColors.ink : AppColors.surface,
      shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.ink : AppColors.border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[Icon(icon, size: 15, color: fg), const SizedBox(width: 6)],
            Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w600, fontSize: 13.5)),
            if (count != null && count! > 0) ...[
              const SizedBox(width: 6),
              Text('$count', style: TextStyle(color: selected ? fg.withValues(alpha: 0.6) : AppColors.faint, fontWeight: FontWeight.w600, fontSize: 13)),
            ],
          ]),
        ),
      ),
    );
  }
}

/// Bottom-sheet single choice list. Returns the picked option's value, or
/// null if dismissed. Use [PickResult] to allow picking a null value.
class PickResult<T> {
  final T value;
  const PickResult(this.value);
}

Future<PickResult<T>?> pickOption<T>(BuildContext context, String title, List<(T, String)> options, T current,
    {IconData? Function(T)? icon}) {
  return showModalBottomSheet<PickResult<T>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (c) => SheetScaffold(
      title: title,
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final o in options)
            InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => Navigator.pop(c, PickResult<T>(o.$1)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
                child: Row(children: [
                  if (icon?.call(o.$1) != null) ...[Icon(icon!(o.$1), size: 20, color: AppColors.muted), const SizedBox(width: 14)],
                  Expanded(child: Text(o.$2, style: TextStyle(fontSize: 15.5, color: AppColors.text, fontWeight: o.$1 == current ? FontWeight.w600 : FontWeight.w400))),
                  if (o.$1 == current) Icon(Ic.check, size: 18, color: AppColors.text),
                ]),
              ),
            ),
        ],
      ),
    ),
  );
}
