package com.gustavosdaniel.agenda_psi;

import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.testcontainers.postgresql.PostgreSQLContainer;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;

/**
 * Teste de contexto: sobe a aplicação inteira contra um PostgreSQL
 * descartável (Testcontainers), sem depender do banco local.
 */
@SpringBootTest
@Testcontainers
class AgendaPsiApplicationTests {

    @Container
    @ServiceConnection
    static PostgreSQLContainer postgres = new PostgreSQLContainer("postgres:19");

    @Test
    void contextLoads() {
    }

}
