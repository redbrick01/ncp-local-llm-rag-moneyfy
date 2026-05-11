import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const StockInsightApp());
}

const _apiBaseUrl = String.fromEnvironment('API_BASE_URL');
const _publicApiBaseUrl = 'http://101.79.8.35:8000';

String get defaultApiBaseUrl {
  if (_apiBaseUrl.isNotEmpty) {
    return _apiBaseUrl;
  }

  return _publicApiBaseUrl;
}

class StockInsightApp extends StatelessWidget {
  const StockInsightApp({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF166C7D),
      brightness: Brightness.light,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Moneyfy Insights',
      theme: ThemeData(
        colorScheme: colorScheme,
        scaffoldBackgroundColor: const Color(0xFFF5F7F8),
        useMaterial3: true,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: Colors.grey.shade300),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide(color: colorScheme.primary, width: 1.6),
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: Colors.grey.shade200),
          ),
        ),
      ),
      home: StockInsightPage(
        client: StockInsightClient(
          baseUrl: defaultApiBaseUrl,
          httpClient: http.Client(),
        ),
      ),
    );
  }
}

class StockInsightPage extends StatefulWidget {
  const StockInsightPage({super.key, required this.client});

  final StockInsightClient client;

  @override
  State<StockInsightPage> createState() => _StockInsightPageState();
}

class _StockInsightPageState extends State<StockInsightPage> {
  final _symbolController = TextEditingController();
  final _companyNameController = TextEditingController();
  final List<String> _recentSymbols = ['AAPL', 'NVDA', 'MSFT', 'TSLA'];

  AudioPlayer? _voicePlayer;
  StockInsight? _insight;
  String? _errorMessage;
  String? _voiceErrorMessage;
  bool _isLoading = false;
  bool _isVoiceLoading = false;
  PlayerState _voicePlayerState = PlayerState.stopped;
  StreamSubscription<PlayerState>? _voiceStateSubscription;

  AudioPlayer _ensureVoicePlayer() {
    final existingPlayer = _voicePlayer;
    if (existingPlayer != null) {
      return existingPlayer;
    }

    final player = AudioPlayer();
    _voicePlayer = player;
    _voiceStateSubscription = player.onPlayerStateChanged.listen((state) {
      if (mounted) {
        setState(() {
          _voicePlayerState = state;
        });
      }
    });

    return player;
  }

  @override
  void dispose() {
    _symbolController.dispose();
    _companyNameController.dispose();
    _voiceStateSubscription?.cancel();
    _voicePlayer?.dispose();
    super.dispose();
  }

  Future<void> _submit([String? rawSymbol]) async {
    final symbol = (rawSymbol ?? _symbolController.text).trim().toUpperCase();
    final companyName = rawSymbol == null
        ? _companyNameController.text.trim()
        : null;
    if (symbol.isEmpty || _isLoading) {
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _voiceErrorMessage = null;
      _symbolController.text = symbol;
    });

    try {
      final insight = await widget.client.fetchInsight(
        symbol,
        companyName: (companyName?.isEmpty ?? true) ? null : companyName,
      );
      if (!mounted) {
        return;
      }

      await _voicePlayer?.stop();

      setState(() {
        _insight = insight;
        _recentSymbols
          ..remove(symbol)
          ..insert(0, symbol);
        if (_recentSymbols.length > 6) {
          _recentSymbols.removeRange(6, _recentSymbols.length);
        }
      });
    } on StockInsightException catch (error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _errorMessage = error.message;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _errorMessage = '서버 응답을 불러오지 못했습니다.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _playVoice() async {
    final insight = _insight;
    if (insight == null || _isVoiceLoading) {
      return;
    }

    if (_voicePlayerState == PlayerState.paused) {
      await _voicePlayer?.resume();
      return;
    }

    setState(() {
      _isVoiceLoading = true;
      _voiceErrorMessage = null;
    });

    try {
      final player = _ensureVoicePlayer();
      final audioBytes = await widget.client.createInsightVoice(insight);
      final tempDir = await getTemporaryDirectory();
      final audioFile = File(
        '${tempDir.path}/moneyfy_voice_${DateTime.now().millisecondsSinceEpoch}.mp3',
      );
      await audioFile.writeAsBytes(audioBytes, flush: true);

      await player.stop();
      await player.setSource(DeviceFileSource(audioFile.path));
      await player.resume();
    } on StockInsightException catch (error) {
      if (mounted) {
        setState(() {
          _voiceErrorMessage = error.message;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _voiceErrorMessage = '음성 파일을 재생하지 못했습니다. $error';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isVoiceLoading = false;
        });
      }
    }
  }

