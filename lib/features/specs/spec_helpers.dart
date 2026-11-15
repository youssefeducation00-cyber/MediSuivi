import 'package:flutter/material.dart';

import 'screen_spec.dart';

SpecItem item(
  String title, {
  String? value,
  String? subtitle,
  String? badge,
  String? route,
  IconData? icon,
}) => SpecItem(
  title: title,
  value: value,
  subtitle: subtitle,
  badge: badge,
  route: route,
  icon: icon,
);

BlockSpec info(String title, String subtitle, {IconData? icon}) => BlockSpec(
  kind: BlockKind.info,
  title: title,
  subtitle: subtitle,
  icon: icon,
);

BlockSpec textBlock({String? title, String? subtitle}) =>
    BlockSpec(kind: BlockKind.text, title: title, subtitle: subtitle);

BlockSpec section(String title) =>
    BlockSpec(kind: BlockKind.sectionTitle, title: title);

BlockSpec field(
  String title, {
  String? value,
  String? hint,
  bool obscure = false,
}) => BlockSpec(
  kind: BlockKind.field,
  title: title,
  value: value,
  subtitle: hint,
  obscure: obscure,
);

BlockSpec pills(String title, List<String> values, {bool primary = false}) =>
    BlockSpec(
      kind: BlockKind.pills,
      title: title,
      primary: primary,
      items: values.map((value) => item(value)).toList(),
    );

BlockSpec cardList(List<SpecItem> items) =>
    BlockSpec(kind: BlockKind.cards, items: items);

BlockSpec stats(List<SpecItem> items) =>
    BlockSpec(kind: BlockKind.stats, items: items);

BlockSpec progress(String title, double value, {String? caption}) => BlockSpec(
  kind: BlockKind.progress,
  title: title,
  progress: value,
  subtitle: caption,
);

BlockSpec button(String label, {String? route}) => BlockSpec(
  kind: BlockKind.button,
  actions: [SpecAction(label: label, route: route)],
);

BlockSpec chart([String title = 'Tendance 7 jours']) =>
    BlockSpec(kind: BlockKind.chart, title: title);

BlockSpec hero(
  String title, {
  String? subtitle,
  List<SpecItem> items = const [],
}) => BlockSpec(
  kind: BlockKind.hero,
  title: title,
  subtitle: subtitle,
  items: items,
);

BlockSpec state(IconData icon) => BlockSpec(kind: BlockKind.state, icon: icon);

BlockSpec choices(List<SpecItem> items) =>
    BlockSpec(kind: BlockKind.choices, items: items);

BlockSpec spacer([double height = 20]) =>
    BlockSpec(kind: BlockKind.spacer, height: height);
