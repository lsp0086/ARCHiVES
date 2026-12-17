import 'package:flutter/material.dart';

import 'theme.dart';

/// Carte de réglages : titre, contenu, fond `surface`, coins `radius-lg`.
class SocleCard extends StatelessWidget {
  const SocleCard({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Socle.colors(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Socle.space6),
      decoration: BoxDecoration(color: c.surface, borderRadius: BorderRadius.circular(Socle.radiusLg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Socle.title.copyWith(color: c.textStrong)),
          const SizedBox(height: Socle.space3),
          child,
        ],
      ),
    );
  }
}

enum SocleButtonVariant { primary, secondary, tertiary }

/// Boutons plats : aplat de couleur, aucun contour, aucun relief.
class SocleButton extends StatefulWidget {
  const SocleButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = SocleButtonVariant.secondary,
    this.height = Socle.sizeControlLg,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final SocleButtonVariant variant;
  final double height;
  final bool expand;

  @override
  State<SocleButton> createState() => _SocleButtonState();
}

class _SocleButtonState extends State<SocleButton> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final c = Socle.colors(context);
    final enabled = widget.onPressed != null;
    Color background;
    Color foreground;
    switch (widget.variant) {
      case SocleButtonVariant.primary:
        background = _pressed ? c.accentFillPressed : (_hover ? c.accentFillHover : c.accentFill);
        foreground = c.onAccentFill;
      case SocleButtonVariant.secondary:
        background = _pressed ? c.controlPressed : (_hover ? c.controlHover : c.control);
        foreground = c.textStrong;
      case SocleButtonVariant.tertiary:
        background = _pressed ? c.controlPressed : (_hover ? c.surfaceHover : Colors.transparent);
        foreground = c.textStrong;
    }
    final style = widget.variant == SocleButtonVariant.primary ? Socle.buttonFlow : Socle.button;
    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.basic : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
        onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
        onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
        onTap: widget.onPressed,
        child: Opacity(
          opacity: enabled ? 1 : Socle.opacityDisabled,
          child: Container(
            constraints: BoxConstraints(minHeight: widget.height, minWidth: widget.expand ? double.infinity : 0),
            padding: const EdgeInsets.symmetric(horizontal: Socle.space4),
            decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(Socle.radius)),
            alignment: Alignment.center,
            child: Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: style.copyWith(color: foreground)),
          ),
        ),
      ),
    );
  }
}

/// Choix à niveaux : l'option choisie prend la couleur d'accent.
class SocleSegmented<T> extends StatelessWidget {
  const SocleSegmented({super.key, required this.options, required this.selection, required this.label, required this.onSelect});

  final List<T> options;
  final T selection;
  final String Function(T) label;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final c = Socle.colors(context);
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: c.bgSunken, borderRadius: BorderRadius.circular(Socle.radius)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in options)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: _Segment(
                text: label(o),
                selected: o == selection,
                onTap: () => onSelect(o),
              ),
            ),
        ],
      ),
    );
  }
}

class _Segment extends StatefulWidget {
  const _Segment({required this.text, required this.selected, required this.onTap});

  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_Segment> createState() => _SegmentState();
}

class _SegmentState extends State<_Segment> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = Socle.colors(context);
    final background = widget.selected ? c.accentFill : (_hover ? c.surfaceHover : Colors.transparent);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 26),
          padding: const EdgeInsets.symmetric(horizontal: Socle.space2_5),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(Socle.radius)),
          child: Text(
            widget.text,
            style: Socle.label.copyWith(color: widget.selected ? c.onAccentFill : c.textMuted),
          ),
        ),
      ),
    );
  }
}

/// Case à cocher Socle (carré, accent quand cochée) avec libellé et indication.
class SocleCheck extends StatelessWidget {
  const SocleCheck({super.key, required this.value, required this.onChanged, required this.label, this.hint, this.indent = 0});

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  final String? hint;
  final double indent;

  @override
  Widget build(BuildContext context) {
    final c = Socle.colors(context);
    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: Socle.space2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(!value),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    color: value ? c.accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: value ? c.accent : c.borderControl, width: 1.5),
                  ),
                  child: value ? Icon(Icons.check, size: 12, color: c.onAccentFill) : null,
                ),
                const SizedBox(width: Socle.space2),
                Flexible(child: Text(label, style: Socle.body.copyWith(color: c.text))),
              ],
            ),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 2),
              child: Text(hint!, style: Socle.meta.copyWith(color: c.textMuted)),
            ),
        ],
      ),
    );
  }
}

/// Nom de l'app : sa lettre minuscule prend la couleur du logo.
Text brandedText(String text, TextStyle style, SocleColors c) {
  const name = 'ARCHiVES';
  final spans = <TextSpan>[];
  var i = 0;
  while (i < text.length) {
    final at = text.indexOf(name, i);
    if (at < 0) {
      spans.add(TextSpan(text: text.substring(i)));
      break;
    }
    if (at > i) spans.add(TextSpan(text: text.substring(i, at)));
    spans.add(TextSpan(text: 'ARCHi', style: TextStyle(color: c.accentText)));
    spans.add(TextSpan(text: 'VES'));
    i = at + name.length;
  }
  return Text.rich(TextSpan(style: style, children: spans));
}