  Future<void> _pauseVoice() async {
    if (_voicePlayerState == PlayerState.playing) {
      await _voicePlayer?.pause();
    }
  }

  Future<void> _stopVoice() async {
    await _voicePlayer?.stop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= 900;
            final content = isWide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 360, child: _searchPanel()),
                      const SizedBox(width: 24),
                      Expanded(child: _resultPanel()),
                    ],
                  )
                : Column(
                    children: [
                      _searchPanel(),
                      const SizedBox(height: 20),
                      _resultPanel(),
                    ],
                  );

            return SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isWide ? 32 : 16,
                vertical: 24,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1180),
                  child: content,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _searchPanel() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Moneyfy Insights',
          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '뉴스와 과거 유사 흐름을 바탕으로 한 종목별 인사이트',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade700),
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _symbolController,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    labelText: '티커',
                    hintText: 'AAPL',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onSubmitted: _submit,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _companyNameController,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: '회사명',
                    hintText: 'Apple Inc.',
                    prefixIcon: Icon(Icons.business),
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _isLoading ? null : _submit,
                  icon: _isLoading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.auto_graph),
                  label: Text(_isLoading ? '조회 중' : '조회'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final symbol in _recentSymbols)
              ActionChip(
                avatar: const Icon(Icons.show_chart, size: 18),
                label: Text(symbol),
                onPressed: _isLoading ? null : () => _submit(symbol),
              ),
          ],
        ),
      ],
    );
  }

  Widget _resultPanel() {
    if (_isLoading && _insight == null) {
      return const _LoadingState();
    }

    if (_errorMessage != null && _insight == null) {
      return _ErrorState(message: _errorMessage!, onRetry: () => _submit());
    }

    if (_insight == null) {
      return _EmptyState(onLoad: () => _submit());
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_errorMessage != null) ...[
          _InlineError(message: _errorMessage!, onRetry: () => _submit()),
          const SizedBox(height: 12),
        ],
        _InsightSummaryCard(insight: _insight!),
        const SizedBox(height: 16),
        _NewsListCard(news: _insight!.news),
        const SizedBox(height: 16),
        _VoicePlaybackCard(
          isLoading: _isVoiceLoading,
          playerState: _voicePlayerState,
          errorMessage: _voiceErrorMessage,
          onPlay: () {
            _playVoice();
          },
          onPause: () {
            _pauseVoice();
          },
          onStop: () {
            _stopVoice();
          },
        ),
      ],
    );
  }
}

class StockInsightClient {
  StockInsightClient({required this.baseUrl, required this.httpClient});

  final String baseUrl;
  final http.Client httpClient;

  Future<StockInsight> fetchInsight(
    String symbol, {
    String? companyName,
  }) async {
    await _addSymbol(symbol, companyName: companyName);

    final insightJson = await _getObject('/insights/$symbol');
    final summariesJson = await _getObject(
      '/summaries/$symbol',
      queryParameters: {'limit': '10'},
    );

    return StockInsight.fromApi(
      insightJson: insightJson,
      summariesJson: summariesJson,
      fallbackSymbol: symbol,
      fallbackCompanyName: companyName,
    );
  }

  Future<Uint8List> createInsightVoice(StockInsight insight) async {
    final baseUri = Uri.parse(baseUrl);
    final uri = baseUri.replace(path: '${baseUri.path}/voice/insight');
    final body = {
      'symbol': insight.symbol,
      'insight_summary': insight.summary,
      'news_summaries': [
        for (final news in insight.news)
          {
            'headline': news.headline,
            'summary': news.summary,
          },
      ],
    };

    http.Response response;
    try {
      response = await httpClient
          .post(
            uri,
            headers: const {
              'Content-Type': 'application/json',
              'Accept': 'audio/mpeg',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 45));
    } on TimeoutException {
      throw StockInsightException('음성 생성 시간이 초과되었습니다.');
    } catch (_) {
      throw StockInsightException('음성 생성 서버에 연결할 수 없습니다.');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StockInsightException(
        '음성 생성 오류 ${response.statusCode}: ${_extractError(response.body)}',
      );
    }

    return response.bodyBytes;
  }

