import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

void main() => runApp(const VaultoraApp());

const _ink = Color(0xFF101426);
const _panel = Color(0xFF1B2340);
const _purple = Color(0xFF8B7CFF);
const _mint = Color(0xFF5CE1C2);

class VaultoraApp extends StatelessWidget {
  const VaultoraApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Vaultora',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: _ink,
      colorScheme: ColorScheme.fromSeed(seedColor: _purple, brightness: Brightness.dark),
      useMaterial3: true,
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: _panel,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      ),
    ),
    home: const VaultGate(),
  );
}

class VaultGate extends StatefulWidget {
  const VaultGate({super.key});
  @override
  State<VaultGate> createState() => _VaultGateState();
}

class _VaultGateState extends State<VaultGate> {
  static const _storage = FlutterSecureStorage();
  final _crypto = _VaultCrypto();
  final _password = TextEditingController();
  bool _busy = false, _configured = false;
  String? _error;

  @override
  void initState() { super.initState(); _check(); }

  Future<void> _check() async {
    final salt = await _storage.read(key: 'vault_salt');
    if (mounted) setState(() => _configured = salt != null);
  }

  Future<void> _submit() async {
    final p = _password.text;
    if (p.length < 8) { setState(() => _error = 'Use at least 8 characters.'); return; }
    setState(() { _busy = true; _error = null; });
    try {
      final saltText = await _storage.read(key: 'vault_salt');
      late final SecretKey key;
      if (saltText == null) {
        final salt = _crypto.randomBytes(16);
        await _storage.write(key: 'vault_salt', value: base64Encode(salt));
        key = await _crypto.derive(p, salt);
        final docs = await getApplicationSupportDirectory();
        await _crypto.writeIndex(File('${docs.path}/vault.index'), key, {'folders': [], 'files': []});
        if (mounted) setState(() => _configured = true);
      } else {
        key = await _crypto.derive(p, base64Decode(saltText));
        final docs = await getApplicationSupportDirectory();
        final index = File('${docs.path}/vault.index');
        if (!await index.exists()) throw Exception('Vault data is missing. Do not reset the app storage.');
        await _crypto.readIndex(index, key); // Authenticates the password.
      }
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => VaultHome(keyMaterial: key)));
    } catch (_) {
      setState(() => _error = 'Incorrect password or vault data could not be unlocked.');
    } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  void dispose() { _password.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(26), child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 30),
        Container(height: 88, width: 88, decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_purple, Color(0xFF5B9BFF)]),
          borderRadius: BorderRadius.circular(28), boxShadow: [BoxShadow(color: _purple.withOpacity(.25), blurRadius: 28)],
        ), child: const Icon(Icons.shield_rounded, size: 48, color: Colors.white)),
        const SizedBox(height: 28),
        const Text('VAULTORA', style: TextStyle(fontSize: 15, letterSpacing: 5, fontWeight: FontWeight.w800, color: _mint)),
        const SizedBox(height: 12),
        Text(_configured ? 'Your private space.' : 'Your privacy,\\nyour control.', style: const TextStyle(fontSize: 34, height: 1.12, fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        Text(_configured ? 'Enter your master password to unlock your encrypted vault.' : 'Create a master password to protect your personal files offline.', style: TextStyle(color: Colors.white.withOpacity(.65), fontSize: 15, height: 1.5)),
        const SizedBox(height: 30),
        TextField(controller: _password, obscureText: true, onSubmitted: (_) => _submit(),
          decoration: InputDecoration(labelText: _configured ? 'Master password' : 'Create master password', prefixIcon: const Icon(Icons.lock_outline), suffixIcon: IconButton(icon: const Icon(Icons.visibility_outlined), onPressed: () {}))),
        if (!_configured) ...[
          const SizedBox(height: 9),
          Text('Choose at least 8 characters. There is no password recovery service.', style: TextStyle(color: Colors.white.withOpacity(.5), fontSize: 12)),
        ],
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 12), child: Text(_error!, style: const TextStyle(color: Colors.redAccent))),
        const SizedBox(height: 22),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: _purple, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 18), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          onPressed: _busy ? null : _submit,
          child: _busy ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_configured ? 'UNLOCK VAULT' : 'CREATE SECURE VAULT', style: const TextStyle(fontWeight: FontWeight.bold, letterSpacing: 1)),
        ),
        const SizedBox(height: 22),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.wifi_off_rounded, size: 16, color: _mint),
          const SizedBox(width: 8),
          Text('OFFLINE • ENCRYPTED • PRIVATE', style: TextStyle(color: Colors.white.withOpacity(.45), fontSize: 10, letterSpacing: 1.1)),
        ]),
      ]),
    )))),
  );
}

