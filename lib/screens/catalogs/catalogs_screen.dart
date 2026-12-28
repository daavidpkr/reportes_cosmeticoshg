import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../../models/catalog.dart';
import '../../services/catalog_cache_service.dart';
import '../../services/catalog_file_error.dart';
import '../../services/catalog_pdf_service.dart';
import '../../services/catalog_repository.dart';
import '../../services/document_download_service.dart';
import '../../theme/hg_theme.dart';
import '../../widgets/hg_menu_widgets.dart';
import 'catalog_cover.dart';
import 'catalog_viewer_screen.dart';

class CatalogsScreen extends StatefulWidget {
  const CatalogsScreen({
    this.repository,
    this.cache,
    this.downloads,
    super.key,
  });

  final CatalogRepository? repository;
  final CatalogCacheService? cache;
  final DocumentDownloadService? downloads;

  @override
  State<CatalogsScreen> createState() => _CatalogsScreenState();
}

class _CatalogsScreenState extends State<CatalogsScreen> {
  static const _pageSize = 12;
  late final CatalogRepository _repository;
  late final CatalogCacheService _cache;
  late final CatalogPdfService _pdfFiles;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final Map<String, Uint8List> _covers = {};
  final Map<String, Future<Uint8List?>> _coverRequests = {};
  final Map<String, double> _progress = {};
  final Set<String> _downloaded = {};
  final Set<String> _invalidFiles = {};
  List<Catalog> _catalogs = [];
  CatalogFilter _filter = CatalogFilter.all;
  Timer? _debounce;
  int _listGeneration = 0;
  int _listRequestId = 0;
  String _loadedQuery = '';
  CatalogFilter _loadedFilter = CatalogFilter.all;
  bool _loading = true;
  bool _initialLoading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? SupabaseCatalogRepository();
    _cache = widget.cache ?? CatalogCacheService();
    _pdfFiles = CatalogPdfService(repository: _repository, cache: _cache);
    _scroll.addListener(_onScroll);
    unawaited(_retryCleanup());
    unawaited(_refreshAll());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _listGeneration++;
    _scroll.removeListener(_onScroll);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 500 &&
        !_initialLoading &&
        !_loading &&
        !_loadingMore &&
        _hasMore) {
      unawaited(_load());
    }
  }

  Future<void> _load({bool reset = false}) async {
    final generation = reset ? ++_listGeneration : _listGeneration;
    final requestId = ++_listRequestId;
    final query = _search.text;
    final filter = _filter;
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _loadingMore = true);
    }
    try {
      final offset = reset ? 0 : _catalogs.length;
      final rows = await _repository.list(
        offset: offset,
        limit: _pageSize,
        query: query,
        filter: filter,
        includeAdministration: true,
      );
      if (!mounted ||
          generation != _listGeneration ||
          requestId != _listRequestId) {
        return;
      }
      setState(() {
        final sameScope = query == _loadedQuery && filter == _loadedFilter;
        final preserveCurrent =
            reset && rows.isEmpty && _catalogs.isNotEmpty && sameScope;
        if (!preserveCurrent) {
          _catalogs = reset ? rows : [..._catalogs, ...rows];
          if (reset) {
            _loadedQuery = query;
            _loadedFilter = filter;
          }
        }
        _hasMore = rows.length == _pageSize;
        _error = preserveCurrent
            ? 'La actualización devolvió una respuesta vacía. Se conserva el último listado disponible.'
            : null;
      });
      for (final catalog in rows) {
        if (await _cache.isDownloaded(catalog) &&
            mounted &&
            generation == _listGeneration &&
            requestId == _listRequestId) {
          setState(() => _downloaded.add(catalog.id));
        }
      }
    } catch (error) {
      final cached = reset ? await _cache.cachedCatalogs() : <Catalog>[];
      if (!mounted ||
          generation != _listGeneration ||
          requestId != _listRequestId) {
        return;
      }
      setState(() {
        if (reset && _catalogs.isEmpty && cached.isNotEmpty) {
          _catalogs = cached
              .where((item) =>
                  item.title.toLowerCase().contains(query.toLowerCase()) &&
                  catalogMatchesFilter(item, filter))
              .toList();
          _downloaded.addAll(cached.map((item) => item.id));
          _hasMore = false;
          _error = 'Sin conexión: mostrando catálogos descargados.';
        } else if (_catalogs.isNotEmpty) {
          _error =
              'No se pudieron actualizar los catálogos. Se conserva el último listado disponible: $error';
        } else {
          _error = 'No se pudieron cargar los catálogos: $error';
        }
      });
    } finally {
      if (mounted &&
          generation == _listGeneration &&
          requestId == _listRequestId) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _refreshAll() async {
    try {
      await _load(reset: true);
    } finally {
      if (mounted && _initialLoading) {
        setState(() => _initialLoading = false);
      }
    }
  }

  void _searchChanged(String _) {
    _debounce?.cancel();
    _debounce =
        Timer(const Duration(milliseconds: 350), () => _load(reset: true));
  }

  Future<Uint8List?> _cover(Catalog catalog) async {
    if (_covers[catalog.id] case final cover?) return cover;
    try {
      final cached = await _cache.cover(catalog);
      if (cached != null) return _covers[catalog.id] = cached;
      if (catalog.coverPath == null) return null;
      return _covers[catalog.id] =
          await _repository.download(catalog.coverPath!);
    } catch (error) {
      logCatalogFileError(CatalogFileStage.cache, error, catalogId: catalog.id);
      return null;
    }
  }

  Future<CachedCatalogFile?> _ensureDownloaded(Catalog catalog) async {
    setState(() => _progress[catalog.id] = 0);
    try {
      final file = await _pdfFiles.obtain(
        catalog,
        onProgress: (value) {
          if (mounted) setState(() => _progress[catalog.id] = value);
        },
        loadCover: () => _cover(catalog),
      );
      if (!mounted) return file;
      setState(() {
        if (file.cachedVersion == catalog.version) {
          _downloaded.add(catalog.id);
          _invalidFiles.remove(catalog.id);
        }
      });
      return file;
    } catch (error) {
      final status = error is CatalogFileException ? error.httpStatus : null;
      final stage = error is CatalogFileException
          ? error.stage
          : CatalogFileStage.httpDownload;
      logCatalogFileError(stage, error,
          httpStatus: status, catalogId: catalog.id);
      if (mounted) {
        if (error is CatalogFileException &&
            (error.stage == CatalogFileStage.validation ||
                error.stage == CatalogFileStage.metadata ||
                error.httpStatus == 404)) {
          setState(() => _invalidFiles.add(catalog.id));
        }
        _message(
          error is CatalogFileException
              ? error.toString()
              : 'No se pudo descargar el PDF. Inténtalo nuevamente.',
          error: true,
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _progress.remove(catalog.id));
    }
  }

  bool _fileActionsEnabled(Catalog catalog) =>
      catalog.canOpen && !_invalidFiles.contains(catalog.id);

  Future<void> _view(Catalog catalog) async {
    final file = await _ensureDownloaded(catalog);
    if (!mounted || file == null) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CatalogViewerScreen(
        catalog: catalog,
        bytes: file.bytes,
        localPath: file.localPath,
        cachedVersion: file.cachedVersion,
        downloads: widget.downloads,
      ),
    ));
  }

  Future<void> _download(Catalog catalog) async {
    final file = await _ensureDownloaded(catalog);
    if (file == null || !mounted) return;
    if (file.hasNewerVersion) {
      _message(
          'No se pudo descargar la versión ${catalog.version}; se conservó la versión ${file.cachedVersion} sin conexión.',
          error: true);
      return;
    }
    try {
      final saved = await (widget.downloads ?? DocumentDownloadService()).save(
        bytes: file.bytes,
        fileName: safeCatalogFileName(catalog.title, file.cachedVersion),
        mimeType: 'application/pdf',
      );
      if (mounted) _message(saved.confirmationMessage);
    } catch (error) {
      logCatalogFileError(CatalogFileStage.export, error,
          catalogId: catalog.id);
      if (mounted) {
        _message('El navegador no pudo guardar el PDF.', error: true);
      }
    }
  }

  Future<void> _retryCleanup() async {
    final paths = await _cache.storageCleanupQueue();
    if (paths.isEmpty) return;
    try {
      await _repository.removeObjects(paths);
      await _cache.clearStorageCleanup(paths);
    } catch (_) {
      // Se reintentará al abrir nuevamente el módulo.
    }
  }

  Future<void> _edit([Catalog? catalog]) async {
    final input = await showDialog<_CatalogFormResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _CatalogFormDialog(catalog: catalog),
    );
    if (input == null || !mounted) return;
    try {
      if (catalog == null) {
        final draft = await _repository.createDraft(input.title, input.order);
        if (!input.publish) {
          _message('Borrador creado.');
        } else {
          await _publishNew(draft, input);
          _message('Catálogo publicado.');
        }
      } else if (input.pdf == null) {
        await _repository.saveMetadata(catalog,
            title: input.title, order: input.order);
        _message('Cambios guardados.');
      } else {
        await _replaceOrPublish(catalog, input);
        _message(catalog.status == CatalogStatus.borrador
            ? 'Catálogo publicado.'
            : 'Nueva versión publicada.');
      }
      await _refreshAll();
    } catch (error) {
      if (mounted) {
        _message('No se pudieron guardar los cambios: $error', error: true);
      }
    }
  }

  Future<void> _publishNew(CatalogDraft draft, _CatalogFormResult input) async {
    final uploaded = <String>[];
    try {
      await _repository.upload(draft.filePath, input.pdf!, 'application/pdf');
      uploaded.add(draft.filePath);
      await _repository.upload(draft.coverPath, input.cover!, input.coverMime);
      uploaded.add(draft.coverPath);
      final shell = Catalog(
        id: draft.id,
        organizationId: '',
        title: input.title,
        version: draft.version,
        status: CatalogStatus.borrador,
        active: true,
        order: input.order,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );
      await _repository.publish(
        catalog: shell,
        title: input.title,
        filePath: draft.filePath,
        coverPath: draft.coverPath,
        pageCount: input.pages,
        replaceFile: false,
        order: input.order,
      );
    } catch (error) {
      final state = await _publicationState(draft.id, draft.filePath);
      if (state != true) {
        if (state == false) await _compensate(uploaded);
        throw StateError(state == null
            ? 'No se pudo confirmar la publicación. Los archivos se conservaron para no dañar un posible registro publicado: $error'
            : '$error');
      }
    }
  }

  Future<void> _replaceOrPublish(
      Catalog catalog, _CatalogFormResult input) async {
    if (!input.publish) {
      await _repository.saveMetadata(catalog,
          title: input.title, order: input.order);
      return;
    }
    final nextVersion = catalog.status == CatalogStatus.publicado
        ? catalog.version + 1
        : catalog.version;
    final base = '${catalog.organizationId}/${catalog.id}/v$nextVersion';
    final newFile = '$base/catalogo.pdf';
    final newCover = '$base/portada.webp';
    final uploaded = <String>[];
    try {
      await _repository.upload(newFile, input.pdf!, 'application/pdf');
      uploaded.add(newFile);
      await _repository.upload(newCover, input.cover!, input.coverMime);
      uploaded.add(newCover);
      await _repository.publish(
        catalog: catalog,
        title: input.title,
        filePath: newFile,
        coverPath: newCover,
        pageCount: input.pages,
        replaceFile: catalog.status == CatalogStatus.publicado,
        order: input.order,
      );
    } catch (error) {
      final state = await _publicationState(catalog.id, newFile);
      if (state != true) {
        if (state == false) await _compensate(uploaded);
        throw StateError(state == null
            ? 'No se pudo confirmar la nueva versión. Los archivos se conservaron para no dañar un posible registro publicado: $error'
            : '$error');
      }
    }
    if (catalog.filePath != null || catalog.coverPath != null) {
      final old = [
        if (catalog.filePath != null) catalog.filePath!,
        if (catalog.coverPath != null) catalog.coverPath!
      ];
      try {
        await _repository.removeObjects(old);
      } catch (_) {
        await _cache.queueStorageCleanup(old);
        if (mounted) {
          _message(
              'La nueva versión está activa; la limpieza anterior se reintentará.');
        }
      }
    }
  }

  Future<void> _compensate(List<String> uploaded) async {
    if (uploaded.isEmpty) return;
    try {
      await _repository.removeObjects(uploaded);
    } catch (_) {
      await _cache.queueStorageCleanup(uploaded);
    }
  }

  Future<bool?> _publicationState(String id, String expectedPath) async {
    try {
      return (await _repository.getById(id))?.filePath == expectedPath;
    } catch (_) {
      return null;
    }
  }

  Future<void> _action(Catalog catalog, String action) async {
    try {
      switch (action) {
        case 'edit':
          await _edit(catalog);
          return;
        case 'active':
          await _repository.setActive(catalog.id, !catalog.active);
        case 'delete':
          if (!await _confirmDelete(catalog)) return;
          if (catalog.active) await _repository.setActive(catalog.id, false);
          final paths = [
            if (catalog.filePath != null) catalog.filePath!,
            if (catalog.coverPath != null) catalog.coverPath!
          ];
          final backups = <String, Uint8List>{};
          try {
            for (final path in paths) {
              backups[path] = await _repository.download(path);
            }
            await _repository.removeObjects(paths);
          } catch (error) {
            throw StateError(
                'No se borró el registro porque Storage falló: $error');
          }
          try {
            await _repository.deleteAfterStorage(catalog.id, catalog.version);
          } catch (error) {
            try {
              if (await _repository.getById(catalog.id) == null) {
                await _cache.removeLocal(catalog.id);
                await _refreshAll();
                return;
              }
            } catch (_) {
              // Ante una respuesta incierta se restauran los objetos para
              // priorizar que un registro existente nunca quede incompleto.
            }
            final restoreFailures = <String>[];
            for (final entry in backups.entries) {
              try {
                await _repository.upload(
                  entry.key,
                  entry.value,
                  entry.key.endsWith('.pdf')
                      ? 'application/pdf'
                      : _imageMime(entry.value),
                );
              } catch (_) {
                restoreFailures.add(entry.key);
              }
            }
            if (restoreFailures.isNotEmpty) {
              throw StateError(
                  'La RPC falló y no fue posible restaurar todos los archivos. '
                  'El catálogo quedó oculto y requiere revisión: $error');
            }
            throw StateError(
                'La RPC falló; los archivos se restauraron y el catálogo quedó oculto: $error');
          }
          await _cache.removeLocal(catalog.id);
      }
      await _refreshAll();
    } catch (error) {
      if (mounted) _message('$error', error: true);
    }
  }

  Future<bool> _confirmDelete(Catalog catalog) async =>
      await showDialog<bool>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Eliminar catálogo'),
          content: Text(
              'Se eliminarán los archivos de “${catalog.title}”. Esta acción no se puede deshacer.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Eliminar')),
          ],
        ),
      ) ??
      false;

  void _message(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? context.hg.danger : null,
    ));
  }

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final mobile = constraints.maxWidth < 700;
        final dark = Theme.of(context).brightness == Brightness.dark;
        return Theme(
          data: dark
              ? Theme.of(context).copyWith(
                  brightness: Brightness.dark,
                  scaffoldBackgroundColor: const Color(0xFF171217),
                  canvasColor: const Color(0xFF1D161E),
                  cardTheme: const CardThemeData(
                    color: Color(0xFF251C26),
                    surfaceTintColor: Colors.transparent,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(18)),
                      side: BorderSide(color: Color(0xFF3A2E3B)),
                    ),
                  ),
                  extensions: const [HgThemeColors.dark],
                )
              : Theme.of(context),
          child: ColoredBox(
            color: dark
                ? const Color(0xFF171217)
                : Theme.of(context).scaffoldBackgroundColor,
            child: RefreshIndicator(
              onRefresh: _refreshAll,
              child: CustomScrollView(
                key: const Key('catalogs-scroll'),
                controller: _scroll,
                slivers: [
                  SliverList.list(children: [
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        mobile ? 12 : 20,
                        mobile ? 14 : 22,
                        mobile ? 12 : 20,
                        18,
                      ),
                      child: _header(mobile),
                    ),
                    if (_error != null)
                      Padding(
                        padding:
                            EdgeInsets.symmetric(horizontal: mobile ? 16 : 32),
                        child: _notice(),
                      ),
                    _catalogBody(mobile),
                    if (_loadingMore)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                  ]),
                ],
              ),
            ),
          ),
        );
      });

  Widget _catalogBody(bool mobile) {
    if (_loading || _initialLoading) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_catalogs.isEmpty) return _empty();
    return Padding(
      padding: EdgeInsets.fromLTRB(
        mobile ? 16 : 32,
        0,
        mobile ? 16 : 32,
        28,
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: _catalogs.length,
        gridDelegate: mobile
            ? const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: .57,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              )
            : const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 280,
                mainAxisExtent: 458,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
              ),
        itemBuilder: (_, index) => _card(_catalogs[index], mobile),
      ),
    );
  }

  Widget _header(bool mobile) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Catálogos',
                    style: TextStyle(
                        fontSize: mobile ? 21 : 25,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFF5EFF4))),
                const SizedBox(height: 4),
                const Text('Descubre y consulta nuestras colecciones',
                    style: TextStyle(fontSize: 13, color: Color(0xFFBBAFBA))),
              ])),
          IconButton(
            key: const Key('catalogs-refresh'),
            tooltip: 'Actualizar catálogos',
            onPressed: _refreshAll,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 8),
          if (mobile)
            IconButton.filled(
              key: const Key('catalog-add'),
              tooltip: 'Añadir catálogo',
              onPressed: _edit,
              icon: const Icon(Icons.add),
            )
          else
            FilledButton.icon(
                onPressed: _edit,
                icon: const Icon(Icons.add),
                label: const Text('Añadir catálogo')),
        ]),
        const SizedBox(height: 22),
        Wrap(spacing: 12, runSpacing: 12, children: [
          SizedBox(
            width: mobile ? double.infinity : 390,
            child: TextField(
              key: const Key('catalog-search'),
              controller: _search,
              onChanged: _searchChanged,
              decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Buscar por título…',
                  border: OutlineInputBorder()),
            ),
          ),
          _filterSelector(mobile),
        ]),
      ]);

  Widget _filterSelector(bool mobile) {
    const options = <(CatalogFilter, String)>[
      (CatalogFilter.all, 'Todos'),
      (CatalogFilter.newItems, 'Nuevos'),
      (CatalogFilter.updated, 'Actualizados'),
    ];
    return Container(
      height: 42,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color(0xFF251C26),
        border: Border.all(color: const Color(0xFF493A49)),
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(
        mainAxisSize: mobile ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (final option in options)
            Expanded(
              child: InkWell(
                onTap: () {
                  if (_filter == option.$1) return;
                  setState(() => _filter = option.$1);
                  _load(reset: true);
                },
                borderRadius: BorderRadius.circular(10),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _filter == option.$1
                        ? const Color(0xFFA84D70)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(option.$2,
                      style:
                          const TextStyle(fontSize: 13, color: Colors.white)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _notice() => Card(
        color: _catalogs.isEmpty
            ? context.hg.warningContainer
            : context.hg.tableHeader,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            const Icon(Icons.info_outline),
            const SizedBox(width: 10),
            Expanded(child: Text(_error!)),
            TextButton(
                onPressed: () => _load(reset: true),
                child: const Text('Reintentar')),
          ]),
        ),
      );

  Widget _empty() => Center(
          child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.menu_book_outlined, size: 64, color: context.hg.mutedText),
          const SizedBox(height: 12),
          const Text('No hay catálogos para mostrar.'),
          TextButton(
              onPressed: () => _load(reset: true),
              child: const Text('Reintentar')),
        ]),
      ));

  Widget _card(Catalog catalog, bool mobile) {
    final progress = _progress[catalog.id];
    final content =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: _coverWidget(catalog)),
      Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 4, children: _badges(catalog)),
          const SizedBox(height: 8),
          Text(catalog.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(_catalogMeta(catalog),
              style: TextStyle(fontSize: 12, color: context.hg.mutedText)),
          if (catalog.filePending || _invalidFiles.contains(catalog.id)) ...[
            const SizedBox(height: 6),
            Text(
                catalog.filePending
                    ? 'Archivo pendiente de publicación'
                    : 'PDF no disponible',
                style: TextStyle(fontSize: 12, color: context.hg.warning)),
          ],
          if (progress != null) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: progress),
            Text('${(progress * 100).round()}%',
                style: const TextStyle(fontSize: 11)),
          ],
          const SizedBox(height: 12),
          Row(children: [
            if (mobile && _catalogs.isEmpty)
              IconButton.filledTonal(
                  tooltip: 'Ver catálogo',
                  onPressed: _fileActionsEnabled(catalog)
                      ? () => _view(catalog)
                      : null,
                  icon: const Icon(Icons.visibility_outlined))
            else
              Expanded(
                  child: FilledButton.tonalIcon(
                      onPressed: _fileActionsEnabled(catalog)
                          ? () => _view(catalog)
                          : null,
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('Ver'))),
            const SizedBox(width: 8),
            IconButton.outlined(
                tooltip: 'Descargar',
                onPressed: _fileActionsEnabled(catalog)
                    ? () => _download(catalog)
                    : null,
                icon: const Icon(Icons.download_outlined)),
            HgActionMenuButton<String>(
              tooltip: 'Administrar catálogo',
              onSelected: (value) => _action(catalog, value),
              constraints: const BoxConstraints(minWidth: 200, maxWidth: 260),
              itemBuilder: (_) => [
                HgMenuItem(
                  value: 'edit',
                  compact: true,
                  icon: Icons.edit_outlined,
                  label: 'Editar',
                ),
                HgMenuItem(
                  value: 'active',
                  compact: true,
                  icon: catalog.active
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  label: catalog.active ? 'Ocultar' : 'Reactivar',
                ),
                const PopupMenuDivider(height: 10),
                HgMenuItem(
                  value: 'delete',
                  compact: true,
                  destructive: true,
                  icon: Icons.delete_outline,
                  label: 'Eliminar',
                ),
              ],
            ),
          ]),
        ]),
      ),
    ]);
    return Card(
      key: ValueKey('catalog-list-${catalog.id}-v${catalog.version}'),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }

  Widget _coverWidget(Catalog catalog) {
    final key = '${catalog.id}/v${catalog.version}';
    return CatalogCover(
      catalog: catalog,
      bytes: _coverRequests.putIfAbsent(key, () => _cover(catalog)),
    );
  }

  List<Widget> _badges(Catalog catalog) => [
        if (catalog.isNew)
          _badge('Nuevo', context.hg.positiveContainer, context.hg.positive),
        if (catalog.isUpdated)
          _badge(
              'Actualizado', context.hg.warningContainer, context.hg.warning),
        if (catalog.status == CatalogStatus.borrador)
          _badge('Borrador', context.hg.tableHeader, context.hg.mutedText),
        if (!catalog.active)
          _badge('Oculto', context.hg.tableHeader, context.hg.danger),
        if (_downloaded.contains(catalog.id))
          _badge('Sin conexión', context.hg.positiveContainer,
              context.hg.positive),
      ];

  Widget _badge(String text, Color background, Color foreground) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
            color: background, borderRadius: BorderRadius.circular(99)),
        child: Text(text,
            style: TextStyle(
                color: foreground, fontSize: 11, fontWeight: FontWeight.w700)),
      );

  String _catalogMeta(Catalog catalog) {
    final date =
        catalog.publicUpdatedAt ?? catalog.publishedAt ?? catalog.updatedAt;
    const months = [
      'ene',
      'feb',
      'mar',
      'abr',
      'may',
      'jun',
      'jul',
      'ago',
      'sep',
      'oct',
      'nov',
      'dic'
    ];
    final formatted = '${date.day} ${months[date.month - 1]} ${date.year}';
    return '$formatted · v${catalog.version}${catalog.pageCount == null ? '' : ' · ${catalog.pageCount} páginas'}';
  }

  String _imageMime(Uint8List bytes) {
    final mime = catalogImageMime(bytes);
    if (mime != null) return mime;
    throw const FormatException('La portada no es PNG, JPEG ni WebP.');
  }
}

