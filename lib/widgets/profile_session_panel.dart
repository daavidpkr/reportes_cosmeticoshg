import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/profile_session_service.dart';

typedef ProfileAction = Future<bool> Function(StoredProfile profile);

class ProfileButton extends StatelessWidget {
  const ProfileButton({
    required this.onSwitch,
    required this.onLogout,
    super.key,
  });

  final ProfileAction onSwitch;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    final profile = ProfileSessionService.instance.profileFor(user!);
    final initials = _initials(profile?.organizationName ?? 'HG');
    return IconButton(
      tooltip: 'Perfil',
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => ProfileSessionDialog(
          onSwitch: onSwitch,
          onLogout: onLogout,
        ),
      ),
      icon: CircleAvatar(
        radius: 17,
        backgroundColor: const Color(0xFFA84D70),
        child: Text(initials,
            style: const TextStyle(color: Colors.white, fontSize: 11)),
      ),
    );
  }
}

class ProfileSessionDialog extends StatefulWidget {
  const ProfileSessionDialog(
      {required this.onSwitch, required this.onLogout, super.key});

  final ProfileAction onSwitch;
  final Future<void> Function() onLogout;

  @override
  State<ProfileSessionDialog> createState() => _ProfileSessionDialogState();
}

class _ProfileSessionDialogState extends State<ProfileSessionDialog> {
  final _service = ProfileSessionService.instance;
  bool _remember = false;
  bool _busy = false;
  List<StoredProfile> _profiles = const [];
  StoredProfile? _active;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final remember = await _service.storage.rememberCurrent();
    final profiles = await _service.storage.profiles();
    final user = Supabase.instance.client.auth.currentUser;
    final active = user == null ? null : await _service.resolveProfile(user);
    if (mounted)
      setState(() {
        _remember = remember;
        _profiles = profiles;
        _active = active;
      });
  }

  Future<void> _switch(StoredProfile profile) async {
    if (profile.uid == Supabase.instance.client.auth.currentUser?.id) return;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cambiar de perfil'),
        content: Text(
            'Se cargarán únicamente los datos de ${profile.organizationName} (${profile.environment}).'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cambiar perfil')),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    setState(() => _busy = true);
    final ok = await widget.onSwitch(profile);
    if (mounted) setState(() => _busy = false);
    if (ok && mounted) Navigator.pop(context);
  }

  Future<void> _add() async {
    final result = await showDialog<String>(
        context: context, builder: (_) => const _AddProfileDialog());
    if (result == null || !mounted) return;
    await _load();
    if (result.isNotEmpty)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result)));
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cerrar sesión actual'),
        content:
            const Text('Se cerrará únicamente este perfil en el dispositivo.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Cerrar sesión')),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    Navigator.pop(context);
    await widget.onLogout();
  }

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser!;
    final active = _active ?? _service.profileFor(user);
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(22, 20, 16, 8),
      contentPadding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
      title: Row(children: [
        const Icon(Icons.account_circle_outlined),
        const SizedBox(width: 10),
        Expanded(child: Text(active?.environment ?? 'Perfil')),
        if (_busy)
          const SizedBox.square(
              dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
      ]),
      content: SingleChildScrollView(
        child: SizedBox(
            width: 370,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(user.email ?? 'Sin correo',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  _InfoCard(profile: active),
                  const SizedBox(height: 12),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Recordar este perfil'),
                    subtitle: const Text('Nunca se guarda la contraseña.'),
                    value: _remember,
                    onChanged: _busy
                        ? null
                        : (value) async {
                            await _service.storage.setRememberCurrent(value);
                            await _service.rememberCurrentSession();
                            if (mounted) setState(() => _remember = value);
                          },
                  ),
                  const Divider(),
                  Text('PERFILES DISPONIBLES',
                      style: Theme.of(context).textTheme.labelSmall),
                  const SizedBox(height: 8),
                  ..._profiles.map((profile) => ListTile(
                        dense: true,
                        leading: Icon(
                            profile.environment.toLowerCase().contains('prueb')
                                ? Icons.science_outlined
                                : Icons.business_outlined),
                        title: Text(profile.environment),
                        subtitle: Text(profile.organizationName),
                        trailing: profile.uid == user.id
                            ? const Text('Activa')
                            : const Icon(Icons.chevron_right),
                        onTap: () => _switch(profile),
                      )),
                  OutlinedButton.icon(
                      onPressed: _busy ? null : _add,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Agregar otro perfil')),
                ])),
      ),
      actions: [
        TextButton(
            onPressed: _busy
                ? null
                : () async {
                    await _service.forgetCurrentSession();
                    if (mounted) Navigator.pop(context);
                  },
            child: const Text('Eliminar perfil de este dispositivo')),
        TextButton(
            onPressed: _busy ? null : _logout,
            child: const Text('Cerrar sesión actual')),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.profile});
  final StoredProfile? profile;
  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Organización', style: Theme.of(context).textTheme.labelSmall),
            Text(profile?.organizationName ?? 'No disponible'),
            const SizedBox(height: 8),
            Text('Entorno', style: Theme.of(context).textTheme.labelSmall),
            Text(profile?.environment ?? 'No definido'),
          ])));
}

class _AddProfileDialog extends StatefulWidget {
  const _AddProfileDialog();
  @override
  State<_AddProfileDialog> createState() => _AddProfileDialogState();
}

class _AddProfileDialogState extends State<_AddProfileDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _remember = true;
  bool _busy = false;
  String? _error;
  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await ProfileSessionService.instance.signInAdditional(
        email: _email.text, password: _password.text, remember: _remember);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    Navigator.pop(context, 'Perfil agregado correctamente.');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('Agregar otro perfil'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo')),
            const SizedBox(height: 10),
            TextField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Contraseña')),
            SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Recordar este perfil'),
                value: _remember,
                onChanged: _busy ? null : (v) => setState(() => _remember = v)),
            if (_error != null)
              Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error))
          ]),
          actions: [
            TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Agregar'))
          ]);
}

String _initials(String value) {
  final words = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((item) => item.isNotEmpty)
      .toList();
  if (words.isEmpty) return 'HG';
  return words
      .take(2)
      .map((word) => word.characters.first.toUpperCase())
      .join();
}
