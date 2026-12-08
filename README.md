# Pedidos em Campo

Teste técnico para o Grupo BTZ.

O vendedor visita clientes em regiões com internet instável. O app permite consultar, criar e editar pedidos mesmo sem conexão: tudo é salvo no aparelho e enviado sozinho quando a internet volta. Clientes e produtos também ficam disponíveis offline.

Os usuários (vendedor e admin) não são cadastrados no app: o candidato os cria pela API (Swagger). O app é para quem vende; o admin só consulta a lista de usuários.

## Requisitos atendidos

| Req. | O que pede | Onde está |
| --- | --- | --- |
| R1 | Login e-mail/senha; token no secure storage; chave fora do código | `modules/auth/`, `shared/storage/secure_storage_service.dart`, `shared/network/api_constants.dart` |
| R2 | 401 volta ao login sem apagar dados | `shared/network/rest_client.dart` (`onSessionInvalid`), `shared/session/session_controller.dart` |
| R3 | Listas paginadas com loading, erro e vazio | `shared/widgets/app_paged_list.dart`, `list_state_views.dart` |
| R4 | Criar, editar e mudar status do pedido | `modules/orders/orders_repository.dart`, `order_form_page.dart`, `order_detail_page.dart` (Enviar/Faturar) |
| R5 | Offline: lista do SQLite, salva local | `modules/orders/orders_repository.dart`, `shared/database/orders_dao.dart` |
| R6 | Fila FIFO, remove só após confirmação | `shared/database/sync_queue_dao.dart`, `modules/sync/sync_service.dart` |
| R7 | Indicador Sincronizado · Pendente · Conflito · Erro (status real do pedido + ampulheta quando enviado e ainda não sincronizado) | `shared/widgets/sync_status_chip.dart`, `shared/models/sync_status.dart` |
| R8 | Conflito 409 (E35): manter a minha ou usar a do servidor | `modules/orders/pages/order_conflict_page.dart` |
| R9 | Riverpod para estado e DI | `*_controller.dart`, `shared/providers/` |
| R10 | SQLite com migrations (v1 → v5) | `shared/database/app_database.dart`, `shared/database/migrations/` |
| R11 | Testes de Notifier e Repository | `test/` |
| R12 | Este README | — |

## Como rodar

Pré-requisitos: Flutter 3.50.1 / Dart 3.14 (fixado em `.fvmrc`; com fvm use `fvm flutter ...`) e Android SDK com emulador ou aparelho.

1. `flutter pub get`
2. **Configure a API:** copie `.env.example` para `.env` na raiz e preencha:
   - `API_BASE_URL` — endereço base da API de teste;
   - `X_API_KEY` — chave gerada pelo candidato na própria API (Swagger).

   O `.env` está no `.gitignore`; não commite.
3. Cadastre pelo Swagger os usuários que vão entrar no app (um `admin` e um `seller`).
4. `flutter run --dart-define-from-file=.env`

Sem a URL o login mostra "URL da API não configurada"; sem a chave, "Chave da API não configurada". Nos dois casos não há chamada.

Após alterar o `.env`, pare e rode de novo: hot reload/restart não recarrega `--dart-define`.

### Pelo Android Studio

1. Seletor de execução (ao lado do ▶) → **Edit Configurations…**
2. Configuração Flutter do `lib/main.dart`.
3. Em **Additional run args**: `--dart-define-from-file=.env`
4. **Apply** → Run/Debug.

## Build / deploy

```sh
flutter build apk --release --dart-define-from-file=.env
flutter build apk --debug --dart-define-from-file=.env
```

O APK sai em `build/app/outputs/flutter-apk/` (`app-release.apk` / `app-debug.apk`). Instale com `adb install -r <arquivo>`. Há também um APK pronto entregue à parte pelo autor (não versionado); ou gere com o comando acima. A chave vai embutida no binário via `--dart-define` (ver trade-offs).

## Arquitetura

```
lib/
  modules/<feature>/       auth, orders, customers, products, users, profile, sync, home, splash
    <feature>_api.dart          chamadas HTTP (payload/params → resposta)
    <feature>_repository.dart   junta API e SQLite (quando há offline)
    <feature>_controller.dart   Notifier do Riverpod: estado e ações da tela
    models/ pages/ widgets/
  shared/                  database, network, storage, session, theme, utils, widgets, routes, providers
```

