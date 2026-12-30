package com.gustavosdaniel.agenda_psi.shared;

/**
 * Lançada quando um recurso não existe ou pertence a outra conta.
 * A regra do projeto é responder 404 nesses casos (nunca 403),
 * para não revelar que o recurso existe.
 */
public class RecursoNaoEncontradoException extends RuntimeException {

    public RecursoNaoEncontradoException(String mensagem) {
        super(mensagem);
    }
}
