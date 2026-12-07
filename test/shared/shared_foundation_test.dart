import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:field_orders/app.dart';
import 'package:field_orders/shared/models/api_response.dart';
import 'package:field_orders/shared/models/sync_status.dart';
import 'package:field_orders/shared/network/api_exception.dart';
import 'package:field_orders/shared/theme/app_theme.dart';
import 'package:field_orders/shared/utils/currency_utils.dart';
import 'package:field_orders/shared/utils/formatters.dart';
import 'package:field_orders/shared/widgets/list_state_views.dart';
import 'package:field_orders/shared/widgets/sync_status_chip.dart';

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    await initializeDateFormatting('pt_BR');
    TestWidgetsFlutterBinding.ensureInitialized();
    AppTheme.light;
    AppTheme.code(Colors.black);
    await GoogleFonts.pendingFonts();
  });

  group('Formatters', () {
    test('currency em pt-BR', () {
      expect(CurrencyUtils.format(1944.5), 'R\$\u00a01.944,50');
      expect(CurrencyUtils.format(4812.6), 'R\$\u00a04.812,60');
      expect(CurrencyUtils.format(0.1 + 0.2), 'R\$\u00a00,30');
    });

    test('cnpj', () {
      expect(Formatters.cnpj('12345678000190'), '12.345.678/0001-90');
      expect(Formatters.cnpj('123'), '123');
    });

    test('shortCode usa o fim aleatório do UUIDv7', () {
      // Mesmo prefixo de horário (criados juntos): códigos diferentes.
      const first = '01a24413-7c2e-7b1a-9d4e-3f8a1c6b2e01';
      const second = '01a24415-7c2e-7b1a-8a33-b9c04d7e5f92';
      expect(Formatters.shortCode(first), '#6B2E-01');
      expect(Formatters.shortCode(second), '#7E5F-92');
      expect(Formatters.shortCode(first), isNot(Formatters.shortCode(second)));
    });

    test('relativeDate', () {
      final now = DateTime(2026, 12, 4, 15);
      expect(Formatters.relativeDate(now, now: now), 'agora');
      expect(
        Formatters.relativeDate(DateTime(2026, 12, 4, 14, 55), now: now),
        'há 5 min',
      );
      expect(
        Formatters.relativeDate(DateTime(2026, 12, 4, 12), now: now),
        'há 3 h',
      );
      expect(
        Formatters.relativeDate(DateTime(2026, 12, 3, 9, 5), now: now),
        'ontem, 09:05',
      );
      expect(
        Formatters.relativeDate(DateTime(2026, 12, 1), now: now),
        'há 3 dias',
      );
      expect(
        Formatters.relativeDate(DateTime(2026, 11, 1), now: now),
        '01/11/2026',
      );
    });
  });

  group('ApiException.fromDio', () {
    final request = RequestOptions(path: '/orders');

    test('lê envelope de erro com errors por campo', () {
      final error = DioException(
        requestOptions: request,
        response: Response(
          requestOptions: request,
          statusCode: 422,
          data: {
            'status': 422,
            'message': 'Validação falhou',
            'errors': {
              'email': ['inválido'],
            },
          },
        ),
      );
      final ex = ApiException.fromDio(error);
      expect(ex.status, 422);
      expect(ex.message, 'Validação falhou');
      expect(ex.errors, {
        'email': ['inválido'],
      });
    });

    test('status vem do HTTP, não do corpo', () {
      ApiException fromHttp(int statusCode) => ApiException.fromDio(
        DioException(
          requestOptions: request,
          response: Response(
            requestOptions: request,
            statusCode: statusCode,
            data: {'status': 404, 'message': 'Erro'},
          ),
        ),
      );

      expect(fromHttp(409).status, 409);
      expect(fromHttp(401).status, 401);
      expect(fromHttp(409).message, 'Erro');
    });

    test('sem resposta vira erro de rede', () {
      final ex = ApiException.fromDio(
        DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
        ),
      );
      expect(ex.isNetworkError, isTrue);
    });
  });

  test('ApiResponse/PageMeta fromMap ↔ toMap', () {
    final map = {
      'status': 200,
      'message': 'ok',
      'data': [1, 2],
      'meta': {'current_page': 1, 'per_page': 15, 'total': 20, 'last_page': 2},
    };
    final response = ApiResponse<List<int>>.fromMap(
      map,
      (d) => (d! as List).cast<int>(),
    );
    expect(response.meta!.hasNextPage, isTrue);
    expect(response.toMap((d) => d), map);
  });

  testWidgets('SyncStatusChip mostra palavra e ícone', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: SyncStatusChip(status: SyncStatus.conflict, showLabel: true),
        ),
      ),
    );
    expect(find.text('Conflito'), findsOneWidget);
    expect(find.byIcon(Icons.sync_problem), findsOneWidget);
  });

  testWidgets('ErrorStateView chama onRetry', (tester) async {
    var retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(body: ErrorStateView(onRetry: () => retries++)),
      ),
    );
    await tester.tap(find.text('Tentar novamente'));
    expect(retries, 1);
  });

  testWidgets('App abre placeholder com logo', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: App()));
    expect(find.bySemanticsLabel('Grupo BTZ'), findsOneWidget);
    expect(find.text('Pedidos em Campo'), findsOneWidget);
  });
}