  Future<void> _addSymbol(String symbol, {String? companyName}) async {
    final body = <String, Object?>{
      'symbol': symbol,
      'company_name': companyName,
    };
    final decoded = await _sendObject('POST', '/symbols', body: body);
    final status = _firstString(decoded, ['status']);
    if (status != null && status != 'ok') {
      throw StockInsightException(
        _firstString(decoded, ['message']) ?? '종목 등록에 실패했습니다.',
      );
    }
  }

  Future<Map<String, dynamic>> _getObject(
    String path, {
    Map<String, String>? queryParameters,
  }) {
    return _sendObject('GET', path, queryParameters: queryParameters);
  }

  Future<Map<String, dynamic>> _sendObject(
    String method,
    String path, {
    Map<String, String>? queryParameters,
    Object? body,
  }) async {
    final baseUri = Uri.parse(baseUrl);
    final uri = baseUri.replace(
      path: '${baseUri.path}$path',
      queryParameters: queryParameters,
    );
    http.Response response;

    try {
      final headers = const {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      };
      final encodedBody = body == null ? null : jsonEncode(body);
      response = switch (method) {
        'POST' =>
          await httpClient
              .post(uri, headers: headers, body: encodedBody)
              .timeout(const Duration(seconds: 30)),
        'GET' =>
          await httpClient
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 30)),
        _ => throw StockInsightException('지원하지 않는 요청 방식입니다.'),
      };
    } on TimeoutException {
      throw StockInsightException('서버 응답 시간이 초과되었습니다. $baseUrl');
    } on StockInsightException {
      rethrow;
    } catch (_) {
      throw StockInsightException('서버에 연결할 수 없습니다. $baseUrl');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StockInsightException(
        '서버 오류 ${response.statusCode}: ${_extractError(response.body)}',
      );
    }

    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected object');
      }
      return decoded;
    } catch (_) {
      throw StockInsightException('서버 응답 형식이 올바르지 않습니다.');
    }
  }

  String _extractError(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return '${decoded['detail'] ?? decoded['message'] ?? body}';
      }
    } catch (_) {
      // Keep the raw body below when it is not JSON.
    }

    return body.length > 120 ? '${body.substring(0, 120)}...' : body;
  }
}

class StockInsightException implements Exception {
  const StockInsightException(this.message);

  final String message;
}

class StockInsight {
  const StockInsight({
    required this.symbol,
    required this.companyName,
    required this.summary,
    required this.overallView,
    required this.confidence,
    required this.news,
    required this.isReady,
    this.updatedAt,
  });

  final String symbol;
  final String companyName;
  final String summary;
  final MarketView overallView;
  final Confidence confidence;
  final List<StockNews> news;
  final bool isReady;
  final DateTime? updatedAt;

  factory StockInsight.fromApi({
    required Map<String, dynamic> insightJson,
    required Map<String, dynamic> summariesJson,
    required String fallbackSymbol,
    String? fallbackCompanyName,
  }) {
    final insightStatus = _firstString(insightJson, ['status']);
    final summariesStatus = _firstString(summariesJson, ['status']);
    final rawSummaries = summariesStatus == 'ok'
        ? summariesJson['summaries']
        : null;
    final insight = _firstString(insightJson, [
      'insight_summary',
      'insightSummary',
      'summary',
      'analysis',
      'message',
    ]);

    return StockInsight(
      symbol: _firstString(insightJson, ['symbol', 'ticker']) ?? fallbackSymbol,
      companyName: fallbackCompanyName?.isNotEmpty == true
          ? fallbackCompanyName!
          : fallbackSymbol,
      summary: insight ?? '아직 생성된 인사이트가 없습니다.',
      overallView: MarketView.parse(
        _firstString(insightJson, [
          'overall_view',
          'overallView',
          'view',
          'sentiment',
        ]),
      ),
      confidence: Confidence.parse(_firstString(insightJson, ['confidence'])),
      updatedAt: _parseDate(
        _firstString(insightJson, ['updated_at', 'updatedAt']),
      ),
      isReady: insightStatus == 'ok',
      news: rawSummaries is List
          ? rawSummaries
                .whereType<Map>()
                .map(
                  (item) => StockNews.fromJson(Map<String, dynamic>.from(item)),
                )
                .toList()
          : const [],
    );
  }
}

