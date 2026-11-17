import 'package:flutter/material.dart';

import '../app_language.dart';

/// Search results are owned by the caller; clearing updates both text and filter.
class MsSearchField extends StatefulWidget {
  const MsSearchField({
    super.key,
    required this.value,
    required this.label,
    required this.onChanged,
    this.onSubmitted,
  });
  final String value, label;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  @override
  State<MsSearchField> createState() => _MsSearchFieldState();
}

class _MsSearchFieldState extends State<MsSearchField> {
  late final controller = TextEditingController(text: widget.value);
  @override
  void didUpdateWidget(covariant MsSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != controller.text) {
      controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    textInputAction: TextInputAction.search,
    maxLength: 200,
    decoration: InputDecoration(
      labelText: widget.label,
      counterText: '',
      prefixIcon: const Icon(Icons.search),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: tr('Effacer la recherche', 'مسح البحث'),
              icon: const Icon(Icons.clear),
              onPressed: () {
                controller.clear();
                setState(() {});
                widget.onChanged('');
              },
            ),
    ),
    onChanged: (value) {
      setState(() {});
      widget.onChanged(value);
    },
    onSubmitted: (value) {
      FocusScope.of(context).unfocus();
      widget.onSubmitted?.call(value);
    },
  );
}

void revealFormField(GlobalKey key, FocusNode focus) {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = key.currentContext;
    if (context == null || !context.mounted) return;
    focus.requestFocus();
    Scrollable.ensureVisible(
      context,
      alignment: 0.2,
      duration: const Duration(milliseconds: 200),
    );
  });
}
