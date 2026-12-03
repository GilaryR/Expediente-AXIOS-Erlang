-module(morfologia_tests).
-include_lib("eunit/include/eunit.hrl").

presente_test() ->
    {ok, R} = morfologia:analizar("llegan"),
    ?assertEqual("llegar", maps:get(raiz, R)),
    ?assertEqual(presente, maps:get(tiempo, R)).

presente_primera_plural_test() ->
    {ok, R} = morfologia:analizar("hablamos"),
    ?assertEqual("hablar", maps:get(raiz, R)),
    ?assertEqual(primera, maps:get(persona, R)),
    ?assertEqual(plural, maps:get(numero, R)).

pasado_test() ->
    {ok, R} = morfologia:analizar("enviaron"),
    ?assertEqual(pasado, maps:get(tiempo, R)).

pasado_imperfecto_test() ->
    {ok, R} = morfologia:analizar("hablaban"),
    ?assertEqual(pasado, maps:get(tiempo, R)).

futuro_test() ->
    {ok, R} = morfologia:analizar("esperaremos"),
    ?assertEqual("esperar", maps:get(raiz, R)),
    ?assertEqual(futuro, maps:get(tiempo, R)).

futuro_irregular_test() ->
    {ok, R} = morfologia:analizar("vendran"),
    ?assertEqual("venir", maps:get(raiz, R)),
    ?assertEqual(futuro, maps:get(tiempo, R)).

futuro_ir_a_test() ->
    {ok, R} = morfologia:analizar_frase("vamos a esperar"),
    ?assertEqual("esperar", maps:get(raiz, R)),
    ?assertEqual(futuro, maps:get(tiempo, R)),
    ?assertEqual(primera, maps:get(persona, R)).

futuro_ir_a_tercera_test() ->
    {ok, R} = morfologia:analizar_frase("van a llegar"),
    ?assertEqual("llegar", maps:get(raiz, R)),
    ?assertEqual(tercera, maps:get(persona, R)).

verbo_no_reconocido_test() ->
    ?assertEqual({error,verbo_no_reconocido}, morfologia:analizar("xyzabc")).
