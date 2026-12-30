# agenda-psi: documentação de produto e técnica

**Base analisada:** `pom.xml` (Spring Boot 4.2.1, Java 21, Web MVC, Data JPA, Security, OAuth2 Resource Server, Validation, Flyway, PostgreSQL) e as decisões já tomadas sobre banco, Keycloak e app. O código-fonte e o `application.yaml` do repositório não foram inspecionados.

## 0. Premissas (confirmar)

| # | Premissa |
|---|---|
| P1 | Público inicial: psicóloga autônoma. O banco já isola dados por profissional (multi-tenant por `psicologa_id`). Clínicas ficam para o futuro. |
| P2 | Sem pagamento integrado: o sistema só registra o que foi recebido. |
| P3 | Só a psicóloga usa o app. Paciente não tem login. |
| P4 | Prontuário entra na V2 e IA na V3. |
| P5 | Fuso único: `America/Sao_Paulo`. |
| P6 | Antecedência para cancelar ou reagendar sem cobrança: 24 h (configurável). |

## 1. Visão geral

**Problema:** agenda, valores diferentes por paciente, recebimentos e registros ficam espalhados.
**Público:** psicólogas autônomas, com app Android.
**Objetivos:** ver o dia rapidamente, remarcar arrastando, saber quanto foi previsto e recebido, ser lembrada 15 min antes e guardar registros com segurança.

| Versão | Escopo |
|---|---|
| V1 (MVP) | Login, pacientes, agenda, recorrência, bloqueios, pagamentos, dashboard, lembretes |
| V2 | Prontuário, registro restrito, auditoria de acesso |
| V3 | Assistente de agenda e financeiro, rascunho de evolução |
| Futuro | WhatsApp, e-mail, Google Calendar, lista de espera, clínicas, iOS |

### Glossário
| Termo | Significado |
|---|---|
| Profissional | A psicóloga dona da conta |
| Paciente | Pessoa atendida, com valor padrão próprio |
| Sessão | Um atendimento em data e hora |
| Recorrência | Regra de repetição semanal ou quinzenal |
| Disponibilidade | Horários em que a profissional atende |
| Bloqueio | Período sem atendimento (férias, feriado) |
| Cancelamento | Sessão desmarcada |
| Falta (no-show) | Paciente não compareceu |
| Lista de espera | Pacientes aguardando horário (futuro) |
| Previsto / Recebido | Valor cobrável / valor com data de pagamento |

## 2. Arquitetura

**Monólito modular em camadas.** Uma equipe pequena e um único banco não justificam microsserviços. Módulos por domínio mantêm o código organizado sem o custo de operar vários serviços. Clean Architecture completa adicionaria muitas abstrações para este tamanho.

```mermaid
flowchart LR
  A[App Android / Expo] -->|HTTPS| N[Nginx]
  A -->|OIDC + PKCE| N
  N --> K[Keycloak]
  N --> API[API Spring Boot]
  API -->|valida JWT| K
  API --> DB[(PostgreSQL)]
  API -.V3.-> IA[API de IA]
  API -.futuro.-> EXT[WhatsApp / E-mail / Calendar]
```

### Pacotes
```
com.gustavosdaniel.agenda_psi
├── config/        # segurança, CORS, relógio
├── shared/        # erros, criptografia, usuário autenticado
├── psicologa/
├── paciente/
├── agenda/        # sessão, recorrência, disponibilidade, bloqueio
├── financeiro/
├── prontuario/    # V2
├── auditoria/
└── ia/            # V3
```
Cada módulo: `Controller`, `Service`, `Repository`, entidade e `dto/`. Um módulo acessa outro pelo service, nunca pelo repository.

### Segurança
- **Autenticação:** Keycloak (realm `agenda`, client público `agenda-app`, Authorization Code + PKCE S256). Segundo fator obrigatório antes de dados reais.
- **Autorização:** role `PSICOLOGA` (e `ADMIN` para operação, sem acesso a prontuário). Toda consulta filtra por `psicologa_id`, obtido do `sub` do token.
- **LGPD:** dado de saúde é sensível. Coletar o mínimo, TLS em tudo, conteúdo clínico criptografado com AES-GCM (IV aleatório por registro), chave fora do banco e do Git. Definir base legal, política de privacidade e contrato de tratamento com apoio jurídico.

