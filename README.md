# Pedidos em Campo

## Sobre o app

O app atende o vendedor que visita clientes em locais com internet instável. Ele permite consultar, criar e editar pedidos mesmo sem conexão. Os dados ficam salvos no aparelho e são enviados automaticamente quando a internet volta. Clientes e produtos também funcionam offline.

Os usuários (vendedor e admin) não são cadastrados pelo app, e sim pela API do teste, no Swagger. O app é voltado para quem está em campo, não para a administração de contas.

O vendedor vê apenas os próprios pedidos. Ele cria, edita e exclui rascunhos e envia os próprios pedidos. O admin vê os pedidos de todos os vendedores, com o nome do responsável por cada um, também pode editar rascunhos e enviar, e é o único que fatura um pedido (Enviado para Faturado). No Perfil, o admin também acessa a lista de usuários cadastrados.

## Como rodar

O projeto usa Flutter 3.50.1 com Dart 3.14, versão fixada no `.fvmrc` (com fvm, troque `flutter` por `fvm flutter`). É necessário um emulador ou aparelho Android.

1. Rode `flutter pub get`.
2. Copie `.env.example` para `.env` na raiz e preencha `API_BASE_URL` com o endereço da API e `X_API_KEY` com a chave gerada na própria API do teste. O `.env` está no `.gitignore`.
3. Cadastre pelo Swagger os usuários que vão acessar o app (um `admin` e um `seller`).
4. Rode `flutter run --dart-define-from-file=.env`.

Se a URL ou a chave estiverem ausentes, o login exibe um aviso e nenhuma chamada é feita. Após alterar o `.env`, é preciso parar e rodar novamente, pois o hot reload não recarrega o `--dart-define`.

No Android Studio, abra Edit Configurations, selecione a configuração do `lib/main.dart` e informe `--dart-define-from-file=.env` em Additional run args.

## APK

```sh
flutter build apk --release --dart-define-from-file=.env
```

O arquivo é gerado em `build/app/outputs/flutter-apk/app-release.apk`. Um APK pronto acompanha a entrega para instalação direta.

## Organização do código

```text
lib/
├── main.dart
├── app.dart
├── modules/
│   ├── orders/
│   │   ├── orders_api.dart             chamadas HTTP
│   │   ├── orders_repository.dart      junta API e SQLite
│   │   ├── orders_controller.dart      estado e ações da tela
│   │   ├── orders_state.dart           estado imutável do controller
│   │   ├── models/
│   │   ├── pages/
│   │   └── widgets/
│   └── ...                             auth, customers, products, users, profile, sync, home, splash (mesma estrutura)
└── shared/                             constants, database, models, network, providers, routes, session, storage, theme, utils, widgets
```

Cada módulo reúne as camadas da sua feature:

- `*_api.dart`: chamadas HTTP da feature; recebe os parâmetros e devolve os models, convertendo erros do Dio em `ApiException`.
- `*_repository.dart`: junta API e SQLite; grava no aparelho, enfileira o envio e atualiza o cache, nas features que funcionam offline.
- `*_controller.dart`: Notifier do Riverpod com o estado e as ações usadas pelas páginas.
- `*_state.dart`: estado imutável do controller quando ele tem mais de um campo (auth, orders e sync).
- `models/`: modelos e enums da feature, com `fromMap` e `toMap`.
- `pages/`: telas.
- `widgets/`: componentes usados pelas telas da feature.
- `shared/`: o que é reutilizado entre módulos, como banco e DAOs, Dio, sessão, tema, utilitários e widgets comuns.

Nem todo módulo tem todas as camadas; home, profile e splash, por exemplo, têm apenas controller e telas.

O código é organizado por feature, de modo que cada parte do app fica em um só lugar. O Riverpod cuida do estado e da injeção de dependência, o que também permite substituir o banco e a API por mocks nos testes.

A rede usa o Dio com dois clientes: um para as APIs públicas, sem token, que envia apenas a chave da API (login e rotas do candidato), e outro para as APIs privadas, autenticadas, que envia a chave e o token do usuário (pedidos e dados da sessão). Ao receber um 401, o app retorna ao login sem apagar os dados do aparelho.

A tela sempre lê do SQLite. A internet serve apenas para atualizar esse cache e esvaziar a fila de envio:

```mermaid
flowchart TD
    A[Início] --> B[Salva no aparelho e entra na fila]
    B --> C{Tem internet?}
    C -->|Não| D[Fica pendente até a conexão voltar]
    C -->|Sim| E[Envia ao servidor]
    E --> F{Servidor aceitou?}
    F -->|Sim| G[Sincronizado]
    F -->|Não| H[Conflito ou Erro, resolvido pelo usuário]
    D --> I[Fim]
    G --> I
    H --> I
```

Ao abrir, o app decide entre o login e a Home conforme a sessão salva:

```mermaid
flowchart TD
    A[Início] --> B{Tem sessão salva?}
    B -->|Não| C[Login]
    B -->|Sim| D{Biometria ativa?}
    D -->|Sim| E[Biometria]
    D -->|Não| F[Home]
    E --> F
    C --> G[Fim]
    F --> G
```

## Decisões e trade-offs

### Chave da API e sessão

A chave da API fica no `.env` e chega ao app via `--dart-define`. Assim ela fica fora do código e do Git, mas acaba embutida no APK. O token do usuário fica no secure storage, nunca no SQLite nem em log.

A sessão dura 6 horas e a API não oferece refresh. Se o token expira e há internet, o app solicita novo login. Sem internet, o vendedor continua criando pedidos, que ficam pendentes. Após o primeiro login, o app oferece acesso por biometria, que pode ser desativada no Perfil.

### Offline e sincronização

A fila de envio é FIFO e remove o item somente após a confirmação do servidor. Se um pedido falha, os demais continuam.

Clientes e produtos criados offline recebem um id provisório, substituído nos pedidos quando o servidor confirma o cadastro.

### Conflito e erro

São tratados dois casos que parecem iguais, mas não são. Quando o pedido foi alterado no servidor durante a edição local (409 por versão), ele passa a Conflito e o usuário compara as duas versões, escolhendo "Manter a minha" ou "Usar a do servidor". Quando o servidor apenas recusa o pedido, ele fica como Erro, com a mensagem do servidor, e é corrigido pela edição.

A tela de conflito compara a versão do aparelho com a do servidor campo a campo e destaca as divergências: o que foi adicionado aparece em verde, o que foi removido em vermelho e o que foi alterado em azul (nos itens do pedido, por produto), com os sinais +, − e ~ além da cor. A comparação vale para pedidos, clientes e produtos.

### Dados por usuário

Os dados no aparelho ficam separados por usuário, o que permite trocar de usuário sem misturar pedidos, clientes ou pendências. No logout, o usuário escolhe entre manter os pendentes ou apagar os dados locais.

### Banco

O banco tem 5 migrations, criadas conforme a evolução do app. Nenhuma migration foi alterada após criada; cada mudança entrou em uma nova.

### Limitações

A API não tem idempotência no POST. Se a resposta se perder no caminho, o reenvio pode duplicar o pedido. Além disso, clientes e produtos excluídos no servidor permanecem no cache do aparelho, pois a atualização deles apenas insere e altera.

## Testes

```sh
flutter test
```

A suíte contém apenas os testes essenciais. Eles rodam sem rede e cobrem a sessão, o repositório de pedidos, a sincronização com conflitos, as migrations do banco e os validadores de CNPJ e e-mail.
