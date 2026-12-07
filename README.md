# Pedidos em Campo

Teste técnico para o Grupo BTZ.

Vendedores visitam clientes em lugares com internet instável. O app deixa consultar, criar e editar pedidos sem conexão e envia tudo sozinho quando a internet volta. Clientes, produtos e usuários vêm da API de teste (`https://ws-teste-mobile.grupobtz.com.br/api/v1`).

| Req. | O que pede | Onde está |
| --- | --- | --- |
| R1 | Login e-mail/senha, token só no secure storage; chave via `.env` | `modules/auth/`, `shared/storage/secure_storage_service.dart` |
| R2 | 401 volta ao login sem apagar dados | `shared/network/rest_client.dart` (`onSessionInvalid`), `shared/session/session_controller.dart`, `app.dart` |
| R3 | Listas paginadas com loading, erro e vazio | `shared/widgets/app_paged_list.dart`, `list_state_views.dart`, `*/pages/*_page.dart` |
| R4 | Criar, editar e mudar status do pedido | `modules/orders/orders_repository.dart`, `order_form_page.dart`, `order_status_sheet.dart` |
| R5 | Offline: lista do SQLite, salva local | `modules/orders/orders_repository.dart`, `shared/database/orders_dao.dart` |
| R6 | Fila FIFO, remove só após confirmação | `shared/database/sync_queue_dao.dart`, `modules/sync/sync_service.dart` |
| R7 | Indicador Sincronizado · Pendente · Conflito | `shared/widgets/sync_status_chip.dart`, `shared/models/sync_status.dart` |
| R8 | Conflito 409 (E35): manter a minha ou usar a do servidor | `modules/orders/pages/order_conflict_page.dart`, `OrdersRepository.resolveKeepMine/resolveUseServer` |
| R9 | Riverpod para estado e DI | `*_controller.dart`, `shared/providers/`, `shared/database/database_providers.dart` |
| R10 | SQLite com migrations v1 → v3 | `shared/database/app_database.dart`, `shared/database/migrations/` |
| R11 | Testes de Notifier e Repository | `test/` |
| R12 | Este README | — |

## Como rodar

Flutter 3.50.1 / Dart 3.14 (versão fixada em `.fvmrc`; com fvm use `fvm flutter ...`).

1. `flutter pub get`
2. Copie `.env.example` para `.env` e preencha `API_BASE_URL` (já vem com a URL da API de teste) e `X_API_KEY`. A chave é gerada pelo candidato em `POST /candidate/key` (Swagger). O `.env` está no `.gitignore`; não commite.
3. Cadastre pelo Swagger os usuários que vão entrar no app (um `admin` e um `seller`). O app não cria usuários.
4. `flutter run --dart-define-from-file=.env`

Sem a URL o login mostra "URL da API não configurada"; sem a chave, "Chave da API não configurada". Nos dois casos não faz chamada.

### Pelo Android Studio

1. Seletor de execução (ao lado do ▶) → **Edit Configurations…**
2. Selecione a configuração Flutter do `lib/main.dart`.
3. Em **Additional run args**: `--dart-define-from-file=.env`
4. **Apply** → Run/Debug.

Após alterar o `.env`, pare e rode de novo (hot reload/restart não recarrega valores de `--dart-define`). Sem o argumento aparece "URL da API não configurada".

Testes e análise:

```sh
flutter test
flutter analyze
```

## Arquitetura

Um módulo por área em `lib/modules/<modulo>/`:

- `<modulo>_controller.dart` — Notifier do Riverpod com estado e lógica da tela (módulos com estado próprio; `home` só tem a página com a barra inferior; pedidos também têm `order_form_controller.dart`). As páginas só desenham e chamam o controller; regras de negócio ficam no repositório e no sync.
- `<modulo>_api.dart` — chamadas HTTP: recebe payload/params, devolve a resposta.
- `<modulo>_repository.dart` — quando tem cache/offline; junta API e SQLite.
- `models/`, `widgets/`, `pages/`.

O que é global fica em `lib/shared/` (database, network, storage, session, theme, utils, widgets, routes, providers).

- **Riverpod** para estado e injeção de dependência. Banco, `RestClient` e DAOs entram por provider, o que deixa os testes trocarem tudo por mock.
- **RestClient** é um Dio único com duas instâncias: `public` (só `X-Api-Key`, usado em `/auth/login` e `/candidate/*`) e `private` (`X-Api-Key` + `Bearer`, usado em `/auth/me`, `/auth/logout` e `/orders*`). O `private` tem o interceptor de 401.
- **SQLite é a fonte da UI.** As telas leem do banco; quando há internet o repositório baixa a página do servidor e faz upsert, sem pisar em pedido local pendente ou em conflito.
- **Fila FIFO** (`sync_queue`): toda escrita de pedido grava pedido + itens + item da fila numa transação. O `SyncService` envia na ordem e só remove o item depois do 2xx.