### Erros, logs e versão
- `@RestControllerAdvice` retornando `ProblemDetail` (RFC 9457).
- Logs estruturados com id de correlação, sem nome, CPF, telefone ou conteúdo clínico.
- Actuator e Micrometer (dependência a adicionar); Prometheus e Grafana depois.
- Prefixo `/api/v1`. Mudança incompatível cria `/api/v2`.

## 3. Banco de dados

```mermaid
erDiagram
  PSICOLOGA ||--o{ PACIENTE : atende
  PACIENTE ||--o{ RECORRENCIA : tem
  PACIENTE ||--o{ SESSAO : faz
  RECORRENCIA |o--o{ SESSAO : gera
  PACIENTE ||--o{ PRONTUARIO : possui
  PACIENTE ||--o{ REGISTRO_RESTRITO : possui
  SESSAO |o--o{ PRONTUARIO : referencia
  SESSAO |o--o{ REGISTRO_RESTRITO : referencia
  PSICOLOGA ||--o{ DISPONIBILIDADE : define
  PSICOLOGA ||--o{ BLOQUEIO : define
  PSICOLOGA ||--o{ LOG_ACESSO : registra
```
Não há relação N:N nem 1:1 na V1.

`PK` = chave primária, `NN` = NOT NULL. Ids são `uuid default gen_random_uuid()`, salvo indicação.

| Tabela | Colunas e constraints | Índices |
|---|---|---|
| `psicologa` | `id` PK; `keycloak_id uuid` NN UNIQUE; `nome text` NN; `email text` NN UNIQUE; `crp text`; `criado_em timestamptz` NN | os das constraints |
| `paciente` | `id` PK; `psicologa_id` NN FK; `nome text` NN; `telefone text`; `data_nascimento date`; `cpf varchar(11)`; `contato_emergencia_nome/telefone text`; `responsavel_nome/telefone text`; `responsavel_cpf varchar(11)`; `valor_padrao numeric(10,2)` NN CHECK >= 0; `tipo_valor text` NN CHECK SOCIAL, INTEGRAL, OUTRO; `ativo boolean` NN; `criado_em` NN; UNIQUE (`id`,`psicologa_id`) | `psicologa_id` |
| `recorrencia` | `id` PK; `psicologa_id`, `paciente_id` NN FK composta; `dia_semana smallint` NN CHECK 1-7; `hora time` NN; `duracao_min int` NN CHECK > 0; `intervalo_sem int` NN CHECK > 0; `inicio date` NN; `fim date` CHECK >= inicio; UNIQUE (`id`,`paciente_id`,`psicologa_id`) | da constraint |
| `sessao` | `id` PK; `psicologa_id`, `paciente_id` NN FK composta; `recorrencia_id` FK composta; `inicio timestamptz` NN; `duracao_min int` NN; `fim timestamptz` NN CHECK > inicio (V3); `valor numeric(10,2)` NN CHECK >= 0; `status text` NN CHECK; `cobrar boolean` NN; `pago_em date` | (`psicologa_id`,`inicio`), (`psicologa_id`,`pago_em`), exclusão de conflito |
| `prontuario` | `id` PK; `psicologa_id`, `paciente_id` NN FK composta; `sessao_id` FK composta; `conteudo bytea` NN; `criado_em` NN | (`paciente_id`,`criado_em`) |
| `registro_restrito` | mesmas colunas e regras de `prontuario` | (`paciente_id`,`criado_em`) |
| `log_acesso` | `id bigint identity` PK; `psicologa_id` NN FK; `acao`, `recurso text` NN; `recurso_id uuid`; `em timestamptz` NN | adicionar (`psicologa_id`,`em`) |
| `disponibilidade` | `id` PK; `psicologa_id` NN FK; `dia_semana smallint` NN CHECK 1-7; `hora_inicio`, `hora_fim time` NN CHECK fim > início | (`psicologa_id`,`dia_semana`) |
| `bloqueio` | `id` PK; `psicologa_id` NN FK; `inicio`, `fim timestamptz` NN CHECK fim > inicio; `motivo text` | (`psicologa_id`,`inicio`) |