class StockNews {
  const StockNews({
    required this.headline,
    required this.summary,
    required this.sentiment,
    required this.importance,
    this.return1d,
    this.return3d,
    this.return5d,
    this.publishedAt,
    this.url,
  });

  final String headline;
  final String summary;
  final MarketView sentiment;
  final double importance;
  final double? return1d;
  final double? return3d;
  final double? return5d;
  final DateTime? publishedAt;
  final String? url;

  factory StockNews.fromJson(Map<String, dynamic> json) {
    return StockNews(
      headline: _firstString(json, ['headline', 'title']) ?? '제목 없음',
      summary:
          _firstString(json, ['summary', 'llm_summary', 'description']) ??
          '요약이 없습니다.',
      sentiment: MarketView.parse(
        _firstString(json, ['sentiment', 'overall_view', 'view']),
      ),
      importance: _parseDouble(json['importance']) ?? 0.5,
      return1d: _parsePercent(json['return_1d']),
      return3d: _parsePercent(json['return_3d']),
      return5d: _parsePercent(json['return_5d']),
      publishedAt: _parseDate(
        _firstString(json, ['published_at', 'publishedAt', 'datetime', 'date']),
      ),
      url: _firstString(json, ['url', 'link']),
    );
  }
}

enum MarketView {
  positive('긍정', Color(0xFF0E7A4F), Icons.trending_up),
  neutral('중립', Color(0xFF77651D), Icons.trending_flat),
  negative('부정', Color(0xFFC13E3E), Icons.trending_down);

  const MarketView(this.label, this.color, this.icon);

  final String label;
  final Color color;
  final IconData icon;

  static MarketView parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'positive':
      case 'bullish':
        return MarketView.positive;
      case 'negative':
      case 'bearish':
        return MarketView.negative;
      default:
        return MarketView.neutral;
    }
  }
}

enum Confidence {
  low('낮음'),
  medium('보통'),
  high('높음');

  const Confidence(this.label);

  final String label;

  static Confidence parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'low':
        return Confidence.low;
      case 'high':
        return Confidence.high;
      default:
        return Confidence.medium;
    }
  }
}

class _VoicePlaybackCard extends StatelessWidget {
  const _VoicePlaybackCard({
    required this.isLoading,
    required this.playerState,
    required this.onPlay,
    required this.onPause,
    required this.onStop,
    this.errorMessage,
  });

  final bool isLoading;
  final PlayerState playerState;
  final VoidCallback onPlay;
  final VoidCallback onPause;
  final VoidCallback onStop;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final isPlaying = playerState == PlayerState.playing;
    final isPaused = playerState == PlayerState.paused;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.graphic_eq,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  '음성 브리핑',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: isLoading || isPlaying ? null : onPlay,
                  icon: isLoading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(isPaused ? Icons.replay : Icons.play_arrow),
                  label: Text(isPaused ? '재개' : '재생'),
                ),
                OutlinedButton.icon(
                  onPressed: isPlaying ? onPause : null,
                  icon: const Icon(Icons.pause),
                  label: const Text('일시정지'),
                ),
                OutlinedButton.icon(
                  onPressed: isPlaying || isPaused ? onStop : null,
                  icon: const Icon(Icons.stop),
                  label: const Text('정지'),
                ),
              ],
            ),
            if (errorMessage != null) ...[
              const SizedBox(height: 12),
              _InlineError(message: errorMessage!, onRetry: onPlay),
            ],
          ],
        ),
      ),
    );
  }
}

class _InsightSummaryCard extends StatelessWidget {
  const _InsightSummaryCard({required this.insight});

