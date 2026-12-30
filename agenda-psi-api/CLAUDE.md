# CLAUDE.md

## Projeto
`agenda-psi`: agenda e controle financeiro para psicólogas (app Android + API).
Uso real, com dados de saúde. A referência de produto e regras é `docs/DOCUMENTACAO_COMPLETA.md`.

## Stack
- Java 21, Spring Boot 4.2.1, Maven
- Web MVC, Data JPA, Security (OAuth2 Resource Server), Validation, Flyway
- PostgreSQL, Keycloak, Docker Compose
- App (ainda não iniciado): Expo / React Native

## Como trabalhar comigo
- Responda em português.
- Vamos montando juntos: uma etapa pequena por vez.
- Antes de criar ou alterar arquivos, explique o plano e espere minha aprovação.
- Não gere várias fases ou módulos de uma vez.
- Ao terminar, diga como testar e o que não foi testado.
- Se a documentação e o código divergirem, me avise.

## Comandos
Ajuste os caminhos se a estrutura do repositório for diferente.
- Infra: `docker compose up -d`
- Rodar: `./mvnw spring-boot:run`
- Testes: `./mvnw test`

## Arquitetura
-  Pacote base: `com.gustavosdaniel.agenda_psi`.
- Módulos: `config`, `shared`, `psicologa`, `paciente`, `agenda`, `financeiro`, `prontuario`, `auditoria`, `ia`.
-  Controller, Service, Repository, entidade e `dto/`.
- A API não expõe entidades: use DTOs.

## Regras que não podem ser quebradas
- `psicologa_id` vem sempre do token (`sub`), nunca do corpo ou da URL.
- Recurso de outra conta responde 404.
- Nunca editar uma migration já aplicada: criar a próxima.
- `ddl-auto` fica em `validate`.
- Não apagar paciente nem sessão: desativar ou cancelar.
- O valor é copiado para a sessão na criação.
- Dinheiro em `BigDecimal`. Instantes em `timestamptz`; agrupamentos em `America/Sao_Paulo`.
- Prontuário criptografado; registro restrito nunca vai para exportação ou IA.
- Sem nome, CPF, telefone ou conteúdo clínico em logs.
- Sem senhas, chaves ou dados reais de pacientes no Git, nos testes ou nos prompts.

## Git
- Branches `feature/...`, commits semânticos.
- Não fazer commit ou push sem eu pedir.

## Testes
- Regras de negócio com teste unitário; banco com Testcontainers.
- Todo endpoint tem teste de isolamento entre contas.