**Exclusão:** nada de `DELETE` em paciente ou sessão. Paciente usa `ativo = false` e sessão usa `CANCELADA`. Prontuário é guardado por no mínimo 5 anos (confirmar no CRP se o caso exige mais). As FKs não usam cascade.

### Migrations (Flyway)
- `V1`: psicologa, paciente.
- `V2`: recorrencia, sessao, prontuario, registro_restrito, log_acesso.
- `V3`: ajustes abaixo, mais `disponibilidade`, `bloqueio` e o índice de `log_acesso`.

```sql
CREATE EXTENSION IF NOT EXISTS btree_gist;

ALTER TABLE sessao ADD COLUMN fim timestamptz;
UPDATE sessao SET fim = inicio + make_interval(mins => duracao_min);
ALTER TABLE sessao
  ALTER COLUMN fim SET NOT NULL,
  ADD CHECK (fim > inicio),
  DROP CONSTRAINT sessao_status_check,
  ADD CONSTRAINT sessao_status_check
    CHECK (status IN ('AGENDADA','CONFIRMADA','REALIZADA','CANCELADA','FALTA')),
  ADD CONSTRAINT sessao_sem_conflito
    EXCLUDE USING gist (psicologa_id WITH =, tstzrange(inicio, fim) WITH &&)
    WHERE (status <> 'CANCELADA');
```
Migration aplicada não é editada.

## 4. Regras de negócio

| RN | Regra e casos de borda |
|---|---|
| RN01 | Sem conflito de horário entre sessões não canceladas. Uma pode começar quando a outra termina. O banco garante mesmo com requisições simultâneas; a API responde 409. |
| RN02 | Instantes em `timestamptz`; dia e mês calculados em `America/Sao_Paulo`. |
| RN03 | Não se agenda no passado, exceto em lançamento retroativo confirmado pela profissional. Antecedência mínima para agendar: 0 (configurável). |
| RN04 | Cancelar ou reagendar com menos de 24 h gera aviso; a profissional decide se cobra. |
| RN05 | Cancelamento nasce com `cobrar = false`; falta e realizada, com `true`. Pode ser alterado. |
| RN06 | Recorrência semanal (`intervalo_sem = 1`) ou quinzenal (2). Sessões geradas com 12 semanas de antecedência, sem duplicar. |
| RN07 | Ao mover sessão recorrente: "só esta" ou "esta e as próximas". A segunda encerra a regra antiga e cria outra. Sessões passadas não mudam. Uma ocorrência movida ou cancelada não é recriada. |
| RN08 | Ocorrência em bloqueio ou com conflito não é criada e é listada para a profissional resolver. |
| RN09 | Criar bloqueio sobre sessões existentes exige resolvê-las antes. |
| RN10 | Fora da disponibilidade: permitido com confirmação (encaixe). |
| RN11 | Status: AGENDADA → CONFIRMADA, REALIZADA, FALTA ou CANCELADA; CONFIRMADA → REALIZADA, FALTA ou CANCELADA. REALIZADA e FALTA só após o início. Correção manual é auditada. |
| RN12 | O valor é copiado do paciente ao criar a sessão. Reajuste não altera sessões existentes; a profissional pode atualizar as futuras. |
| RN13 | Previsto: soma de sessões com `cobrar = true` por data da sessão. Recebido: soma com `pago_em` por data de pagamento. |
| RN14 | Comparação mensal usa o mesmo intervalo de dias. Se o mês anterior for mais curto, vai até o seu último dia. Base zero não mostra percentual. |
| RN15 | Desativar paciente encerra recorrências e pede confirmação para cancelar sessões futuras. |
| RN16 | Menor de idade exige responsável. |
| RN17 | Registro restrito nunca entra em cópia do prontuário nem vai para a IA. |
| RN18 | IA só altera a agenda após confirmação. Rascunho de evolução só é salvo após revisão, com consentimento do paciente. |

## 5. Requisitos funcionais

