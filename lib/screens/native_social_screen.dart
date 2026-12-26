import '../services/app_localizations.dart';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/mobile_api.dart';
import '../services/content_manager_service.dart';
import '../widgets/content_manager_picker_sheet.dart';
import '../services/image_attachment_picker.dart';
import '../services/social_post_service.dart';
import 'social/social_post_report_screen.dart';
import 'server_screen.dart' show RetryPanel;
import 'workspace_screen.dart' show SocialAccountsScreen;

class ServerSocialScreen extends StatefulWidget {
  final MobileApi? api;
  final bool calendarInitiallyVisible;
  final int refreshVersion;
  const ServerSocialScreen({
    super.key,
    this.api,
    this.calendarInitiallyVisible = false,
    this.refreshVersion = 0,
  });
  @override
  State<ServerSocialScreen> createState() => _ServerSocialScreenState();
}

class _ServerSocialScreenState extends State<ServerSocialScreen> {
  late final _api = widget.api ?? MobileApi.instance;
  late final _service = SocialPostService(_api);
  late bool _calendar = widget.calendarInitiallyVisible;
  late String _status = _calendar ? 'scheduled' : 'all';
  DateTime _day = DateTime.now();
  List<Map<String, dynamic>>? _posts;
  List<Map<String, dynamic>> _accounts = [];
  String? _error;
  bool _loading = false;
  bool _grid = false;
  int _page = 1, _lastPage = 1, _generation = 0;
  static const _statuses = {
    'all': 'All posts',
    'draft': 'Drafts',
    'scheduled': 'Scheduled',
    'pending': 'Pending',
    'published': 'Published',
    'failed': 'Failed',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ServerSocialScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshVersion != oldWidget.refreshVersion) _load();
  }

  Future<void> _load({bool more = false}) async {
    if (more && _loading) return;
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results =
          await Future.wait<Object>([
            _service.posts(
              status: _status,
              page: more ? _page + 1 : 1,
              day: _calendar ? _day : null,
            ),
            _service.accounts(),
          ]).timeout(
            const Duration(seconds: 25),
            onTimeout: () => throw const ApiFailure(
              'Posts are taking too long to load. Please retry.',
            ),
          );
      if (!mounted || generation != _generation) return;
      final posts = results[0] as SocialPostPage;
      setState(() {
        _posts = more ? [...?_posts, ...posts.posts] : posts.posts;
        _accounts = results[1] as List<Map<String, dynamic>>;
        _page = posts.page;
        _lastPage = posts.lastPage;
      });
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
      }
    }
  }

  void _filter(String status) {
    setState(() {
      _status = status;
      _posts = null;
      if (status == 'draft') _calendar = false;
    });
    _load();
  }

  Future<void> _compose({
    Map<String, dynamic>? initialPost,
    bool editing = false,
    bool initialSchedule = false,
  }) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (localizationContext) {
          AppLocalizations.watch(localizationContext);
          return SocialPostComposer(
            api: _api,
            accounts: _accounts,
            initialPost: initialPost,
            editing: editing,
            initialSchedule: initialSchedule,
          );
        },
      ),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _report(Map<String, dynamic> post) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => SocialPostReportScreen(
          api: _api,
          initialPost: post,
          accounts: _accounts,
        ),
      ),
    );
    if (changed == true && mounted) await _load();
  }

  Future<void> _delete(Map post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        AppLocalizations.watch(context);
        return AlertDialog(
          title: Text(appTr('Delete post?')),
          content: Text(appTr('This removes the post from your workspace.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(appTr('Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(appTr('Delete')),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    try {
      await _service.delete('${post['id']}');
      if (mounted) await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations.watch(context);

    if (_posts == null) {
      return Center(
        child: _error == null
            ? const CircularProgressIndicator()
            : RetryPanel(message: appTr(_error!), retry: _load),
      );
    }
    return Column(
      children: [
        if (_loading) const LinearProgressIndicator(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  appTr('Posts & scheduling'),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final status in _statuses.entries)
                      ChoiceChip(
                        label: Text(appTr(status.value)),
                        selected: _status == status.key,
                        onSelected: (_) => _filter(status.key),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (localizationContext) {
                              AppLocalizations.watch(localizationContext);
                              return SocialAccountsScreen(api: _api);
                            },
                          ),
                        );
                        if (mounted) await _load();
                      },
                      icon: const Icon(Icons.hub_outlined),
                      label: Text(appTr('Connected accounts')),
                    ),
                    OutlinedButton.icon(
                      onPressed: _status == 'draft'
                          ? null
                          : () {
                              setState(() {
                                _calendar = !_calendar;
                                _posts = null;
                              });
                              _load();
                            },
                      icon: Icon(
                        _calendar
                            ? Icons.view_list_outlined
                            : Icons.calendar_month_outlined,
                      ),
                      label: Text(
                        appTr(_calendar ? 'Show all dates' : 'Calendar'),
                      ),
                    ),
                    IconButton(
                      tooltip: appTr('List view'),
                      isSelected: !_grid,
                      onPressed: () => setState(() => _grid = false),
                      icon: const Icon(Icons.view_list_outlined),
                      selectedIcon: const Icon(Icons.view_list),
                    ),
                    IconButton(
                      tooltip: appTr('Grid view'),
                      isSelected: _grid,
                      onPressed: () => setState(() => _grid = true),
                      icon: const Icon(Icons.grid_view_outlined),
                      selectedIcon: const Icon(Icons.grid_view_rounded),
                    ),
                  ],
                ),
                if (_calendar)
                  CalendarDatePicker(
                    initialDate: _day,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 730)),
                    onDateChanged: (day) {
                      setState(() {
                        _day = day;
                        _posts = null;
                      });
                      _load();
                    },
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _loading ? null : _compose,
                  icon: const Icon(Icons.add),
                  label: Text(appTr('Create post')),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      children: [
                        Text(appTr(_error!)),
                        TextButton(
                          onPressed: _loading ? null : _load,
                          child: Text(appTr('Retry')),
                        ),
                      ],
                    ),
                  ),
                if (_posts!.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      appTr(
                        _calendar
                            ? 'No posts on this date.'
                            : 'No ${_status == 'all' ? 'posts' : _statuses[_status]!.toLowerCase()} yet.',
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                if (!_grid)
                  for (final post in _posts!)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SocialPostCard(
                        key: ValueKey('social-post-${post['id']}'),
                        post: post,
                        onReport: () => _report(post),
                        onEdit: _loading
                            ? null
                            : () => _compose(initialPost: post, editing: true),
                        onSchedule: _loading
                            ? null
                            : () => _compose(
                                initialPost: post,
                                editing: true,
                                initialSchedule: true,
                              ),
                        onCopy: _loading
                            ? null
                            : () => _compose(initialPost: post),
                        onDelete: _loading ? null : () => _delete(post),
                      ),
                    )
                else
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = _grid && constraints.maxWidth >= 650
                          ? 2
                          : 1;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          for (final post in _posts!)
                            SizedBox(
                              width:
                                  (constraints.maxWidth - (columns - 1) * 12) /
                                  columns,
                              child: SocialPostCard(
                                key: ValueKey('social-post-${post['id']}'),
                                post: post,
                                grid: _grid,
                                onReport: () => _report(post),
                                onEdit: _loading
                                    ? null
                                    : () => _compose(
                                        initialPost: post,
                                        editing: true,
                                      ),
                                onSchedule: _loading
                                    ? null
                                    : () => _compose(
                                        initialPost: post,
                                        editing: true,
                                        initialSchedule: true,
                                      ),
                                onCopy: _loading
                                    ? null
                                    : () => _compose(initialPost: post),
                                onDelete: _loading ? null : () => _delete(post),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                if (_page < _lastPage)
                  OutlinedButton(
                    onPressed: _loading ? null : () => _load(more: true),
                    child: Text(
                      appTr(_loading ? 'Loading…' : 'Load more posts'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class SocialPostComposer extends StatefulWidget {
  final MobileApi api;
  final List<Map<String, dynamic>> accounts;
  final Map<String, dynamic>? initialPost;
  final bool editing;
  final bool initialSchedule;
  const SocialPostComposer({
    super.key,
    required this.api,
    required this.accounts,
    this.initialPost,
    this.editing = false,
    this.initialSchedule = false,
  });
  @override
  State<SocialPostComposer> createState() => _SocialPostComposerState();
}

class _SocialPostComposerState extends State<SocialPostComposer> {
  late final _service = SocialPostService(widget.api);
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(),
      _caption = TextEditingController(),
      _media = TextEditingController();
  final _selected = <String>{};
  DateTime _scheduled = DateTime.now().add(const Duration(hours: 1));
  String _mediaType = 'image',
      _tone = 'Engaging',
      _initialMediaUrl = '',
      _initialMediaType = 'image',
      _requestId = SocialPostService.requestId();
  String? _error;
  bool _draft = true,
      _publishNow = true,
      _saving = false,
      _uploading = false,
      _generating = false;

  @override
  void initState() {
    super.initState();
    final post = widget.initialPost;
    if (post == null) return;
    _title.text = '${post['title'] ?? ''}';
    _caption.text = '${post['caption'] ?? ''}';
    final tone = '${post['tone'] ?? ''}'.trim();
    if (tone.isNotEmpty) _tone = tone;

    final rawMediaUrl = '${post['mediaUrl'] ?? ''}'.trim();
    final parsedMedia = Uri.tryParse(rawMediaUrl);
    if (parsedMedia != null &&
        parsedMedia.scheme == 'https' &&
        parsedMedia.host.isNotEmpty &&
        parsedMedia.userInfo.isEmpty) {
      _media.text = rawMediaUrl;
      _initialMediaUrl = rawMediaUrl;
    }
    _mediaType = post['mediaType'] == 'video' ? 'video' : 'image';
    _initialMediaType = _mediaType;

    final scheduled = DateTime.tryParse('${post['scheduledAt'] ?? ''}')?.toLocal();
    if (widget.initialSchedule) {
      _draft = false;
      _publishNow = false;
      if (scheduled != null && scheduled.isAfter(DateTime.now())) {
        _scheduled = scheduled;
      }
    } else if (widget.editing && '${post['status']}' == 'scheduled') {
      _draft = false;
      _publishNow = false;
      if (scheduled != null && scheduled.isAfter(DateTime.now())) {
        _scheduled = scheduled;
      }
    } else {
      _draft = true;
      _publishNow = true;
    }

    final targetAccountId = '${post['accountId'] ?? ''}';
    final targetPlatform = (post['platforms'] as List?)?.firstOrNull?.toString();
    final availableIds = _available.map((a) => '${a['id']}').toSet();
    if (targetAccountId.isNotEmpty && availableIds.contains(targetAccountId)) {
      _selected.add(targetAccountId);
    } else if (targetPlatform != null && targetPlatform.isNotEmpty) {
      final match =
          _available.firstWhere(
            (a) => a['platform'] == targetPlatform && a['isConnected'] == true,
            orElse: () => _available.firstWhere(
              (a) => a['platform'] == targetPlatform,
              orElse: () => const {},
            ),
          );
      if (match.isNotEmpty) {
        _selected.add('${match['id']}');
      }
    }
  }

  Future<void> _generateCaption() async {
    final selected = _available
        .where((account) => _selected.contains('${account['id']}'))
        .firstOrNull;
    if (_caption.text.trim().isEmpty || selected == null) {
      setState(
        () => _error = 'Describe your post and choose a platform first.',
      );
      return;
    }
    setState(() {
      _generating = true;
      _error = null;
    });
    try {
      final caption = await _service.caption(
        _caption.text.trim(),
        '${selected['platform']}',
      );
      if (mounted) {
        setState(() {
          _caption.text = caption;
          _changed();
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _caption.dispose();
    _media.dispose();
    super.dispose();
  }

  void _changed() {
    _requestId = SocialPostService.requestId();
  }

  bool get _targetsYoutube => widget.accounts
      .where((account) => _selected.contains('${account['id']}'))
      .any(
        (account) =>
            account['platform'] == 'youtube' ||
            account['platform'] == 'youtube-shorts',
      );

  String _autoYoutubeTitle() {
    final firstLine = _caption.text
        .trim()
        .split(RegExp(r'[\r\n]+'))
        .first
        .trim();
    if (firstLine.length <= 95) return firstLine;
    return '${firstLine.substring(0, 92).trim()}...';
  }

  List<Map<String, dynamic>> get _available => widget.accounts
      .where((account) => _draft || account['isConnected'] == true)
      .toList();

  ContentManagerAsset? _libraryAsset;

  Future<void> _previewMediaUrl(String url, String type) async {
    try {
      if (type == 'video') {
        try {
          await SecureStore.invokeMethod<void>('previewMedia', {'url': url});
          return;
        } catch (_) {}
      }
      await SecureStore.invokeMethod<void>('openUrl', {'url': url});
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'The media preview could not open. Please try again.',
        );
      }
    }
  }

  Future<void> _previewLibraryAsset() async {
    final asset = _libraryAsset;
    if (asset == null) return;
    await _previewMediaUrl(asset.url, asset.type);
  }

  Future<void> _openContentManager() async {
    final asset = await ContentManagerPickerSheet.show(
      context,
      api: widget.api,
      initialType: _mediaType,
      allowedTypes: const {'image', 'video'},
    );
    if (asset == null || !mounted) return;
    setState(() {
      _libraryAsset = asset;
      _media.text = asset.url;
      _mediaType = asset.type;
      _changed();
    });
  }

  Future<void> _pick(String type) async {
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final file = await ImageAttachmentPicker().pick(
        moduleId: 'social_composer',
        field: type,
        video: type == 'video',
        maxBytes: (type == 'video' ? 50 : 10) * 1024 * 1024,
      );
      if (file == null) return;
      final url = await _service.upload(file.bytes, file.name, type);
      if (mounted) {
        setState(() {
          _libraryAsset = null;
          _media.text = url;
          _mediaType = type;
          _changed();
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _time() async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: _scheduled.isAfter(now) ? _scheduled : now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduled),
    );
    if (time != null && mounted) {
      setState(() {
        _scheduled = DateTime(
          day.year,
          day.month,
          day.day,
          time.hour,
          time.minute,
        );
        _changed();
      });
    }
  }

  Future<void> _save() async {
    if (_saving ||
        _uploading ||
        _generating ||
        !_form.currentState!.validate()) {
      return;
    }
    final selected = _available
        .where((item) => _selected.contains('${item['id']}'))
        .toList();
    if (selected.isEmpty) {
      setState(() => _error = 'Choose at least one account or platform.');
      return;
    }
    if (!_draft && !_publishNow && !_scheduled.isAfter(DateTime.now())) {
      setState(() => _error = 'Choose a future publication time.');
      return;
    }
    final mediaUrl = _media.text.trim();
    if (!_draft &&
        _targetsYoutube &&
        (mediaUrl.isEmpty || _mediaType != 'video')) {
      setState(
        () => _error =
            'Attach a video before scheduling or publishing to YouTube.',
      );
      return;
    }
    var effectiveTitle = _title.text.trim();
    if (_targetsYoutube && effectiveTitle.isEmpty) {
      effectiveTitle = _autoYoutubeTitle();
      _title.text = effectiveTitle;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final targets = selected
          .map(
            (account) => int.tryParse('${account['id']}') != null
                ? {'account_id': int.parse('${account['id']}')}
                : {'platform': account['platform']},
          )
          .toList();
      if (widget.editing && widget.initialPost != null) {
        final mediaChanged =
            _libraryAsset != null ||
            mediaUrl != _initialMediaUrl ||
            _mediaType != _initialMediaType;
        final payload = <String, dynamic>{
          'caption': _caption.text.trim(),
          if (effectiveTitle.isNotEmpty) 'title': effectiveTitle,
          'tone': _tone,
          'status': _draft ? 'draft' : 'scheduled',
          'targets': targets,
          if (!_draft && _publishNow) 'publish_now': true,
          if (!_draft && !_publishNow)
            'scheduled_at': _scheduled.toUtc().toIso8601String(),
          if (mediaUrl.isEmpty && _initialMediaUrl.isNotEmpty)
            'remove_media': true
          else if (mediaUrl.isNotEmpty && mediaChanged) ...{
            'media_url': mediaUrl,
            if (_libraryAsset != null) 'media_id': _libraryAsset!.id,
            'media_type': _mediaType,
          },
        };
        await _service.update('${widget.initialPost!['id']}', payload);
      } else {
        await _service.save({
          'caption': _caption.text.trim(),
          if (effectiveTitle.isNotEmpty) 'title': effectiveTitle,
          if (_tone != 'Engaging') 'tone': _tone,
          'status': _draft ? 'draft' : 'scheduled',
          'request_id': _requestId,
          'targets': targets,
          if (!_draft && _publishNow) 'publish_now': true,
          if (!_draft && !_publishNow)
            'scheduled_at': _scheduled.toUtc().toIso8601String(),
          if (mediaUrl.isNotEmpty) ...{
            'media_url': mediaUrl,
            if (_libraryAsset != null) 'media_id': _libraryAsset!.id,
            'media_type': _mediaType,
          },
        });
      }
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          if (error is ApiFailure &&
              [400, 402, 403, 422, 429].contains(error.status)) {
            _changed();
          }
        });
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    AppLocalizations.watch(context);
    final colors = Theme.of(context).colorScheme;
    final previewUrl = _media.text.trim();
    final previewUri = Uri.tryParse(previewUrl);
    final hasMediaPreview =
        _libraryAsset != null ||
        (previewUri != null &&
            previewUri.scheme == 'https' &&
            previewUri.host.isNotEmpty &&
            previewUri.userInfo.isEmpty);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(
          appTr(
            widget.editing
                ? 'Edit post'
                : widget.initialPost != null
                ? 'Copy post'
                : 'Create a post',
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_saving || _uploading || _generating)
              const LinearProgressIndicator(),
            Expanded(
              child: Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    if (_targetsYoutube || _title.text.trim().isNotEmpty) ...[
                      TextFormField(
                        controller: _title,
                        enabled: !_saving && !_generating,
                        onChanged: (_) => _changed(),
                        decoration: InputDecoration(
                          labelText: appTr(
                            _targetsYoutube
                                ? 'YouTube title (auto-filled from caption if blank)'
                                : 'Post title (optional)',
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    TextFormField(
                      controller: _caption,
                      enabled: !_saving && !_generating,
                      minLines: 3,
                      maxLines: 6,
                      onChanged: (_) => _changed(),
                      decoration: InputDecoration(
                        labelText: appTr('Post body'),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? appTr('Write your post.')
                          : null,
                    ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _saving || _uploading || _generating
                            ? null
                            : _generateCaption,
                        icon: const Icon(Icons.auto_awesome),
                        label: Text(
                          appTr(
                            _generating
                                ? 'Generating caption…'
                                : 'Generate AI caption',
                          ),
                        ),
                      ),
                    ),
                    TextFormField(
                      controller: _media,
                      enabled: !_saving && !_uploading,
                      onChanged: (_) => setState(() {
                        _libraryAsset = null;
                        _changed();
                      }),
                      decoration: InputDecoration(
                        labelText: appTr('Media URL (optional)'),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) return null;
                        final url = Uri.tryParse(value.trim());
                        return url != null &&
                                url.scheme == 'https' &&
                                url.host.isNotEmpty &&
                                url.userInfo.isEmpty
                            ? null
                            : appTr('Use a valid HTTPS media URL.');
                      },
                    ),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      key: ValueKey(_mediaType),
                      initialValue: _mediaType,
                      decoration: InputDecoration(
                        labelText: appTr('Media type'),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: 'image',
                          child: Text(appTr('Image')),
                        ),
                        DropdownMenuItem(
                          value: 'video',
                          child: Text(appTr('Video')),
                        ),
                      ],
                      onChanged: _saving || _uploading
                          ? null
                          : (value) => setState(() {
                              _mediaType = value!;
                              _changed();
                            }),
                    ),
                    Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: _saving || _uploading
                              ? null
                              : _openContentManager,
                          icon: const Icon(Icons.perm_media_outlined),
                          label: Text(appTr('Content Manager')),
                        ),
                        TextButton.icon(
                          onPressed: _saving || _uploading
                              ? null
                              : () => _pick('image'),
                          icon: const Icon(Icons.image_outlined),
                          label: Text(appTr('Attach image')),
                        ),
                        TextButton.icon(
                          onPressed: _saving || _uploading
                              ? null
                              : () => _pick('video'),
                          icon: const Icon(Icons.video_library_outlined),
                          label: Text(appTr('Attach video')),
                        ),
                      ],
                    ),
                    if (hasMediaPreview)
                      Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(12),
                          leading: SizedBox(
                            width: 56,
                            height: 56,
                            child: _libraryAsset != null
                                ? ContentManagerThumbnail(asset: _libraryAsset!)
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: _mediaType == 'video'
                                        ? ColoredBox(
                                            color: colors.surfaceContainerHighest,
                                            child: Center(
                                              child: Icon(
                                                Icons.play_circle_outline,
                                                color: colors.primary,
                                              ),
                                            ),
                                          )
                                        : Image.network(
                                            previewUrl,
                                            fit: BoxFit.cover,
                                            cacheWidth: 160,
                                            errorBuilder: (_, _, _) => Icon(
                                              Icons.broken_image_outlined,
                                              color: colors.onSurfaceVariant,
                                            ),
                                          ),
                                  ),
                          ),
                          title: Text(
                            _libraryAsset?.title ??
                                appTr(
                                  _mediaType == 'video'
                                      ? 'Attached video'
                                      : 'Attached image',
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            appTr(
                              _mediaType == 'video'
                                  ? 'Video attached · tap to preview'
                                  : 'Image attached · tap to preview',
                            ),
                          ),
                          trailing: IconButton(
                            tooltip: appTr('Remove attachment'),
                            icon: const Icon(Icons.close),
                            onPressed: _saving
                                ? null
                                : () => setState(() {
                                    _libraryAsset = null;
                                    _media.clear();
                                    _changed();
                                  }),
                          ),
                          onTap: () => _libraryAsset != null
                              ? _previewLibraryAsset()
                              : _previewMediaUrl(previewUrl, _mediaType),
                        ),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(appTr('Save as draft')),
                      value: _draft,
                      onChanged: _saving
                          ? null
                          : (value) => setState(() {
                              _draft = value;
                              _selected.removeWhere(
                                (id) => !_available.any(
                                  (account) => '${account['id']}' == id,
                                ),
                              );
                              _changed();
                            }),
                    ),
                    if (!_draft)
                      DropdownButtonFormField<bool>(
                        initialValue: _publishNow,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: appTr('Publication time'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: true,
                            child: Text(appTr('Publish now')),
                          ),
                          DropdownMenuItem(
                            value: false,
                            child: Text(appTr('Schedule for later')),
                          ),
                        ],
                        onChanged: _saving
                            ? null
                            : (value) => setState(() {
                                _publishNow = value ?? true;
                                _changed();
                              }),
                      ),
                    if (!_draft && !_publishNow)
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _time,
                        icon: const Icon(Icons.schedule),
                        label: Text(
                          appTr("Publish: :value", {
                            "value": DateFormat.yMMMd().add_jm().format(
                              _scheduled,
                            ),
                          }),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      appTr(
                        _draft
                            ? 'Choose platforms or accounts'
                            : 'Choose connected accounts',
                      ),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (_available.isEmpty)
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          appTr(
                            'Connect an account before scheduling. You can still save a draft.',
                          ),
                        ),
                      ),
                    for (final account in _available)
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${account['displayName']} ${account['handle'] ?? ''}',
                        ),
                        subtitle: account['isConnected'] == true
                            ? null
                            : Text(
                                appTr('Draft only · connect before scheduling'),
                              ),
                        value: _selected.contains('${account['id']}'),
                        onChanged: _saving
                            ? null
                            : (value) => setState(() {
                                if (value == true) {
                                  if (widget.editing) _selected.clear();
                                  _selected.add('${account['id']}');
                                } else {
                                  _selected.remove('${account['id']}');
                                }
                                _changed();
                              }),
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          appTr(_error!),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _saving || _uploading || _generating
                      ? null
                      : _save,
                  icon: const Icon(Icons.check),
                  label: Text(
                    appTr(
                      _saving
                          ? 'Saving…'
                          : _draft
                          ? 'Save draft'
                          : _publishNow
                          ? 'Publish now'
                          : 'Schedule post',
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
