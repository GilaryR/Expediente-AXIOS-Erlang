-module(procesador_senales_tests).
-include_lib("eunit/include/eunit.hrl").

procesa_las_quince_senales_test() ->
    {ok, Resultados} = procesador_senales:procesar_archivo(),
    ?assertEqual(15, length(Resultados)).

conserva_datos_de_la_primera_senal_test() ->
    {ok, Resultados} = procesador_senales:procesar_archivo(),
    Primera = hd(Resultados),
    ?assertEqual(1, maps:get(dia, Primera)),
    ?assertEqual("kethari", maps:get(voz, Primera)),
    ?assertEqual("anir ombraesh salok", maps:get(transcripcion_original, Primera)),
    ?assertEqual("Nosotros enviamos mensajes.",
                 maps:get(salida_decodificador, Primera)),
    ?assertEqual("nosotros enviamos mensajes", maps:get(normalizada, Primera)).

convierte_numeros_y_crea_tokens_test() ->
    {ok, Resultados} = procesador_senales:procesar_archivo(),
    SenalQuince = lists:nth(5, Resultados),
    ?assertEqual("15 naves llegaron", maps:get(normalizada, SenalQuince)),
    ?assert(lists:member({numero, "15", 1}, maps:get(tokens, SenalQuince))).

analiza_verbo_irregular_vimos_test() ->
    {ok, Resultados} = procesador_senales:procesar_archivo(),
    SenalVimos = lists:nth(7, Resultados),
    Detalles = maps:get(detalle_tokens, SenalVimos),
    Vimos = [D || D <- Detalles, maps:get(lexema, D) =:= "vimos"],
    ?assertEqual(1, length(Vimos)),
    [Detalle] = Vimos,
    ?assertEqual({verbo_reconocido,
                  #{raiz => "ver", persona => primera,
                    numero => plural, tiempo => pasado}},
                 maps:get(morfologia, Detalle)).

procesa_archivo_indicado_test() ->
    {ok, Resultados} = procesador_senales:procesar_archivo(
                         "data/senales_semana1.txt"),
    ?assertEqual(15, length(Resultados)).