| RF | Módulo e requisito | Critério de aceite |
|---|---|---|
| RF01 | Auth: entrar e sair | Sem token válido, 401 |
| RF02 | Auth: perfil no primeiro acesso | Criado uma única vez por `sub` |
| RF03 | Pacientes: cadastrar e editar | Nome e valor obrigatórios |
| RF04 | Pacientes: listar, buscar, desativar | Só os próprios; histórico preservado |
| RF05 | Agenda: disponibilidade e bloqueios | RN09 e RN10 atendidas |
| RF06 | Sessões: criar avulsa ou recorrente | RN01, RN06 e RN12 atendidas |
| RF07 | Sessões: visões dia, semana, mês | Mostram paciente, horário, valor e status |
| RF08 | Sessões: arrastar para remarcar | Em conflito, o bloco volta e mostra o motivo |
| RF09 | Sessões: mudar status | Segue RN11 |
| RF10 | Notificações: lembrete 15 min antes | Reagendado ou removido quando a sessão muda; texto sem nome completo |
| RF11 | Financeiro: registrar ou desfazer pagamento | Dashboard reflete a mudança |
| RF12 | Financeiro: dashboard e filtro por período | Previsto, recebido, por paciente e comparação (RN13, RN14) |
| RF13 | Prontuário (V2): registrar e consultar | Criptografado e auditado |
| RF14 | Prontuário (V2): exportar para o paciente | Sem registro restrito |
| RF15 | IA (V3): consultar e remarcar por texto | Alteração pede confirmação |
| RF16 | IA (V3): rascunho de evolução | Editável, não salvo automaticamente |

## 6. Requisitos não funcionais

| RNF | Requisito |
|---|---|
| RNF01 | TLS, segundo fator e conteúdo clínico criptografado |
| RNF02 | Isolamento entre contas coberto por teste em todo endpoint |
| RNF03 | Auditoria de leitura e escrita de dados clínicos |
| RNF04 | p95 abaixo de 500 ms na agenda e no dashboard, com uso esperado |
| RNF05 | Disponibilidade alvo de 99% ao mês |
| RNF06 | Backup diário, criptografado, fora do servidor; restauração testada todo mês |
| RNF07 | API sem estado, permitindo mais de uma instância |
| RNF08 | OpenAPI publicado, datas em ISO 8601, listas paginadas |
| RNF09 | Módulos separados e revisão por pull request |
| RNF10 | Testes unitários das regras e de integração com Testcontainers; meta de 80% nos services |

## 7. API (`/api/v1`)

Todas as rotas exigem JWT com role `PSICOLOGA`. Erros comuns: 400, 401, 403, 404. Recurso de outra conta responde 404.

| Método | Rota | Descrição | Respostas |
|---|---|---|---|
| GET, PUT | `/me` | Perfil | 200 |
| GET, POST | `/pacientes` | Listar e criar | 200, 201 |
| GET, PUT | `/pacientes/{id}` | Ver e editar | 200 |
| PATCH | `/pacientes/{id}/desativar` | Desativar | 204 |
| GET, POST | `/disponibilidades`, `/bloqueios` | Configurar agenda | 200, 201, 409 |
| DELETE | `/disponibilidades/{id}`, `/bloqueios/{id}` | Remover | 204 |
| GET | `/sessoes?de=&ate=` | Agenda | 200 |
| POST | `/sessoes` | Criar | 201, 409 |
| POST | `/recorrencias` | Criar série | 201, 409 |
| PATCH | `/sessoes/{id}/horario` | Remarcar, com `escopo` | 200, 409 |
| PATCH | `/sessoes/{id}/status` | Status e cobrança | 200, 422 |
| PUT, DELETE | `/sessoes/{id}/pagamento` | Registrar ou desfazer | 200, 204 |
| GET | `/financeiro/resumo?de=&ate=` | Dashboard | 200 |
| GET, POST | `/pacientes/{id}/prontuario` | V2 | 200, 201 |
| GET, POST | `/pacientes/{id}/registros-restritos` | V2 | 200, 201 |
| POST | `/ia/assistente`, `/ia/rascunhos` | V3 | 200, 429 |

## 8. Roadmap

Commits semânticos, uma branch por entrega e merge via pull request.

