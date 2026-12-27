import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/profile_session_service.dart';
import '../theme/hg_theme.dart';

typedef ProfileAction = Future<bool> Function(StoredProfile profile);

const _border = Color(0xFF503D4D);
const _muted = Color(0xFFB7A8B3);
const _green = Color(0xFF31C68E);
const _wine = Color(0xFF94194E);
const _yellow = Color(0xFFE9B85D);

class ProfileButton extends StatelessWidget {
  const ProfileButton(
      {required this.onSwitch, required this.onLogout, super.key});

  final ProfileAction onSwitch;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return const SizedBox.shrink();
    return FutureBuilder<StoredProfile?>(
      future: ProfileSessionService.instance.resolveProfile(user),
      builder: (context, snapshot) {
        final profile =
            snapshot.data ?? ProfileSessionService.instance.profileFor(user);
        return InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => ProfileSessionDialog(
              onSwitch: onSwitch,
              onLogout: onLogout,
            ),
          ),
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .08),
              border: Border.all(color: Colors.white.withValues(alpha: .16)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _Avatar(
                initials: _profileInitials(profile),
                size: 31,
              ),
              if (MediaQuery.sizeOf(context).width > 760) ...[
                const SizedBox(width: 10),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_environmentName(profile),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700)),
                      Text(profile?.organizationName ?? 'Organización',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _muted, fontSize: 10)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.keyboard_arrow_down, color: _muted, size: 16),
              ],
            ]),
          ),
        );
      },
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
  bool _loading = true;
  String? _loadError;
  List<StoredProfile> _profiles = const [];
  StoredProfile? _active;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return;
    try {
      final remember = await _service.storage.rememberCurrent();
      final saved = await _service.storage.profiles();
      final active = await _service.resolveProfile(user);
      if (remember && active != null) {
        await _service.storage.saveMetadata(active);
      }
      final profiles = [...saved];
      if (active != null && !profiles.any((item) => item.uid == active.uid)) {
        profiles.insert(0, active);
      } else if (active != null) {
        profiles[profiles.indexWhere((item) => item.uid == active.uid)] =
            active;
      }
      profiles.sort((a, b) => b.lastUsedAt.compareTo(a.lastUsedAt));
      if (!mounted) return;
      setState(() {
        _remember = remember;
        _profiles = profiles;
        _active = active;
        _loading = false;
        _loadError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError =
            'No se pudo consultar la organización. Revisa tu conexión o permisos.';
      });
    }
  }

  Future<void> _switch(StoredProfile profile) async {
    if (profile.uid == Supabase.instance.client.auth.currentUser?.id) return;
    final accepted = await _confirm(
      title: 'Cambiar de perfil',
      message:
          'Se cargarán únicamente los datos de ${profile.organizationName} '
          '(${profile.environment}).',
      confirm: 'Cambiar perfil',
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
    if (!mounted) return;
    if (result.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(result)));
    }
  }

  Future<void> _manage() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ManageProfilesDialog(profiles: _profiles),
    );
    await _load();
  }

  Future<void> _logout() async {
    final confirm = await _confirm(
      title: 'Cerrar sesión actual',
      message: 'Se cerrará únicamente este perfil en el dispositivo.',
      confirm: 'Cerrar sesión',
    );
    if (confirm != true || !mounted) return;
    Navigator.pop(context);
    await widget.onLogout();
  }

  Future<bool?> _confirm(
          {required String title,
          required String message,
          required String confirm}) =>
      showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: context.hg.panel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFF655060))),
          titleTextStyle: const TextStyle(
              color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700),
          contentTextStyle:
              TextStyle(color: context.hg.mutedText, fontSize: 14),
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirm)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) return const SizedBox.shrink();
    final active = _active ?? _service.profileFor(user);
    final width = MediaQuery.sizeOf(context).width;
    return Dialog(
      backgroundColor: context.hg.panel,
      insetPadding:
          EdgeInsets.symmetric(horizontal: width < 450 ? 8 : 24, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxWidth: 438, maxHeight: MediaQuery.sizeOf(context).height - 24),
        child: SingleChildScrollView(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _PanelHeader(
                user: user,
                profile: active,
                loading: _loading,
                error: _loadError),
            _SaveSection(
              value: _remember,
              enabled: !_busy,
              onChanged: (value) async {
                await _service.storage.setRememberCurrent(value);
                await _service.rememberCurrentSession();
                if (mounted) setState(() => _remember = value);
              },
            ),
            _ProfilesSection(
              profiles: _profiles,
              activeUid: user.id,
              busy: _busy,
              onSwitch: _switch,
              onAdd: _add,
            ),
            Container(
              decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Color(0x335E4A59)))),
              child: Row(children: [
                Expanded(
                    child: _FooterButton(
                        label: 'Administrar perfiles',
                        onPressed: _busy ? null : _manage)),
                Expanded(
                    child: _FooterButton(
                        label: 'Cerrar sesión actual',
                        onPressed: _busy ? null : _logout)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader(
      {required this.user,
      required this.profile,
      required this.loading,
      required this.error});
  final User user;
  final StoredProfile? profile;
  final bool loading;
  final String? error;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              colors: [Color(0xFF452536), Color(0xFF261B25)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight),
          border: Border(bottom: BorderSide(color: Color(0x335E4A59))),
        ),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            _Avatar(initials: _profileInitials(profile), size: 43),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(_environmentName(profile),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(user.email ?? 'Sin correo',
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 12)),
                ])),
            if (loading)
              const SizedBox.square(
                  dimension: 16,
                  child:
                      CircularProgressIndicator(strokeWidth: 2, color: _muted))
            else if (error == null)
              const _ActiveBadge(),
          ]),
          const SizedBox(height: 15),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: .13),
                border: Border.all(color: Colors.white.withValues(alpha: .08)),
                borderRadius: BorderRadius.circular(12)),
            child: Column(children: [
              _InfoRow(
                  label: 'Organización',
                  value: profile?.organizationName ?? 'No disponible'),
              const SizedBox(height: 8),
              _InfoRow(label: 'Entorno', value: _environmentType(profile)),
            ]),
          ),
          if (error != null) ...[
            const SizedBox(height: 10),
            Text(error!,
                style: const TextStyle(color: Color(0xFFF1A5B5), fontSize: 11)),
          ],
        ]),
      );
}