- **Riverpod** para estado e injeção de dependência: banco, `RestClient` e DAOs entram por provider, o que permite trocar por mock nos testes.
- **Dio** num `RestClient` único com dois clientes: `public` (só `X-Api-Key`; login e `/candidate/*`) e `private` (`X-Api-Key` + `Bearer`; `/auth/me`, `/auth/logout`, `/orders*`), com interceptor de 401.
- **Offline-first:** a tela lê sempre do SQLite; a rede só atualiza o cache (upsert sem pisar em pendente ou conflito). Toda escrita grava registro + item da fila numa transação.

```
tela → Repository → SQLite (Pendente + fila)
                        │  volta conexão / salvou online / "Sincronizar agora"
                        ▼
                SyncService (FIFO: catálogo antes dos pedidos)
   2xx → remove da fila → Sincronizado
   409 versão mudou (E35) → Conflito (usuário escolhe)
   409 E34 / 422 → Erro com motivo do servidor (corrigido editando)
   5xx → registra erro, fila segue
   rede / 401 → para a fila, dados ficam; 401 → login, retoma após login
```

## Decisões e trade-offs

- **Chave via `.env` + `--dart-define-from-file`:** fora do código e do Git, sem dependência nova. Fica embutida no APK; em produção iria para um backend próprio.
- **Token no secure storage**, nunca no SQLite nem em log.
- **Sessão de 6h sem refresh:** token expirado + online → login (só o token é apagado); offline → continua criando pedidos como Pendente. Biometria (`local_auth`) opcional, oferecida após o 1º login e configurável no Perfil.
- **Fila FIFO** que só remove o item após 2xx; erro de um pedido não trava os outros.
- **Conflito × recusa:** o 409 vem sem código no corpo, então o app busca o pedido e compara a versão: mudou → E35 (comparação lado a lado, "Manter a minha" reenvia com a versão do servidor, "Usar a do servidor" descarta a local); igual (E34) ou 422 → Erro com a mensagem do servidor, corrigido editando. No catálogo, CNPJ/SKU duplicado vira Conflito com o registro do servidor para comparar ("Usar o do servidor" / "Editar e reenviar"); duplicado sem registro para comparar vira Erro.
- **Catálogo offline:** clientes e produtos criados sem rede ganham uuid provisório (`local-…`), trocado nos pedidos quando o servidor confirma.
- **Isolamento por usuário no aparelho:** dados guardam `owner_user_uuid`; lista e fila filtram pelo usuário logado (unicidade em `(owner_user_uuid, server_uuid)`).
- **Logout híbrido:** o usuário escolhe manter os pendentes no aparelho ou apagar seus dados locais; só os dados dele são afetados.
- **Migrations:** v1 base; v2 snapshot do servidor e configurações; v3 motivo do conflito; v4 fila do catálogo e usuários; v5 snapshot do catálogo. Migration publicada não muda.
- **Sem idempotência na API:** se a resposta de um POST se perder, o reenvio pode duplicar o pedido.
- **Itens excluídos no servidor:** pedidos sincronizados que somem da página são removidos no refresh; clientes e produtos só recebem upsert, então excluídos no servidor continuam no cache.
- **Fontes empacotadas** para não depender de download em campo.
- **Testes mínimos** focados no núcleo (sessão, sync, repositórios, migration).

## Testes

```sh
flutter test
flutter analyze
```

23 testes, sem rede (`mocktail` e SQLite em memória com `sqflite_common_ffi`):

- `session_controller_test` — regras de abertura de sessão, biometria e 401.
- `sync_test` — FIFO com remoção após confirmação, falha de rede mantém na fila, 409 de versão vira Conflito, resolução "Manter a minha"/"Usar a do servidor", pedido com cliente criado offline.
- `orders_repository_test` — criação offline enfileirada, edição de rascunho, refresh sem pisar em pendente, permissão do vendedor, isolamento por usuário, logout.
- `customers_repository_test` — busca com SQL malicioso (`' OR 1=1 --`) não retorna todos os clientes.
- `app_database_test` — instalação nova e upgrade preservando pedidos.
- `validators_test` — CNPJ e e-mail.

## Melhorias futuras

- Tirar a chave da API do cliente (backend intermediário).
- Remover do cache clientes e produtos excluídos no servidor.
- Testes de integração em aparelho (biometria, offline real).
