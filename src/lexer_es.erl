-module(lexer_es).
-export([analizar/1, transicion/2, clase/1]).

%% Analizador léxico del español: autómata finito determinista (AFD)
%% escrito a mano. No se usa leex ni ningún generador.
%%
%% Estados:   inicio, palabra, numero
%% Clases de carácter: letra, digito, espacio, signo, otro
%%
%% Tabla de transiciones (ver docs/AUTOMATA.md):
%%
%%   estado \ clase | letra    | digito   | espacio | signo        | otro
%%   ---------------+----------+----------+---------+--------------+--------------
%%   inicio         | palabra  | numero   | inicio  | emite signo  | emite desconocido
%%   palabra        | palabra  | numero*  | inicio* | emite signo* | emite desconocido*
%%   numero         | palabra* | numero   | inicio* | emite signo* | emite desconocido*
%%
%%   (*) antes de cambiar, se cierra el token que se estaba leyendo.
%%
%% Cada token es {Tipo, Lexema, Posicion}. Las posiciones empiezan en 1
%% y cuentan caracteres Unicode.

analizar(Texto) when is_list(Texto) ->
    afd(Texto, inicio, 1, [], 0, []).

%% afd(Entrada, Estado, Posicion, LexemaAlReves, InicioDelLexema, Tokens)
afd([], Estado, _Pos, Lexema, Inicio, Tokens) ->
    {ok, lists:reverse(cerrar(Estado, Lexema, Inicio, Tokens))};
afd([C | Resto], Estado, Pos, Lexema, Inicio, Tokens) ->
    case transicion(Estado, clase(C)) of
        {seguir, Estado} ->
            %% El carácter pertenece al mismo token.
            afd(Resto, Estado, Pos + 1, [C | Lexema], Inicio, Tokens);
        {nuevo, Nuevo} ->
            %% Empieza un token nuevo (palabra o número).
            Tokens2 = cerrar(Estado, Lexema, Inicio, Tokens),
            afd(Resto, Nuevo, Pos + 1, [C], Pos, Tokens2);
        {emitir, Tipo} ->
            %% Signo o carácter desconocido: token de un solo carácter.
            Tokens2 = cerrar(Estado, Lexema, Inicio, Tokens),
            afd(Resto, inicio, Pos + 1, [], 0, [{Tipo, [C], Pos} | Tokens2]);
        saltar ->
            %% Espacio: no produce token.
            Tokens2 = cerrar(Estado, Lexema, Inicio, Tokens),
            afd(Resto, inicio, Pos + 1, [], 0, Tokens2)
    end.

%% Función de transición del autómata.
transicion(_, espacio) -> saltar;
transicion(_, signo) -> {emitir, signo};
transicion(_, otro) -> {emitir, desconocido};
transicion(palabra, letra) -> {seguir, palabra};
transicion(numero, digito) -> {seguir, numero};
transicion(_, letra) -> {nuevo, palabra};
transicion(_, digito) -> {nuevo, numero}.

%% Al salir de un estado de aceptación se guarda el token leído.
cerrar(inicio, _Lexema, _Inicio, Tokens) -> Tokens;
cerrar(Estado, Lexema, Inicio, Tokens) ->
    [{Estado, lists:reverse(Lexema), Inicio} | Tokens].

%% Clase de cada carácter.
clase(C) when C =:= $ ; C =:= $\t; C =:= $\n; C =:= $\r -> espacio;
clase(C) when C >= $0, C =< $9 -> digito;
clase(C) when C =:= $?; C =:= $!; C =:= $.; C =:= $,;
              C =:= $;; C =:= $:; C =:= $¿; C =:= $¡ -> signo;
clase(C) ->
    case es_letra(C) of
        true -> letra;
        false -> otro
    end.

%% Letras del español, incluidas vocales con tilde, ü y ñ.
es_letra(C) ->
    (C >= $a andalso C =< $z) orelse
    (C >= $A andalso C =< $Z) orelse
    lists:member(C, [$á,$é,$í,$ó,$ú,$ü,$ñ,$Á,$É,$Í,$Ó,$Ú,$Ü,$Ñ]).