### Fase 0: Fundação
- **Objetivo:** ambiente reproduzível, base de tudo.
- **Dependências:** nenhuma.
- **Passos:** Docker Compose (PostgreSQL, Keycloak), `application.yaml` com variáveis de ambiente, V1 e V2, `ProblemDetail`, Testcontainers.
- **Git:** `feature/setup`; `chore: configura docker e flyway`.
- **Pronto:** aplicação sobe do zero e o teste de contexto passa.

### Fase 1: Autenticação e usuários
- **Objetivo:** identificar a dona de cada dado antes de criar dados.
- **Dependências:** Fase 0.
- **Passos:** realm e client; `SecurityConfig` com conversão de roles; `Psicologa`, `PsicologaService`, `/me`; DTOs de perfil.
- **Git:** `feature/auth`; `feat: autentica com keycloak`.
- **Pronto:** 401 sem token, 403 sem role, perfil criado uma vez.

### Fase 2: Pacientes e disponibilidade
- **Objetivo:** cadastros que a agenda usa.
- **Dependências:** Fase 1.
- **Passos:** V3; entidades `Paciente`, `Disponibilidade`, `Bloqueio`; DTOs de criação e resposta; services e controllers; testes de validação e isolamento.
- **Git:** `feature/pacientes`, `feature/disponibilidade`; `feat: adiciona cadastro de paciente`.
- **Pronto:** RF03 a RF05 testados.

### Fase 3: Agendamentos
- **Objetivo:** o núcleo do produto.
- **Dependências:** Fase 2.
- **Passos:** `Sessao`, `Recorrencia`; DTOs de criação, remarcação e status; `AgendaService`, gerador de recorrência com `Clock` injetado; controllers; app com calendário.
- **Git:** `feature/agenda`, `feature/recorrencia`; `feat: impede conflito de horario`.
- **Pronto:** testes de RN01, RN06 a RN11, incluindo duas requisições simultâneas.

### Fase 4: Notificações
- **Objetivo:** lembrar os atendimentos; depende de horários estáveis.
- **Dependências:** Fase 3.
- **Passos:** `expo-notifications`; sincronizar e reagendar no app. Sem migration.
- **Git:** `feature/lembretes`; `feat: agenda lembrete local`.
- **Pronto:** lembrete testado em celular real, com app fechado.

### Fase 5: Financeiro
- **Objetivo:** pagamentos e dashboard sobre as sessões.
- **Dependências:** Fase 3.
- **Passos:** DTOs `PagamentoRequest` e `ResumoFinanceiro`; `FinanceiroService`; consultas agregadas; telas.
- **Git:** `feature/financeiro`; `feat: adiciona resumo mensal`.
- **Pronto:** RN13 e RN14 testadas em virada de mês e ano.

### Fase 6: Qualidade e deploy
- **Objetivo:** colocar a V1 em uso com segurança.
- **Dependências:** Fases 0 a 5.
- **Passos:** Dockerfile, Nginx com TLS, CI no GitHub Actions, Keycloak em modo de produção, backup e restauração, APK assinado.
- **Git:** `feature/deploy`; `ci: executa testes no pull request`.
- **Pronto:** restauração testada e uso com dados fictícios aprovado pela psicóloga.

### Fase 7: Prontuário (V2)
- **Objetivo:** registro clínico.
- **Dependências:** Fase 6 e revisão de segurança.
- **Passos:** entidades `Prontuario`, `RegistroRestrito`, `LogAcesso`; `CriptografiaService`; DTOs, services, controllers e exportação.
- **Git:** `feature/prontuario`; `feat: criptografa evolucao`.
- **Pronto:** banco não mostra texto legível, acessos auditados e RN17 testada.

### Fase 8: IA (V3)
- **Objetivo:** reduzir trabalho manual.
- **Dependências:** Fase 7, contrato com o provedor e consentimento.
- **Passos:** Spring AI (verificar compatibilidade com Spring Boot 4.2), ferramentas que chamam os services, limite de uso, confirmação no app.
- **Git:** `feature/assistente-ia`; `feat: consulta agenda por texto`.
- **Pronto:** RN18 testada e nenhuma ferramenta acessa outra conta.