```
  tela ──> OrdersRepository ──> SQLite (pedido Pendente + sync_queue)
                                   │
       volta conexão / salvou online / "Sincronizar agora"
                                   ▼
                           SyncService (FIFO)
                                   │
          ┌────────────┬───────────┼──────────────┬────────────┐
         2xx          409         409 (E34)       5xx /      401 / rede
          │       versão mudou    ou 422         outros          │
          ▼          (E35)           │              │            ▼
  remove da fila,     │              ▼              ▼     para a fila,
  grava uuid/versão   ▼      Conflito com o   registra erro,  dados ficam;
  → Sincronizado   Conflito,  motivo do       fila segue     401 → login,
                   fila segue servidor, segue                retoma após login
```

## Banco

Tabelas: `orders`, `order_items`, `sync_queue`, `customers`, `products` e (v2) `app_settings`.

- `orders` guarda `server_uuid` (nulo até o servidor confirmar), `owner_user_uuid`, `version` e `sync_status` (`synced`/`pending`/`conflict`). Unicidade em `(owner_user_uuid, server_uuid)`.
- `order_items` e `sync_queue` apontam para `orders` com `ON DELETE CASCADE`.

Migrations (`shared/database/migrations/`), aplicadas em ordem no `onCreate`/`onUpgrade`:

- **v1** — tabelas de pedidos, itens, fila, clientes e produtos, com índices.
- **v2** — `orders.server_snapshot` e `orders.conflict_detected_at`, para guardar a versão do servidor quando dá conflito e mostrar a comparação; e `app_settings` (tema e biometria por usuário).
- **v3** — `orders.conflict_reason`: mensagem do servidor quando ele recusa a alteração (422, 409 E34).

Migration já publicada não muda; correção entra em versão nova. O teste de migration abre um banco v1 com dados, sobe para a versão atual e confere que nada se perdeu.

## Sessão

O token dura 6h e a API não tem refresh. `expires_at` vem no login. Token, validade e usuário ficam no secure storage; a X-Api-Key não (vem de `ApiConstants.apiKey`).

- Sem token salvo → login.
- Token expirado e online → apaga só o token (banco e fila ficam) → login.
- Token válido, online ou offline → biometria se ativada, senão entra direto.
- Token expirado e offline → entra (com biometria, se ativada) e mostra "Sessão expirada. Você pode continuar criando pedidos, mas precisará fazer login para sincronizar." Os pedidos ficam Pendente. Quando a internet volta, vai para o login.
- 401 em qualquer chamada autenticada → para a fila, mantém os dados e leva ao login. Depois do novo login a fila retoma.

Biometria (`local_auth`) é oferecida num bottom sheet após o primeiro login, se o aparelho suporta, e pode ser ligada/desligada no Perfil.

Dados locais guardam o dono (`owner_user_uuid`); lista e fila filtram pelo usuário logado. O admin vê todos os pedidos que o servidor devolve.

## Decisões e trade-offs

