%% Declaración del módulo de pruebas unitarias para el analizador léxico 'lexer_es'
-module(lexer_tests).

%% Inclusión de la librería estándar de pruebas EUnit de Erlang (provee macros como ?assertEqual)
-include_lib("eunit/include/eunit.hrl").

%% -------------------------------------------------------------------
%% Pruebas básicas de tokenización y cálculo de posiciones (índices base 1)
%% -------------------------------------------------------------------

%% Verifica que se extraigan múltiples palabras y sus posiciones exactas de inicio ignorando espacios
palabras_y_posiciones_test() ->
    {ok, Tokens} = lexer_es:analizar("cuando llegan"),
    ?assertEqual([{palabra, "cuando", 1}, {palabra, "llegan", 8}], Tokens).

%% Verifica que el analizador reconozca secuencias numéricas como tokens de tipo 'numero'
numero_test() ->
    {ok, Tokens} = lexer_es:analizar("15 naves"),
    ?assertEqual({numero, "15", 1}, hd(Tokens)).

%% Verifica el reconocimiento de signos de puntuación al final de una palabra y su posición
signo_test() ->
    {ok, Tokens} = lexer_es:analizar("llegan?"),
    ?assertEqual({signo, "?", 7}, lists:last(Tokens)).

%% -------------------------------------------------------------------
%% Pruebas de soporte para caracteres específicos del idioma español
%% -------------------------------------------------------------------

%% Verifica que la letra 'ñ' sea aceptada como parte válida de un token 'palabra'
letra_enie_test() ->
    {ok, Tokens} = lexer_es:analizar("año"),
    ?assertEqual([{palabra, "año", 1}], Tokens).

%% Verifica que las vocales con tilde (acentos gráficos) se reconozcan dentro de una palabra
vocal_acentuada_test() ->
    {ok, Tokens} = lexer_es:analizar("está"),
    ?assertEqual([{palabra, "está", 1}], Tokens).

%% Verifica el reconocimiento de signos de apertura propios del español (como '¿') al inicio de la cadena
signo_inicial_test() ->
    {ok, Tokens} = lexer_es:analizar("¿cuando?"),
    ?assertEqual({signo, "¿", 1}, hd(Tokens)).

%% -------------------------------------------------------------------
%% Pruebas de caracteres no reconocidos y continuidad de índices
%% -------------------------------------------------------------------

%% Verifica que caracteres fuera de la gramática definida (como '@') se clasifiquen como 'desconocido'
desconocido_test() ->
    {ok, Tokens} = lexer_es:analizar("nave@"),
    ?assertEqual({desconocido, "@", 5}, lists:last(Tokens)).

%% Verifica que el contador de posición avance correctamente después de procesar un número y un espacio
posicion_despues_de_numero_test() ->
    {ok, Tokens} = lexer_es:analizar("12 naves"),
    ?assertEqual({palabra, "naves", 4}, lists:last(Tokens)).