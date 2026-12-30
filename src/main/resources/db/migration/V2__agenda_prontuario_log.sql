CREATE TABLE recorrencia
(
    id            uuid PRIMARY KEY  DEFAULT gen_random_uuid(),
    psicologa_id  uuid     NOT NULL,
    paciente_id   uuid     NOT NULL,
    dia_semana    smallint NOT NULL CHECK (dia_semana BETWEEN 1 AND 7), -- 1 = segunda
    hora          time     NOT NULL,
    duracao_min   int      NOT NULL DEFAULT 50 CHECK (duracao_min > 0),
    intervalo_sem int      NOT NULL DEFAULT 1 CHECK (intervalo_sem > 0),
    inicio        date     NOT NULL,
    fim           date CHECK (fim >= inicio),
    FOREIGN KEY (paciente_id, psicologa_id) REFERENCES paciente (id, psicologa_id),
    UNIQUE (id, paciente_id, psicologa_id)
);

CREATE TABLE sessao
(
    id             uuid PRIMARY KEY        DEFAULT gen_random_uuid(),
    psicologa_id   uuid           NOT NULL,
    paciente_id    uuid           NOT NULL,
    recorrencia_id uuid,
    inicio         timestamptz    NOT NULL,
    duracao_min    int            NOT NULL DEFAULT 50 CHECK (duracao_min > 0),
    valor          numeric(10, 2) NOT NULL CHECK (valor >= 0),
    status         text           NOT NULL DEFAULT 'AGENDADA'
        CHECK (status IN ('AGENDADA', 'REALIZADA', 'FALTA', 'CANCELADA')),
    cobrar         boolean        NOT NULL DEFAULT true,
    pago_em        date,
    FOREIGN KEY (paciente_id, psicologa_id) REFERENCES paciente (id, psicologa_id),
    FOREIGN KEY (recorrencia_id, paciente_id, psicologa_id)
        REFERENCES recorrencia (id, paciente_id, psicologa_id),
    UNIQUE (id, paciente_id, psicologa_id)
);

CREATE TABLE prontuario
(
    id           uuid PRIMARY KEY     DEFAULT gen_random_uuid(),
    psicologa_id uuid        NOT NULL,
    paciente_id  uuid        NOT NULL,
    sessao_id    uuid,
    conteudo     bytea       NOT NULL, -- criptografado pela aplicação
    criado_em    timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (paciente_id, psicologa_id) REFERENCES paciente (id, psicologa_id),
    FOREIGN KEY (sessao_id, paciente_id, psicologa_id)
        REFERENCES sessao (id, paciente_id, psicologa_id)
);

CREATE TABLE registro_restrito
(
    id           uuid PRIMARY KEY     DEFAULT gen_random_uuid(),
    psicologa_id uuid        NOT NULL,
    paciente_id  uuid        NOT NULL,
    sessao_id    uuid,
    conteudo     bytea       NOT NULL,
    criado_em    timestamptz NOT NULL DEFAULT now(),
    FOREIGN KEY (paciente_id, psicologa_id) REFERENCES paciente (id, psicologa_id),
    FOREIGN KEY (sessao_id, paciente_id, psicologa_id)
        REFERENCES sessao (id, paciente_id, psicologa_id)
);

CREATE TABLE log_acesso
(
    id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    psicologa_id uuid        NOT NULL REFERENCES psicologa,
    acao         text        NOT NULL,
    recurso      text        NOT NULL,
    recurso_id   uuid,
    em           timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX ix_sessao_agenda ON sessao (psicologa_id, inicio);
CREATE INDEX ix_sessao_pagamento ON sessao (psicologa_id, pago_em);
CREATE INDEX ix_prontuario_paciente ON prontuario (paciente_id, criado_em);
CREATE INDEX ix_restrito_paciente ON registro_restrito (paciente_id, criado_em);