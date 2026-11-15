import 'package:flutter/material.dart';

enum NavKind { none, patient, moderator, doctor }

enum BlockKind {
  hero,
  info,
  stats,
  field,
  pills,
  cards,
  progress,
  button,
  chart,
  state,
  choices,
  sectionTitle,
  text,
  spacer,
}

class SpecAction {
  const SpecAction({required this.label, this.route, this.emphasized = false});

  final String label;
  final String? route;
  final bool emphasized;
}

class SpecItem {
  const SpecItem({
    required this.title,
    this.value,
    this.subtitle,
    this.badge,
    this.route,
    this.icon,
  });

  final String title;
  final String? value;
  final String? subtitle;
  final String? badge;
  final String? route;
  final IconData? icon;
}

class BlockSpec {
  const BlockSpec({
    required this.kind,
    this.title,
    this.subtitle,
    this.value,
    this.items = const [],
    this.actions = const [],
    this.progress,
    this.icon,
    this.primary = false,
    this.obscure = false,
    this.height,
  });

  final BlockKind kind;
  final String? title;
  final String? subtitle;
  final String? value;
  final List<SpecItem> items;
  final List<SpecAction> actions;
  final double? progress;
  final IconData? icon;
  final bool primary;
  final bool obscure;
  final double? height;
}

class ScreenSpec {
  const ScreenSpec({
    required this.figmaName,
    required this.route,
    required this.title,
    this.subtitle,
    this.blocks = const [],
    this.navKind = NavKind.none,
    this.navIndex = 0,
    this.showBack = true,
    this.centered = false,
    this.rtl = false,
  });

  final String figmaName;
  final String route;
  final String title;
  final String? subtitle;
  final List<BlockSpec> blocks;
  final NavKind navKind;
  final int navIndex;
  final bool showBack;
  final bool centered;
  final bool rtl;
}