String? catalogImageMime(Uint8List bytes) {
  const pngSignature = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  var isPng = bytes.length >= pngSignature.length;
  for (var index = 0; isPng && index < pngSignature.length; index++) {
    isPng = bytes[index] == pngSignature[index];
  }
  if (isPng) {
    return 'image/png';
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}

class _CatalogFormResult {
  const _CatalogFormResult({
    required this.title,
    required this.order,
    required this.publish,
    required this.pages,
    required this.coverMime,
    this.pdf,
    this.cover,
  });
  final String title;
  final int order;
  final bool publish;
  final Uint8List? pdf;
  final Uint8List? cover;
  final int pages;
  final String coverMime;
}

class _CatalogFormDialog extends StatefulWidget {
  const _CatalogFormDialog({this.catalog});
  final Catalog? catalog;
  @override
  State<_CatalogFormDialog> createState() => _CatalogFormDialogStateModern();
}

abstract class _CatalogFormDialogStateLegacy extends State<_CatalogFormDialog> {
  late final TextEditingController _title;
  late final TextEditingController _order;
  Uint8List? _pdf;
  Uint8List? _cover;
  String? _pdfName;
  String? _coverName;
  int _pages = 0;
  String _coverMime = 'image/png';
  bool _publish = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.catalog?.title);
    _order = TextEditingController(text: '${widget.catalog?.order ?? 0}');
    _publish = widget.catalog?.status == CatalogStatus.publicado;
  }

  @override
  void dispose() {
    _title.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _pickPdf() async {
    final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        withData: true);
    final selectedBytes = result?.files.single.bytes;
    if (selectedBytes == null) return;
    final bytes = Uint8List.fromList(selectedBytes);
    if (bytes.length > 100 * 1024 * 1024) {
      return _setError('El PDF supera el límite de 100 MB.');
    }
    if (bytes.length < 5 || String.fromCharCodes(bytes.take(5)) != '%PDF-') {
      return _setError('El archivo seleccionado no es un PDF válido.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    PdfDocument? document;
    try {
      // PDF.js puede transferir el ArrayBuffer recibido. El visor usa una
      // copia independiente para que los bytes destinados a Storage nunca
      // queden desprendidos o convertidos en un archivo de cero bytes.
      document = await PdfDocument.openData(Uint8List.fromList(bytes));
      final page = await document.getPage(1);
      const width = 720.0;
      final image = await page.render(
          width: width,
          height: width * page.height / page.width,
          format: PdfPageImageFormat.png,
          backgroundColor: '#FFFFFF');
      await page.close();
      if (image == null) throw StateError('No se pudo generar la portada.');
      if (!mounted) return;
      setState(() {
        _pdf = Uint8List.fromList(bytes);
        _pdfName = result!.files.single.name;
        _pages = document!.pagesCount;
        _cover = image.bytes;
        _coverName = 'Portada generada desde el PDF';
        _coverMime = 'image/png';
      });
    } catch (error) {
      _setError('No se pudo leer el PDF: $error');
    } finally {
      await document?.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCover() async {
    final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
        withData: true);
    final file = result?.files.single;
    if (file?.bytes == null) return;
    final extension = file!.extension?.toLowerCase();
    final mime = switch (extension) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      _ => 'image/png'
    };
    if (!_isImage(file.bytes!, mime)) {
      return _setError(
          'La portada no coincide con un JPEG, PNG o WebP válido.');
    }
    setState(() {
      _cover = file.bytes;
      _coverName = file.name;
      _coverMime = mime;
      _error = null;
    });
  }

  bool _isImage(Uint8List bytes, String mime) {
    return catalogImageMime(bytes) == mime;
  }

  void _setError(String text) {
    if (mounted) setState(() => _error = text);
  }

  void _submit() {
    final title = _title.text.trim();
    final order = int.tryParse(_order.text.trim());
    if (title.isEmpty || title.length > 200) {
      return _setError('Ingresa un título de hasta 200 caracteres.');
    }
    if (order == null || order < 0) {
      return _setError('El orden debe ser un entero positivo.');
    }
    final needsPdf =
        _publish && widget.catalog?.status != CatalogStatus.publicado;
    if (needsPdf && (_pdf == null || _cover == null || _pages < 1)) {
      return _setError(
          'Para publicar debes seleccionar un PDF y una portada válida.');
    }
    if (_pdf != null && _cover == null) {
      return _setError('Selecciona o genera una portada.');
    }
    Navigator.pop(
        context,
        _CatalogFormResult(
            title: title,
            order: order,
            publish: _publish,
            pdf: _pdf,
            cover: _cover,
            pages: _pages,
            coverMime: _coverMime));
  }

  /*
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(
            widget.catalog == null ? 'Añadir catálogo' : 'Editar catálogo'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: _title,
                autofocus: true,
                maxLength: 200,
                decoration: const InputDecoration(
                    labelText: 'Título', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            TextField(
                controller: _order,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Orden', border: OutlineInputBorder())),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Publicado'),
              subtitle: Text(widget.catalog?.status == CatalogStatus.publicado
                  ? 'Un catálogo publicado no vuelve a borrador; puedes ocultarlo.'
                  : 'Un borrador puede guardarse sin archivos.'),
              value: _publish,
              onChanged: widget.catalog?.status == CatalogStatus.publicado
                  ? null
                  : (value) => setState(() => _publish = value),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
                onPressed: _busy ? null : _pickPdf,
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: Text(_pdf == null
                    ? (widget.catalog?.status == CatalogStatus.publicado
                        ? 'Reemplazar PDF'
                        : 'Seleccionar PDF')
                    : 'PDF válido · $_pages páginas')),
            const SizedBox(height: 8),
            OutlinedButton.icon(
                onPressed: _busy ? null : _pickCover,
                icon: const Icon(Icons.image_outlined),
                label: Text(_cover == null
                    ? 'Seleccionar portada (opcional)'
                    : 'Portada lista')),
            if (_busy)
              const Padding(
                  padding: EdgeInsets.all(12),
                  child: LinearProgressIndicator()),
            if (_error != null)
              Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_error!,
                      style: TextStyle(color: context.hg.danger))),
          ])),
        ),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: _busy ? null : _submit, child: const Text('Guardar')),
        ],
      );
  */
}

class _CatalogFormDialogStateModern extends _CatalogFormDialogStateLegacy {
  Widget _field({
    required String label,
    required TextEditingController controller,
    TextInputType? keyboardType,
    int? maxLength,
  }) {
    final colors = context.hg;
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      maxLength: maxLength,
      enabled: !_busy,
      decoration: InputDecoration(
        labelText: label,
        counterText: maxLength == null ? null : '',
        filled: true,
        fillColor: colors.input,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
      ),
    );
  }

  Widget _fileCard({
    required IconData icon,
    required String title,
    required String helper,
    required VoidCallback onTap,
    String? fileName,
    bool ready = false,
  }) {
    final colors = context.hg;
    return Semantics(
      button: true,
      label: title,
      child: InkWell(
        onTap: _busy ? null : onTap,
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 145),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: ready ? colors.positiveContainer : colors.hover,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: ready ? colors.positive : colors.lilac,
              width: ready ? 1.4 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(ready ? Icons.check_circle_outline : icon,
                  size: 30, color: ready ? colors.positive : colors.plum),
              const SizedBox(height: 8),
              Text(ready ? 'Archivo seleccionado' : title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(fileName ?? helper,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: colors.mutedText, fontSize: 12)),
              if (ready) ...[
                const SizedBox(height: 3),
                Text('Listo${_pages > 0 ? ' · $_pages páginas' : ''}',
                    style: TextStyle(color: colors.positive, fontSize: 12)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _publishSection() {
    final colors = context.hg;
    final locked = widget.catalog?.status == CatalogStatus.publicado;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 17),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.hover,
        border: Border.all(color: colors.lilac.withValues(alpha: .45)),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Publicar inmediatamente',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(
                    locked
                        ? 'Este catálogo ya está publicado.'
                        : 'Desactívalo para guardar como borrador.',
                    style: TextStyle(color: colors.mutedText, fontSize: 12)),
              ],
            ),
          ),
          Switch(
            value: _publish,
            onChanged: _busy || locked
                ? null
                : (value) => setState(() => _publish = value),
          ),
        ],
      ),
    );
  }

  Widget _uploadPair(bool isNew, double width) {
    final cards = [
      _fileCard(
          icon: Icons.picture_as_pdf_outlined,
          title: isNew ? 'Seleccionar PDF' : 'Reemplazar PDF',
          helper: 'Obligatorio al publicar · máximo 100 MB',
          onTap: _pickPdf,
          fileName: _pdfName,
          ready: _pdf != null),
      _fileCard(
          icon: Icons.image_outlined,
          title: 'Seleccionar portada',
          helper: 'Opcional · JPG, PNG o WEBP',
          onTap: _pickCover,
          fileName: _coverName,
          ready: _cover != null),
    ];
    return width >= 500
        ? Row(children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 12),
            Expanded(child: cards[1]),
          ])
        : Column(children: [cards[0], const SizedBox(height: 12), cards[1]]);
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.catalog == null;
    final colors = context.hg;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 650, maxHeight: 760),
        child: LayoutBuilder(
          builder: (context, constraints) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(28, 26, 28, 20),
                color: colors.panel,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('ADMINISTRACIÓN DE CATÁLOGOS',
                        style: TextStyle(
                            color: colors.burgundy,
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.4)),
                    const SizedBox(height: 5),
                    Text(isNew ? 'Añadir catálogo' : 'Editar catálogo',
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text('Configura la información y adjunta los archivos.',
                        style: TextStyle(color: colors.mutedText)),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(28, 23, 28, 8),
                  child: Column(
                    children: [
                      if (constraints.maxWidth >= 500)
                        Row(children: [
                          Expanded(
                              child: _field(
                                  label: 'Título',
                                  controller: _title,
                                  maxLength: 200)),
                          const SizedBox(width: 12),
                          SizedBox(
                              width: 150,
                              child: _field(
                                  label: 'Orden',
                                  controller: _order,
                                  keyboardType: TextInputType.number)),
                        ])
                      else ...[
                        _field(
                            label: 'Título',
                            controller: _title,
                            maxLength: 200),
                        _field(
                            label: 'Orden',
                            controller: _order,
                            keyboardType: TextInputType.number),
                      ],
                      _publishSection(),
                      _uploadPair(isNew, constraints.maxWidth),
                      if (_busy) ...[
                        const SizedBox(height: 14),
                        const LinearProgressIndicator(),
                        const SizedBox(height: 4),
                        Text('Leyendo archivo y preparando portada…',
                            style: TextStyle(
                                fontSize: 12, color: colors.mutedText)),
                      ],
                      if (_error != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(top: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: colors.danger.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(12)),
                          child: Text(_error!,
                              style: TextStyle(color: colors.danger)),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 2, 28, 27),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                        onPressed: _busy ? null : () => Navigator.pop(context),
                        child: const Text('Cancelar')),
                    const SizedBox(width: 10),
                    FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: const Text('Guardar')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