- **Indicador de sync nos pedidos.** Card mostra só um ícone pequeno no cabeçalho para os três estados (Sincronizado, Pendente, Conflito; a palavra fica no tooltip e no leitor de tela); conflito mantém a borda e "Toque para resolver". Enviado/faturado ainda pendente aparece como "Pendente" no card e no detalhe, pois o servidor ainda não recebeu; o detalhe mostra ícone + palavra discreta do sync (R7). O filtro por status usa o status gravado: um enviado pendente aparece no chip Enviado.
- **Chave da API via `.env` + `--dart-define-from-file`.** A X-Api-Key vem do `.env` via `--dart-define` (fora do código e do Git). O `RestClient` lê de `ApiConstants.apiKey`; não é copiada para o secure storage (lá fica só o que é da sessão). Num app em produção ela não ficaria no cliente; iria para um backend próprio.
- **Clientes e produtos offline com fila própria.** Criar, editar e excluir salvam no aparelho com uuid temporário (`local-…`); o sync envia essa fila antes dos pedidos e troca o uuid nos pedidos que o usam. Recusa do servidor (409/422) marca o item como Conflito com o motivo, mostrado no card e no detalhe; corrige-se editando.
- **Cache não remove o que foi excluído no servidor.** O refresh só faz upsert.
- **Paginação com pré-carga padrão do `infinite_scroll_pagination`.** São 10 itens por requisição e a próxima página é pedida quando um dos 3 últimos itens aparece (`invisibleItemsThreshold` padrão). Na abertura carrega o suficiente para encher a tela; depois, só ao rolar perto do fim. Em tela alta parece vir "mais de 10 de uma vez" porque o cache SQLite responde na hora e as páginas seguidas chegam juntas.
- **Recusa do servidor vira Conflito.** O 409 vem sem código de erro no envelope, então E34 × E35 é decidido buscando o pedido (`GET`) e comparando a versão: mudou → E35 → Conflito para o usuário resolver. Igual (E34, status não permite) ou 422 → também Conflito, guardando a mensagem do servidor em `conflict_reason` e o pedido do servidor como snapshot; sem isso a entrada ficaria Pendente para sempre. "Usar a do servidor" descarta a fila do pedido; "Manter a minha" reenvia. Pedido recusado (com motivo) ainda pode ser editado: salvar troca o envio na fila e volta a Pendente; o picker de produto só oferece ativos. Create recusado (422) não tem pedido no servidor: fica sem snapshot e "Usar a do servidor" apaga o pedido local. 5xx e outros só registram o erro no item; a fila segue para os outros pedidos.
- **Status do erro é o HTTP**, não o `status` do corpo (o Swagger mostra corpo `404` em respostas 409/401).
- **"Manter a minha" reenvia com a versão do servidor**; o envio lê a versão da linha do pedido, não do payload salvo na fila.
- **Pedido criado offline e editado antes do envio** não gera create + update: o payload do create na fila é substituído. Se a edição acontece durante o POST, o item vira update em vez de ser removido.
- **Refresh × POST do create.** Se puxar a lista durante o POST, o refresh pode inserir o pedido recém-criado como linha nova; ao confirmar o envio, essa cópia é apagada (mesmo dono e `server_uuid`). Limite que continua: a API não tem idempotência, então se a resposta do POST se perder (timeout) o pedido é reenviado e pode duplicar no servidor.
- **`UNIQUE(owner_user_uuid, server_uuid)`** em vez de `server_uuid` único: no mesmo aparelho o admin cacheia pedido do vendedor, e uma unicidade global quebraria o upsert do vendedor.
- **Datas gravadas em UTC (ISO-8601)**, porque a ordenação no SQLite é por texto e o servidor manda `-03:00`.
- **Fontes empacotadas** em `assets/fonts/` com `GoogleFonts.config.allowRuntimeFetching = false`: o `google_fonts` baixaria a Roboto em runtime e o primeiro uso offline cairia na fonte do sistema.
- **`androidx.appcompat` no Gradle** e tema `Theme.AppCompat`: exigência do `local_auth` no Android (crash no Android ≤ 8 sem isso).
- **`local_auth` oficial**, com `local_auth_android`/`local_auth_darwin` diretos só para traduzir os textos do diálogo.
- **Flutter 3.50**: Material saiu do SDK, os imports são `package:material_ui/material_ui.dart`.
- **Sem refresh token**: sessão vencida exige novo login; nada local é apagado.
- **Abas com Scaffold próprio dentro da shell**: a shell tira o `viewInsets` do teclado antes das abas; senão cada aba desconta o teclado duas vezes e a lista some ao focar a busca.
- **Tema escuro mais claro que o tokens.json** (bg `#172B30`, surface `#1F363C`, surface-sunken `#284349`, border `#3B5A62`, border-strong `#7F9FA7`). Contraste (WCAG): ink 12,85 / 11,09 / 9,20 sobre bg / surface / sunken; ink-muted 7,05 / 6,08 / 5,05; primary 6,86 / 5,92 / 4,91; accent (menor) 6,48 / 5,59 / 4,64; border-strong (contorno) 5,21 / 4,49 / 3,73.

## Testes

Sem rede: Dio/API mockados com `mocktail` e banco em memória com `sqflite_common_ffi`.

- **Notifiers**: `SessionController` (regras de abertura, 401, volta da conexão) e `SyncController` (FIFO, remove só após 2xx, rede e 401 param a fila, 409 E35 vira conflito, 409 E34 e 422 viram conflito com motivo, 5xx só registra, erro não trava a fila, edição durante envio, contagem de pendentes, envio automático ao salvar online).
- **Repositories**: `OrdersRepository` (regras de edição/status, conflito, `resolveUseServer`) e `CustomersRepository`/`ProductsRepository` (salva local e enfileira) e sync do catálogo (ordem antes dos pedidos, recusa com motivo); `CustomersController` espera a 1ª leitura de rede antes do refresh; `AuthController` (sem chave no `.env` não chama a API, erro inesperado sai do loading).
- **Banco**: migration v1 → v3 preservando dados, cópia do refresh removida no confirmSync, atomicidade, upsert sem pisar pendente, cascade, paginação e busca com `' OR 1=1 --` e curingas.
- **Widgets**: lista de pedidos, home, perfil e base compartilhada (tema, chip de status).

## Melhorias futuras

- Tirar a chave da API do cliente (backend intermediário).
- Remover do cache itens excluídos no servidor.
- Busca e filtro de status consultando o servidor, não só o cache.
- Testes de integração em aparelho (biometria, fluxo offline real).
