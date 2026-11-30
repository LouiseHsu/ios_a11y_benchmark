import 'dart:ui' show PlatformDispatcher, SemanticsActionEvent;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/semantics.dart';

import 'pages/menu_page.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  _installFocusLogger();
  runApp(const FlutterA11yBenchmarkApp());
}

/// Logs every VoiceOver focus gain/loss to the console so the focused node
/// can be read off instead of inferred from the highlight rectangle.
///
/// The iOS embedder dispatches `didGainAccessibilityFocus` /
/// `didLoseAccessibilityFocus` whenever VoiceOver focus moves, so this sees
/// every focus change, not just the ones a widget subscribed to. Observes
/// only: adds nothing to the semantics tree. The UIKit twin logs the same
/// thing from `UIAccessibility.elementFocusedNotification`, tag `[A11yFocus]`.
void _installFocusLogger() {
  final PlatformDispatcher dispatcher = PlatformDispatcher.instance;
  final void Function(SemanticsActionEvent)? previous =
      dispatcher.onSemanticsActionEvent;
  dispatcher.onSemanticsActionEvent = (SemanticsActionEvent event) {
    previous?.call(event);
    if (event.type != SemanticsAction.didGainAccessibilityFocus &&
        event.type != SemanticsAction.didLoseAccessibilityFocus) {
      return;
    }
    final SemanticsNode? node = _findNode(event.nodeId);
    final SemanticsData? data = node?.getSemanticsData();
    final String verb = event.type == SemanticsAction.didGainAccessibilityFocus
        ? 'gained'
        : 'lost';
    debugPrint(
      '[A11yFocus] $verb id=${event.nodeId} '
      'label="${data?.label ?? '?'}" value="${data?.value ?? ''}" '
      'rect=${node?.rect.toString() ?? '?'}',
    );
  };
}

SemanticsNode? _findNode(int id) {
  final SemanticsNode? root =
      WidgetsBinding.instance.rootPipelineOwner.semanticsOwner?.rootSemanticsNode;
  if (root == null) {
    return null;
  }
  SemanticsNode? found;
  bool visit(SemanticsNode n) {
    if (n.id == id) {
      found = n;
      return false;
    }
    n.visitChildren(visit);
    return found == null;
  }
  visit(root);
  return found;
}

/// Flutter Cupertino twin of `uikit_a11y_benchmark`.
///
/// Both apps expose the same five screens and the same iOS control structure
/// so that identical manual QA checks (VoiceOver, Voice Control, Full Keyboard
/// Access) can be run side by side. The Flutter side uses stock Cupertino
/// widgets with no accessibility annotations beyond the intent a developer has
/// to state explicitly (headings, expanded state, live region, icon-only
/// labels, explicit traversal order, custom actions).
class FlutterA11yBenchmarkApp extends StatelessWidget {
  const FlutterA11yBenchmarkApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const CupertinoApp(
      title: 'Flutter A11y Benchmark',
      theme: CupertinoThemeData(primaryColor: CupertinoColors.systemIndigo),
      // UIKit twin: UINavigationController(rootViewController: MenuViewController()).
      home: MenuPage(),
    );
  }
}