class _SaveSection extends StatelessWidget {
  const _SaveSection(
      {required this.value, required this.enabled, required this.onChanged});
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(20),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _SectionTitle('Guardar en este dispositivo'),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: context.hg.input,
                border:
                    Border.all(color: Theme.of(context).colorScheme.outline),
                borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('Recordar este perfil',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700)),
                    SizedBox(height: 4),
                    Text(
                        'Permite cambiar de perfil sin cerrar sesión manualmente.',
                        style: TextStyle(
                            color: _muted, fontSize: 12, height: 1.35)),
                  ])),
              const SizedBox(width: 12),
              _ProfileSwitch(
                  value: value, enabled: enabled, onChanged: onChanged),
            ]),
          ),
          const SizedBox(height: 10),
          const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.lock_outline, color: Color(0xFFA99AA5), size: 13),
            SizedBox(width: 7),
            Expanded(
                child: Text(
                    'Se guarda únicamente la sesión segura. Nunca se almacena la contraseña.',
                    style:
                        TextStyle(color: _muted, fontSize: 11, height: 1.35))),
          ]),
        ]),
      );
}

class _ProfilesSection extends StatelessWidget {
  const _ProfilesSection(
      {required this.profiles,
      required this.activeUid,
      required this.busy,
      required this.onSwitch,
      required this.onAdd});
  final List<StoredProfile> profiles;
  final String activeUid;
  final bool busy;
  final ValueChanged<StoredProfile> onSwitch;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const _SectionTitle('Perfiles disponibles'),
          ...profiles.map((profile) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _ProfileCard(
                    profile: profile,
                    active: profile.uid == activeUid,
                    onTap: busy ? null : () => onSwitch(profile)),
              )),
          CustomPaint(
            painter: _DashedBorderPainter(
                color: busy ? _border : const Color(0xFF78506D)),
            child: InkWell(
              onTap: busy ? null : onAdd,
              borderRadius: BorderRadius.circular(12),
              child: const SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.add, size: 18, color: Color(0xFFE5C2D2)),
                    SizedBox(width: 8),
                    Text('Agregar otro perfil',
                        style: TextStyle(
                            color: Color(0xFFE5C2D2),
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          ),
        ]),
      );
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard(
      {required this.profile, required this.active, required this.onTap});
  final StoredProfile profile;
  final bool active;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final testing = profile.environment.toLowerCase().contains('prueb');
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: active ? _green.withValues(alpha: .07) : context.hg.input,
            border: Border.all(
                color: active
                    ? _green.withValues(alpha: .55)
                    : Theme.of(context).colorScheme.outline),
            borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Container(
              width: 43,
              height: 43,
              decoration: BoxDecoration(
                  color: testing
                      ? _yellow.withValues(alpha: .11)
                      : const Color(0xFF43263A),
                  borderRadius: BorderRadius.circular(12)),
              child: Icon(
                  testing ? Icons.science_outlined : Icons.business_outlined,
                  color: testing ? _yellow : const Color(0xFFE5C2D2),
                  size: 21)),
          const SizedBox(width: 11),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(profile.environment,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                Text(
                    '${profile.organizationName} · ${_environmentType(profile)}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 12)),
              ])),
          if (active)
            const Text('Activa',
                style: TextStyle(
                    color: _green, fontSize: 11, fontWeight: FontWeight.w700))
          else if (testing)
            const _TestingBadge()
          else
            const Icon(Icons.chevron_right, color: _muted, size: 18),
        ]),
      ),
    );
  }
}

