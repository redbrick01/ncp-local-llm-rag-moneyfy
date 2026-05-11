import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:stock_frontend/main.dart';

void main() {
  testWidgets('renders the stock insight entry screen', (tester) async {
    await tester.pumpWidget(const StockInsightApp());

    expect(find.text('Moneyfy Insights'), findsOneWidget);
    expect(find.text('티커'), findsOneWidget);
    expect(find.text('회사명'), findsOneWidget);
    expect(find.text('조회'), findsOneWidget);
    expect(find.text('AAPL'), findsWidgets);
  });

  testWidgets('renders server insight results', (tester) async {
    final client = StockInsightClient(
      baseUrl: 'http://example.test',
      httpClient: MockClient((request) async {
        if (request.method == 'POST' && request.url.path == '/symbols') {
          return http.Response(
            jsonEncode({'status': 'ok', 'symbol': 'AAPL'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.method == 'GET' && request.url.path == '/insights/AAPL') {
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'symbol': 'AAPL',
              'insight_summary': '아이폰 수요와 서비스 매출이 주가 흐름의 핵심입니다.',
              'overall_view': 'positive',
              'confidence': 'high',
              'updated_at': '2026-05-11T00:00:00',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        if (request.method == 'GET' && request.url.path == '/summaries/AAPL') {
          expect(request.url.queryParameters['limit'], '10');
          return http.Response(
            jsonEncode({
              'status': 'ok',
              'symbol': 'AAPL',
              'summaries': [
                {
                  'headline': 'Apple reports steady services growth',
                  'llm_summary': '서비스 부문 성장세가 유지됐습니다.',
                  'sentiment': 'positive',
                  'importance': 0.8,
                  'return_1d': 0.012,
                  'return_3d': -0.004,
                  'return_5d': 0.021,
                },
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }

        return http.Response(
          jsonEncode({'detail': 'not found'}),
          404,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    await tester.pumpWidget(
      MaterialApp(home: StockInsightPage(client: client)),
    );
    await tester.enterText(find.byType(TextField).at(0), 'AAPL');
    await tester.enterText(find.byType(TextField).at(1), 'Apple Inc.');
    await tester.tap(find.widgetWithText(FilledButton, '조회'));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();

    expect(find.text('AAPL'), findsWidgets);
    expect(find.text('긍정'), findsWidgets);
    expect(find.text('Apple reports steady services growth'), findsOneWidget);
    expect(find.text('1D +1.20%'), findsOneWidget);
    expect(find.text('3D -0.40%'), findsOneWidget);
  });
}