class _VaultCrypto {
  final _aead = AesGcm.with256bits();
  final _pbkdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: 210000, bits: 256);
  List<int> randomBytes(int n) {
    final r = Random.secure();
    return List<int>.generate(n, (_) => r.nextInt(256));
  }
  Future<SecretKey> derive(String password, List<int> salt) => _pbkdf.deriveKey(
    secretKey: SecretKey(utf8.encode(password)), nonce: salt);
  Future<List<int>> encrypt(List<int> bytes, SecretKey key) async {
    final box = await _aead.encrypt(bytes, secretKey: key);
    return [...box.nonce, ...box.mac.bytes, ...box.cipherText];
  }
  Future<List<int>> decrypt(List<int> packed, SecretKey key) async {
    if (packed.length < 28) throw Exception('Invalid encrypted data');
    final box = SecretBox(packed.sublist(28), nonce: packed.sublist(0, 12), mac: Mac(packed.sublist(12, 28)));
    return await _aead.decrypt(box, secretKey: key);
  }
  Future<void> writeIndex(File file, SecretKey key, Map<String, dynamic> data) async {
    await file.writeAsBytes(await encrypt(utf8.encode(jsonEncode(data)), key), flush: true);
  }
  Future<Map<String, dynamic>> readIndex(File file, SecretKey key) async =>
      jsonDecode(utf8.decode(await decrypt(await file.readAsBytes(), key))) as Map<String, dynamic>;
}

class VaultHome extends StatefulWidget {
  final SecretKey keyMaterial;
  const VaultHome({super.key, required this.keyMaterial});
  @override
  State<VaultHome> createState() => _VaultHomeState();
}

class _VaultHomeState extends State<VaultHome> {
  final _crypto = _VaultCrypto();
  Map<String, dynamic> _index = {'folders': [], 'files': []};
  String? _folderId;
  String _folderName = 'My Vault';
  bool _loading = true;