class _ManageProfilesDialog extends StatelessWidget {
  const _ManageProfilesDialog({required this.profiles});
  final List<StoredProfile> profiles;

  @override
  Widget build(BuildContext context) => AlertDialog(
        backgroundColor: context.hg.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF655060))),
        titleTextStyle: const TextStyle(
            color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700),
        contentTextStyle: TextStyle(color: context.hg.mutedText, fontSize: 14),
        title: Text('Administrar perfiles (${profiles.length})'),
        content: SizedBox(
            width: 360,
            child: profiles.isEmpty
                ? const Text('No hay perfiles guardados en este dispositivo.')
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: profiles
                        .map((profile) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading:
                                  const Icon(Icons.account_circle_outlined),
                              title: Text(profile.environment),
                              subtitle: Text(profile.email),
                              trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip:
                                      'Eliminar perfil de este dispositivo',
                                  onPressed: () async {
                                    final confirmed = await showDialog<bool>(
                                        context: context,
                                        builder: (_) => AlertDialog(
                                                title: const Text(
                                                    'Eliminar perfil guardado'),
                                                content: Text(
                                                    'Se eliminará ${profile.email} de este dispositivo.'),
                                                actions: [
                                                  TextButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                              context, false),
                                                      child: const Text(
                                                          'Cancelar')),
                                                  FilledButton(
                                                      onPressed: () =>
                                                          Navigator.pop(
                                                              context, true),
                                                      child: const Text(
                                                          'Eliminar'))
                                                ]));
                                    if (confirmed == true && context.mounted) {
                                      await ProfileSessionService
                                          .instance.storage
                                          .removeProfile(profile.uid);
                                      if (context.mounted) {
                                        Navigator.pop(context);
                                      }
                                    }
                                  }),
                            ))
                        .toList())),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'))
        ],
      );
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.initials, required this.size});
  final String initials;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
              colors: [Color(0xFFD15180), Color(0xFF7B1748)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight)),
      child: Text(initials,
          style: TextStyle(
              color: Colors.white,
              fontSize: size * .34,
              fontWeight: FontWeight.w800)));
}

