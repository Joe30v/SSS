import 'dart:async';

import 'package:flutter/material.dart';

import '../models/assignment.dart';
import 'theme.dart';

/// Listens to several streams and rebuilds when any of them changes.
///
/// Create the streams once (for example in `initState`) and pass the same list
/// each build; give the widget a new [Key] if the streams need to change.
class StreamsBuilder extends StatefulWidget {
  const StreamsBuilder({super.key, required this.streams, required this.builder});

  final List<Stream<Object?>> streams;
  final Widget Function(BuildContext context, List<Object?> values) builder;

  @override
  State<StreamsBuilder> createState() => _StreamsBuilderState();
}

class _StreamsBuilderState extends State<StreamsBuilder> {
  late List<Object?> _values;
  late List<bool> _ready;
  final _subs = <StreamSubscription<Object?>>[];
  Object? _error;

  @override
  void initState() {
    super.initState();
    _values = List.filled(widget.streams.length, null);
    _ready = List.filled(widget.streams.length, false);
    for (var i = 0; i < widget.streams.length; i++) {
      _subs.add(widget.streams[i].listen(
        (v) => setState(() {
          _values[i] = v;
          _ready[i] = true;
        }),
        onError: (Object e) => setState(() => _error = e),
      ));
    }
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return ErrorView(error: _error!);
    if (_ready.contains(false)) return const Center(child: CircularProgressIndicator());
    return widget.builder(context, _values);
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error});
  final Object error;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Couldn’t load this.\n$error',
            textAlign: TextAlign.center,
            style: TextStyle(color: SssColors.dangerText),
          ),
        ),
      );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.color});
  final String text;

  /// Muted text unless given.
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Text(
          text.toUpperCase(),
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1, color: color ?? SssColors.textMuted),
        ),
      );
}

class StatusIcon extends StatelessWidget {
  const StatusIcon(this.status, {super.key, this.size = 20});
  final AssignmentStatus status;
  final double size;

  @override
  Widget build(BuildContext context) {
    final (icon, color, label) = switch (status) {
      AssignmentStatus.accepted => (Icons.check_circle_outline, SssColors.accepted, 'Accepted'),
      AssignmentStatus.declined => (Icons.highlight_off, SssColors.declined, 'Declined'),
      AssignmentStatus.pending => (Icons.help_outline, SssColors.waiting, 'Waiting for reply'),
    };
    return Icon(icon, color: color, size: size, semanticLabel: label);
  }
}

class Initials extends StatelessWidget {
  const Initials(this.text, {super.key, this.you = false, this.size = 36});
  final String text;
  final bool you;
  final double size;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: size / 2,
        backgroundColor: you ? SssColors.accent : SssColors.surface3,
        child: Text(
          text,
          style: TextStyle(
            fontSize: size * 0.36,
            fontWeight: FontWeight.w700,
            color: you ? SssColors.onAccent : SssColors.textSecondary,
          ),
        ),
      );
}

class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.child, this.accent = false, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final bool accent;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: accent ? SssColors.accentSurface : SssColors.surface1,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: accent ? SssColors.accentBorder : SssColors.border),
        ),
        child: child,
      );
}

void showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