  final StockInsight insight;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        insight.symbol,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0,
                            ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        insight.isReady ? insight.companyName : '처리 대기 중',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
                _ViewPill(view: insight.overallView),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              insight.summary,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                height: 1.45,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _MetricChip(
                  icon: Icons.verified,
                  label: '신뢰도',
                  value: insight.confidence.label,
                ),
                if (insight.updatedAt != null)
                  _MetricChip(
                    icon: Icons.schedule,
                    label: '업데이트',
                    value: _formatDate(insight.updatedAt!),
                  ),
                _MetricChip(
                  icon: Icons.article,
                  label: '요약',
                  value: '${insight.news.length}건',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NewsListCard extends StatelessWidget {
  const _NewsListCard({required this.news});

  final List<StockNews> news;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'News Summaries',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 16),
            if (news.isEmpty)
              Text(
                '표시할 뉴스가 없습니다.',
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: Colors.grey.shade700),
              )
            else
              for (final (index, item) in news.indexed) ...[
                _NewsTile(news: item),
                if (index != news.length - 1)
                  Divider(height: 28, color: Colors.grey.shade200),
              ],
          ],
        ),
      ),
    );
  }
}

class _NewsTile extends StatelessWidget {
  const _NewsTile({required this.news});

  final StockNews news;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _ViewPill(view: news.sentiment, compact: true),
            const SizedBox(width: 8),
            Text(
              '중요도 ${(news.importance * 100).round()}%',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Colors.grey.shade700,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (news.publishedAt != null) ...[
              const SizedBox(width: 8),
              Text(
                _formatDate(news.publishedAt!),
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: Colors.grey.shade600),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text(
          news.headline,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          news.summary,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Colors.grey.shade800,
            height: 1.45,
          ),
        ),
        if (news.return1d != null ||
            news.return3d != null ||
            news.return5d != null) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (news.return1d != null)
                _ReturnChip(label: '1D', value: news.return1d!),
              if (news.return3d != null)
                _ReturnChip(label: '3D', value: news.return3d!),
              if (news.return5d != null)
                _ReturnChip(label: '5D', value: news.return5d!),
            ],
          ),
        ],
      ],
    );
  }
}

class _ReturnChip extends StatelessWidget {
  const _ReturnChip({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final color = value > 0
        ? const Color(0xFF0E7A4F)
        : value < 0
        ? const Color(0xFFC13E3E)
        : const Color(0xFF77651D);
    final prefix = value > 0 ? '+' : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label $prefix${value.toStringAsFixed(2)}%',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ViewPill extends StatelessWidget {
  const _ViewPill({required this.view, this.compact = false});

  final MarketView view;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 5 : 7,
      ),
      decoration: BoxDecoration(
        color: view.color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(view.icon, size: compact ? 14 : 16, color: view.color),
          const SizedBox(width: 5),
          Text(
            view.label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: view.color,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F0E8),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: const Color(0xFF7A5F24)),
          const SizedBox(width: 6),
          Text(
            '$label $value',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: const Color(0xFF5F4B22),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingState extends StatelessWidget {
  const _LoadingState();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: SizedBox(
        height: 360,
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onLoad});

  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SizedBox(
        height: 360,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.candlestick_chart,
                  size: 48,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 14),
                Text(
                  '종목을 선택하세요',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onLoad,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('AAPL 보기'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: SizedBox(
        height: 360,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.warning_amber,
                  size: 48,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 14),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: const Text('다시 시도'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFCAC6)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFC13E3E)),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
          IconButton(
            tooltip: '다시 시도',
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    );
  }
}

String? _firstString(Map<String, dynamic> json, List<String> keys) {
  for (final key in keys) {
    final value = json[key];
    if (value is String && value.trim().isNotEmpty) {
      return value.trim();
    }
    if (value is num) {
      return '$value';
    }
  }

  return null;
}

double? _parseDouble(Object? value) {
  if (value is num) {
    return value.toDouble().clamp(0, 1);
  }
  if (value is String) {
    return double.tryParse(value)?.clamp(0, 1);
  }

  return null;
}

double? _parsePercent(Object? value) {
  final parsed = switch (value) {
    num() => value.toDouble(),
    String() => double.tryParse(value),
    _ => null,
  };

  if (parsed == null) {
    return null;
  }

  return parsed.abs() <= 1 ? parsed * 100 : parsed;
}

DateTime? _parseDate(String? value) {
  if (value == null) {
    return null;
  }

  final number = int.tryParse(value);
  if (number != null) {
    final milliseconds = number > 100000000000 ? number : number * 1000;
    return DateTime.fromMillisecondsSinceEpoch(milliseconds);
  }

  return DateTime.tryParse(value);
}

String _formatDate(DateTime date) {
  final local = date.toLocal();
  return '${local.year}.${_twoDigits(local.month)}.${_twoDigits(local.day)}';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');