class _ActiveBadge extends StatelessWidget {
  const _ActiveBadge();
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
          color: _green.withValues(alpha: .11),
          border: Border.all(color: _green.withValues(alpha: .25)),
          borderRadius: BorderRadius.circular(99)),
      child: const Row(mainAxisSize: MainAxisSize.min, children: [
        DecoratedBox(
            decoration: BoxDecoration(color: _green, shape: BoxShape.circle),
            child: SizedBox(width: 7, height: 7)),
        SizedBox(width: 6),
        Text('Activa',
            style: TextStyle(
                color: Color(0xFF94E9C9),
                fontSize: 10,
                fontWeight: FontWeight.w700))
      ]));
}

class _TestingBadge extends StatelessWidget {
  const _TestingBadge();
  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
          color: _yellow.withValues(alpha: .1),
          border: Border.all(color: _yellow.withValues(alpha: .24)),
          borderRadius: BorderRadius.circular(99)),
      child: const Text('PRUEBAS',
          style: TextStyle(
              color: Color(0xFFF2CA79),
              fontSize: 9,
              fontWeight: FontWeight.w700)));
}

class _ProfileSwitch extends StatelessWidget {
  const _ProfileSwitch(
      {required this.value, required this.enabled, required this.onChanged});
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => GestureDetector(
      onTap: enabled ? () => onChanged(!value) : null,
      child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 45,
          height: 25,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
              color: value ? _wine : const Color(0xFF564452),
              borderRadius: BorderRadius.circular(99)),
          child: AnimatedAlign(
              duration: const Duration(milliseconds: 180),
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(
                  width: 19,
                  height: 19,
                  decoration: const BoxDecoration(
                      color: Colors.white, shape: BoxShape.circle)))));
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Row(children: [
        SizedBox(
            width: 92,
            child: Text(label,
                style: const TextStyle(color: _muted, fontSize: 11))),
        Expanded(
            child: Text(value,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 11)))
      ]);
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.value);
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Text(value.toUpperCase(),
          style: const TextStyle(
              color: _muted,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.25)));
}

class _FooterButton extends StatelessWidget {
  const _FooterButton({required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
          foregroundColor: _muted,
          minimumSize: const Size.fromHeight(45),
          shape: const RoundedRectangleBorder()),
      child: Text(label, style: const TextStyle(fontSize: 11)));
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Offset.zero & size, const Radius.circular(12)));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 5), paint);
        distance += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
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
  bool _showPassword = false;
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
          backgroundColor: context.hg.panel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFF655060))),
          titleTextStyle: const TextStyle(
              color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700),
          contentTextStyle:
              TextStyle(color: context.hg.mutedText, fontSize: 14),
          title: const Text('Agregar otro perfil'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo')),
            const SizedBox(height: 10),
            TextField(
                controller: _password,
                obscureText: !_showPassword,
                decoration: InputDecoration(
                    labelText: 'Contraseña',
                    suffixIcon: IconButton(
                        tooltip: 'Mostrar u ocultar contraseña',
                        onPressed: _busy
                            ? null
                            : () =>
                                setState(() => _showPassword = !_showPassword),
                        icon: Icon(_showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined)))),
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

String _environmentName(StoredProfile? profile) =>
    profile?.environment.isNotEmpty == true ? profile!.environment : 'Perfil';

String _environmentType(StoredProfile? profile) {
  if (profile?.environment.toLowerCase().contains('prueb') == true) {
    return 'Datos de prueba aislados';
  }
  return profile?.environment.toLowerCase().contains('produ') == true
      ? 'Datos reales'
      : 'No definido';
}

String _profileInitials(StoredProfile? profile) =>
    _initialsFrom(profile?.organizationName, profile?.email);

String _initialsFrom(String? organization, String? email) {
  final value = (organization?.trim().isNotEmpty == true
          ? organization!.trim()
          : (email ?? '').split('@').first)
      .replaceAll(RegExp(r'[^A-Za-zÀ-ÿ0-9 ]'), ' ')
      .trim();
  if (value.isEmpty) return 'HG';
  final words =
      value.split(RegExp(r'\s+')).where((item) => item.isNotEmpty).toList();
  if (words.length > 1) return '${words.first[0]}${words[1][0]}'.toUpperCase();
  return value.substring(0, value.length >= 2 ? 2 : 1).toUpperCase();
}
