CREATE TABLE psicologa
(
    id          uuid PRIMARY KEY     DEFAULT gen_random_uuid(),
    keycloak_id uuid        NOT NULL UNIQUE,
    nome        text        NOT NULL,
    email       text        NOT NULL UNIQUE,
    crp         text,
    criado_em   timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE paciente
(
    id                          uuid PRIMARY KEY        DEFAULT gen_random_uuid(),
    psicologa_id                uuid           NOT NULL REFERENCES psicologa,
    nome                        text           NOT NULL,
    telefone                    text,
    data_nascimento             date,
    cpf                         varchar(11),
    contato_emergencia_nome     text,
    contato_emergencia_telefone text,
    responsavel_nome            text,
    responsavel_cpf             varchar(11),
    responsavel_telefone        text,
    valor_padrao                numeric(10, 2) NOT NULL CHECK (valor_padrao >= 0),
    tipo_valor                  text           NOT NULL CHECK (tipo_valor IN ('SOCIAL', 'INTEGRAL', 'OUTRO')),
    ativo                       boolean        NOT NULL DEFAULT true,
    criado_em                   timestamptz    NOT NULL DEFAULT now(),
    UNIQUE (id, psicologa_id)
);

CREATE INDEX ix_paciente_psicologa ON paciente (psicologa_id);