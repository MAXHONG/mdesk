import 'package:flutter/material.dart';

import '../common.dart' show translate;
import '../models/platform_model.dart' show bind;
import 'destinations.dart';

class MDeskChoice {
  final routes = MDeskDestinations(
      bind.mainGetLocalOption(key: MDeskDestinations.storageKey));

  Future<void> save() async {
    await bind.mainSetLocalOption(
        key: MDeskDestinations.storageKey, value: routes.encode());
  }

  String destination(String input) {
    final target = routes.resolve(input);
    if (target.isNotEmpty) {
      routes.remember(input);
      save();
    }
    return target;
  }
}

/// Keep outgoing profiles separate from the machine's incoming registration.
class MDeskServerPicker extends StatefulWidget {
  final MDeskChoice choice;
  final TextEditingController input;
  final VoidCallback onChange;
  const MDeskServerPicker(
      {super.key,
      required this.choice,
      required this.input,
      required this.onChange});

  @override
  State<MDeskServerPicker> createState() => _MDeskServerPickerState();
}

class _MDeskServerPickerState extends State<MDeskServerPicker> {
  MDeskDestinations get routes => widget.choice.routes;

  void _select(String host) {
    routes.select(host);
    if (widget.input.text.contains('@')) {
      widget.input.text = MDeskDestinations.shortId(widget.input.text);
    }
    widget.onChange();
  }

  Future<void> _choose() async {
    final selected = routes.selected(widget.input.text);
    final result = await showDialog<String>(
        context: context,
        builder: (ctx) {
          Widget item(String value, String title, String subtitle,
              {bool saved = false}) {
            return ListTile(
              leading: Icon(
                  value == selected ? Icons.check_circle : Icons.dns_outlined,
                  color: value == selected
                      ? Theme.of(ctx).colorScheme.primary
                      : null),
              title: Text(title),
              subtitle: subtitle.isEmpty ? null : Text(subtitle),
              trailing: saved
                  ? IconButton(
                      tooltip: translate('Delete'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => Navigator.of(ctx).pop('delete/$value'))
                  : null,
              onTap: () => Navigator.of(ctx).pop(value),
            );
          }

          return SimpleDialog(
            title: Text(translate('ID Server')),
            children: [
              item('', translate('Default'), _primary()),
              item('public', 'RustDesk · @public', 'rustdesk.com'),
              for (final s in routes.servers.values)
                item(s.host, s.title, s.name.isEmpty ? '' : s.host,
                    saved: true),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: Text('${translate("Add")} · ${translate("ID Server")}'),
                onTap: () => Navigator.of(ctx).pop('add/'),
              )
            ],
          );
        });
    if (!mounted || result == null) return;
    if (result == 'add/') {
      final server = await showDialog<MDeskServer>(
          context: context,
          builder: (_) => _AddServer(routes.servers.keys.toSet()));
      if (!mounted || server == null) return;
      routes.servers[server.host] = server;
      _select(server.host);
      await widget.choice.save();
    } else if (result.startsWith('delete/')) {
      final host = result.substring(7);
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(translate('Delete')),
          content: Text(host),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(translate('Cancel'))),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(translate('Delete'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      routes.remove(host);
      if (selected == host) _select('');
      await widget.choice.save();
    } else {
      _select(result);
    }
  }

  String _primary() {
    final current = bind.mainGetOptionSync(key: 'custom-rendezvous-server');
    return current.isEmpty ? translate('Configure') : current;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: widget.input,
      builder: (ctx, text, _) {
        final host = routes.selected(text.text);
        final profile = routes.servers[host];
        final label = host.isEmpty
            ? _primary()
            : host == 'public'
                ? 'RustDesk · @public'
                : profile != null && profile.name.isNotEmpty
                    ? '${profile.name} · $host'
                    : host;
        final color = Theme.of(ctx).colorScheme.primary;
        return Material(
          color: color.withOpacity(0.07),
          borderRadius: BorderRadius.circular(9),
          child: InkWell(
            onTap: _choose,
            borderRadius: BorderRadius.circular(9),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(children: [
                Icon(Icons.dns_outlined, size: 17, color: color),
                const SizedBox(width: 7),
                Expanded(
                    child: Tooltip(
                        message: '${translate("ID Server")} · $label',
                        child: Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: color, fontSize: 13)))),
                Icon(Icons.expand_more, size: 17, color: color)
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _AddServer extends StatefulWidget {
  final Set<String> existing;
  const _AddServer(this.existing);
  @override
  State<_AddServer> createState() => _AddServerState();
}

class _AddServerState extends State<_AddServer> {
  final name = TextEditingController();
  final host = TextEditingController();
  final keyText = TextEditingController();
  String? error;

  @override
  void dispose() {
    name.dispose();
    host.dispose();
    keyText.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      final server = MDeskServer(host.text, keyText.text, name.text);
      if (widget.existing.contains(server.host)) {
        setState(() => error = 'duplicate');
        return;
      }
      Navigator.of(context).pop(server);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(
            TextEditingController c, String title, String hint, String code) =>
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: TextField(
              controller: c,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: title,
                hintText: hint,
                errorText: error == code
                    ? translate('Invalid format')
                    : code == 'host' && error == 'duplicate'
                        ? translate('Already exists')
                        : null,
              ),
              onSubmitted: c == keyText ? (_) => _submit() : null,
            ));
    return AlertDialog(
      title: Text(translate('ID Server')),
      content: SingleChildScrollView(
        child: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                field(name, translate('Name'), 'MDesk', 'name'),
                field(host, translate('ID Server'), 'id.example.com:21116',
                    'host'),
                field(keyText, 'Key', 'id_ed25519.pub', 'key'),
              ],
            )),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(translate('Cancel'))),
        ElevatedButton(onPressed: _submit, child: Text(translate('Save'))),
      ],
    );
  }
}