  Future<File> get _indexFile async {
    final d = await getApplicationSupportDirectory();
    return File('${d.path}/vault.index');
  }
  Future<Directory> get _vaultDir async {
    final d = await getApplicationSupportDirectory();
    final v = Directory('${d.path}/vault_data');
    if (!await v.exists()) await v.create(recursive: true);
    return v;
  }
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try { _index = await _crypto.readIndex(await _indexFile, widget.keyMaterial); }
    catch (_) { _index = {'folders': [], 'files': []}; }
    if (mounted) setState(() => _loading = false);
  }
  Future<void> _save() async => _crypto.writeIndex(await _indexFile, widget.keyMaterial, _index);
  String _id() => '${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(999999)}';

  Future<void> _newFolder() async {
    final name = TextEditingController(), pass = TextEditingController();
    final result = await showDialog<List<String>>(context: context, builder: (c) => AlertDialog(
      title: const Text('Create folder'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Folder name')),
        const SizedBox(height: 12),
        TextField(controller: pass, obscureText: true, decoration: const InputDecoration(labelText: 'Folder password (optional)')),
      ]),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('CANCEL')), FilledButton(onPressed: () {
        if (name.text.trim().isNotEmpty) Navigator.pop(c, [name.text.trim(), pass.text]);
      }, child: const Text('CREATE'))],
    ));
    if (result == null) return;
    final f = <String, dynamic>{'id': _id(), 'name': result[0], 'passwordSalt': '', 'passwordHash': ''};
    if (result[1].isNotEmpty) {
      if (result[1].length < 6) { _message('Folder password must be at least 6 characters.'); return; }
      final salt = _crypto.randomBytes(16);
      final k = await _crypto.derive(result[1], salt);
      f['passwordSalt'] = base64Encode(salt);
      f['passwordHash'] = base64Encode(await k.extractBytes());
    }
    (_index['folders'] as List).add(f);
    await _save(); if (mounted) setState(() {});
  }

  Future<void> _openFolder(Map<String, dynamic> folder) async {
    if ((folder['passwordHash'] as String).isNotEmpty) {
      final p = TextEditingController();
      final entered = await showDialog<String>(context: context, builder: (c) => AlertDialog(
        title: Text('Unlock ${folder['name']}'),
        content: TextField(controller: p, obscureText: true, decoration: const InputDecoration(labelText: 'Folder password')),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('CANCEL')), FilledButton(onPressed: () => Navigator.pop(c, p.text), child: const Text('UNLOCK'))],
      ));
      if (entered == null) return;
      final k = await _crypto.derive(entered, base64Decode(folder['passwordSalt']));
      final hash = base64Encode(await k.extractBytes());
      if (hash != folder['passwordHash']) { _message('Wrong folder password.'); return; }
    }
    setState(() { _folderId = folder['id']; _folderName = folder['name']; });
  }

  Future<void> _importFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(allowMultiple: true, withData: true);
      if (result == null) return;
      for (final picked in result.files) {
        final bytes = picked.bytes;
        if (bytes == null) { _message('Could not read ${picked.name}.'); continue; }
        final id = _id();
        final encrypted = await _crypto.encrypt(bytes, widget.keyMaterial);
        final file = File('${(await _vaultDir).path}/$id.vlt');
        await file.writeAsBytes(encrypted, flush: true);
        (_index['files'] as List).add({
          'id': id, 'name': picked.name, 'size': picked.size,
          'folderId': _folderId, 'stored': '$id.vlt',
        });
      }
      await _save(); if (mounted) setState(() {});
      _message('Files encrypted and added to your vault.');
    } catch (e) { _message('Import failed: $e'); }
  }

  Future<void> _deleteFile(Map<String, dynamic> item) async {
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
      title: const Text('Delete from vault?'), content: Text('Delete "${item['name']}" permanently from this vault?'),
      actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCEL')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('DELETE'))],
    ));
    if (yes != true) return;
    try { await File('${(await _vaultDir).path}/${item['stored']}').delete(); } catch (_) {}
    (_index['files'] as List).removeWhere((x) => x['id'] == item['id']);
    await _save(); if (mounted) setState(() {});
  }

  Future<void> _exportFile(Map<String, dynamic> item) async {
    try {
      final raw = await File('${(await _vaultDir).path}/${item['stored']}').readAsBytes();
      final clear = await _crypto.decrypt(raw, widget.keyMaterial);
      final temp = await getTemporaryDirectory();
      final safeName = (item['name'] as String).replaceAll(RegExp(r'[/\\]'), '_');
      final out = File('${temp.path}/$safeName');
      await out.writeAsBytes(clear, flush: true);
      _message('Decrypted copy saved temporarily at: ${out.path}. Remove it after use.');
    } catch (e) { _message('Could not decrypt file: $e'); }
  }

  void _message(String s) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s))); }

  @override
  Widget build(BuildContext context) {
    final folders = (_index['folders'] as List).cast<Map<String, dynamic>>();
    final allFiles = (_index['files'] as List).cast<Map<String, dynamic>>();
    final files = allFiles.where((f) => f['folderId'] == _folderId).toList();
    return Scaffold(
      appBar: AppBar(
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_folderId == null ? 'Vaultora' : _folderName, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text('YOUR PRIVATE SPACE', style: TextStyle(fontSize: 9, letterSpacing: 2, color: _mint.withOpacity(.9))),
        ]),
        actions: [
          if (_folderId != null) IconButton(tooltip: 'Back to vault', onPressed: () => setState(() => _folderId = null), icon: const Icon(Icons.home_outlined)),
          IconButton(tooltip: 'Lock app', onPressed: () => Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const VaultGate()), (_) => false), icon: const Icon(Icons.lock_outline)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _purple, foregroundColor: Colors.white,
        onPressed: _importFiles, icon: const Icon(Icons.add), label: const Text('ADD FILES'),
      ),
      body: _loading ? const Center(child: CircularProgressIndicator()) : RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(18, 10, 18, 110), children: [
          Container(padding: const EdgeInsets.all(22), decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF39346F), Color(0xFF202D50)]),
            borderRadius: BorderRadius.circular(24),
          ), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Privacy protected.', style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold)),
              const SizedBox(height: 7),
              Text('Your files are encrypted on this device.', style: TextStyle(color: Colors.white.withOpacity(.7), fontSize: 12)),
            ])),
            const Icon(Icons.verified_user_rounded, size: 48, color: _mint),
          ])),
          const SizedBox(height: 25),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('FOLDERS', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
            TextButton.icon(onPressed: _newFolder, icon: const Icon(Icons.create_new_folder_outlined, size: 18), label: const Text('NEW')),
          ]),
          if (_folderId == null && folders.isEmpty)
            _empty('No folders yet', 'Create a folder to organise your private files.', Icons.folder_open_outlined),
          if (_folderId == null) ...folders.map((f) => _folderTile(f)),
          const SizedBox(height: 22),
          Text(_folderId == null ? 'VAULT FILES' : 'FILES IN $_folderName'.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
          const SizedBox(height: 10),
          if (files.isEmpty) _empty('Nothing here yet', 'Tap Add Files to encrypt photos, videos or documents.', Icons.lock_person_outlined),
          ...files.map(_fileTile),
          const SizedBox(height: 20),
          Text('SECURITY TIP: Importing creates an encrypted copy. The original file remains in its original location until you delete it yourself.', style: TextStyle(color: Colors.white.withOpacity(.45), fontSize: 11, height: 1.5)),
        ]),
      ),
    );
  }

  Widget _folderTile(Map<String, dynamic> f) => Container(
    margin: const EdgeInsets.only(top: 9),
    decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(17)),
    child: ListTile(
      onTap: () => _openFolder(f),
      leading: Container(width: 44, height: 44, decoration: BoxDecoration(color: _purple.withOpacity(.16), borderRadius: BorderRadius.circular(13)), child: const Icon(Icons.folder_rounded, color: _purple)),
      title: Text(f['name'], style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text((f['passwordHash'] as String).isNotEmpty ? 'Password protected' : 'Private folder', style: TextStyle(color: Colors.white.withOpacity(.5), fontSize: 12)),
      trailing: Icon((f['passwordHash'] as String).isNotEmpty ? Icons.lock_outline : Icons.chevron_right, color: _mint),
    ),
  );

  Widget _fileTile(Map<String, dynamic> f) {
    final name = f['name'] as String;
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
    final icon = ['jpg','jpeg','png','gif','webp'].contains(ext) ? Icons.image_outlined :
      ['mp4','mov','mkv','avi'].contains(ext) ? Icons.movie_outlined :
      ['pdf','doc','docx','txt','xls','xlsx'].contains(ext) ? Icons.description_outlined : Icons.insert_drive_file_outlined;
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        leading: Icon(icon, color: _mint, size: 27),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${_size(f['size'] as int)} • encrypted', style: TextStyle(color: Colors.white.withOpacity(.5), fontSize: 11)),
        trailing: PopupMenuButton<String>(
          onSelected: (v) { if (v == 'export') _exportFile(f); if (v == 'delete') _deleteFile(f); },
          itemBuilder: (_) => const [PopupMenuItem(value: 'export', child: Text('Decrypt temporary copy')), PopupMenuItem(value: 'delete', child: Text('Delete from vault'))],
        ),
      ),
    );
  }

  Widget _empty(String title, String subtitle, IconData icon) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 22),
    child: Column(children: [
      Icon(icon, size: 38, color: Colors.white.withOpacity(.25)),
      const SizedBox(height: 10),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 5),
      Text(subtitle, textAlign: TextAlign.center, style: TextStyle(color: Colors.white.withOpacity(.45), fontSize: 12)),
    ]),
  );
  String _size(int n) {
    if (n < 1024) return '$n B';
    if (n < 1024*1024) return '${(n/1024).toStringAsFixed(1)} KB';
    if (n < 1024*1024*1024) return '${(n/(1024*1024)).toStringAsFixed(1)} MB';
    return '${(n/(1024*1024*1024)).toStringAsFixed(2)} GB';
  }
}
