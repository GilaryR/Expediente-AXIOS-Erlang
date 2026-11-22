-module(semana2_tests).
-include_lib("eunit/include/eunit.hrl").

carga_archivo_semana2_test() ->
    {ok, Senales} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    ?assertEqual(6, length(Senales)),
    ?assertEqual([8,8,9,9,10,10], [maps:get(dia, S) || S <- Senales]),
    {ok, [{significado_vigente, "kethari", "teka", "territorio reclamado", _}]} =
        axi_db:buscar_palabra("tierra"),
    {error, {significado_kethari_actualizado, "tierra", "territorio reclamado"}} =
        axi_lexico:buscar_es("tierra").

vocabulario_de_senales_semana2_test() ->
    {ok, Senales} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    Desconocidas = [maps:get(lexema, D) || S <- Senales,
                    D <- maps:get(detalle_tokens, S),
                    case maps:get(correccion, D) of
                        {desconocida, _} -> true;
                        _ -> false
                    end],
    ?assertEqual([], Desconocidas).

importacion_idempotente_test() ->
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    {ok, Antes} = axi_db:historial(),
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    {ok, Despues} = axi_db:historial(),
    ?assertEqual(length(Antes), length(Despues)).

traduccion_afirmativa_valida_test() ->
    {ok, R} = traductor:traducir("Nosotros queremos paz."),
    ?assertEqual(aprobada, maps:get(estado, R)),
    ?assertEqual({ok, "anul parn thal", valida},
                 maps:get(kethari, maps:get(traducciones, R))),
    ?assertEqual({ok, "lom tho ʔenka ilu", valida},
                 maps:get(ozh, maps:get(traducciones, R))).

pregunta_interrogativa_valida_test() ->
    {ok, R} = traductor:traducir("¿A quién escuchan ustedes?"),
    ?assertEqual(aprobada, maps:get(estado, R)),
    ?assertEqual({ok, "sem ulesh rhu ka", valida},
                 maps:get(kethari, maps:get(traducciones, R))),
    ?assertEqual({ok, "ʔanem tho shavi wis", valida},
                 maps:get(ozh, maps:get(traducciones, R))).

numero_y_pasado_valido_test() ->
    {ok, R} = traductor:traducir("Nosotros vimos veintiséis estrellas."),
    ?assertEqual(aprobada, maps:get(estado, R)),
    ?assertEqual({ok, "anir ra-ti-vo sorinesh korok", valida},
                 maps:get(kethari, maps:get(traducciones, R))),
    ?assertEqual({ok, "ʔoka ʔim tho ʔenka dav-sab ral", valida},
                 maps:get(ozh, maps:get(traducciones, R))).

pregunta_si_no_valida_test() ->
    {ok, R} = traductor:traducir("¿Es él una criatura?"),
    ?assertEqual(aprobada, maps:get(estado, R)),
    ?assertEqual({ok, "ir yorr mi ka", valida},
                 maps:get(kethari, maps:get(traducciones, R))),
    ?assertEqual({ok, "ʔaha tho oru fen", valida},
                 maps:get(ozh, maps:get(traducciones, R))).

ir_a_futuro_valido_test() ->
    {ok, R} = traductor:traducir("Nosotros vamos a llegar."),
    ?assertEqual(aprobada, maps:get(estado, R)),
    ?assertEqual({ok, "anul vinime", valida},
                 maps:get(kethari, maps:get(traducciones, R))),
    ?assertEqual({ok, "venu sur tho ʔenka", valida},
                 maps:get(ozh, maps:get(traducciones, R))).

no_inventa_equivalencia_ausente_test() ->
    {ok, R} = traductor:traducir("Ellos no quieren territorios reclamados."),
    ?assertEqual(no_aprobada, maps:get(estado, R)),
    ?assertEqual({ok, "iresh tekaesh nuthal", valida},
                 maps:get(kethari, maps:get(traducciones, R))),
    ?assertMatch({error, {sin_equivalencia_ozh, _}},
                 maps:get(ozh, maps:get(traducciones, R))).

quien_y_que_sin_signos_test() ->
    {ok, Que} = traductor:traducir("Que quieren ellos"),
    ?assertEqual(aprobada, maps:get(estado, Que)),
    ?assertEqual({ok, "kel iresh thal ka", valida},
                 maps:get(kethari, maps:get(traducciones, Que))),
    {ok, Quien} = traductor:traducir("Quien llego"),
    ?assertEqual(aprobada, maps:get(estado, Quien)),
    ?assertEqual({ok, "sem vinok ka", valida},
                 maps:get(kethari, maps:get(traducciones, Quien))).

cuando_y_cuantos_sin_tildes_test() ->
    {ok, Cuando} = traductor:traducir("Cuando llegan"),
    ?assertEqual(aprobada, maps:get(estado, Cuando)),
    ?assertEqual({ok, "kom iresh vin ka", valida},
                 maps:get(kethari, maps:get(traducciones, Cuando))),
    {ok, Cuantos} = traductor:traducir("Cuantos ciclos esperan ustedes"),
    ?assertEqual(aprobada, maps:get(estado, Cuantos)),
    ?assertEqual({ok, "kai ulesh lunesh tep ka", valida},
                 maps:get(kethari, maps:get(traducciones, Cuantos))).

posesivo_y_sujeto_nominal_test() ->
    {ok, R} = traductor:traducir("¿Dónde está tu planeta?"),
    ?assertEqual(aprobada, maps:get(estado, R)),
    ?assertEqual({ok, "dor ul vael mi ka", valida},
                 maps:get(kethari, maps:get(traducciones, R))),
    ?assertEqual({ok, "ʔaha tho thüm sha wor", valida},
                 maps:get(ozh, maps:get(traducciones, R))).

sujeto_nominal_plural_con_numero_test() ->
    {ok, R} = traductor:traducir("¿Cuándo llegan quince naves?"),
    ?assertEqual(aprobada, maps:get(estado, R)),
    ?assertEqual({ok, "kom ti-pai kumesh vin ka", valida},
                 maps:get(kethari, maps:get(traducciones, R))),
    ?assertEqual({ok, "ʔasur tho ois-ulo gor wem", valida},
                 maps:get(ozh, maps:get(traducciones, R))).

numero_espanol_con_tilde_directo_test() ->
    ?assertEqual("26", normalizador:convertir_numeros("veintiséis")).

verbo_futuro_con_tilde_test() ->
    ?assertEqual({ok, #{raiz => "venir", persona => tercera,
                        numero => plural, tiempo => futuro}},
                 morfologia:analizar("vendrán")).

buscar_lexema_alien_con_idioma_texto_test() ->
    ?assertEqual({ok, [#{es => "paz", kethari => "parn", ozh => "ilu",
                        categoria => "sustantivo"}]},
                 axi_lexico:buscar_alien("kethari", "parn")).

composicion_numerica_segun_tabla_test() ->
    ?assertEqual({ok, ["ti-pai"]}, axi_numeros:generar(kethari, 15)),
    ?assertEqual({ok, ["ra-sel"]}, axi_numeros:generar(kethari, 23)),
    ?assertEqual({ok, ["ra-ti-vo"]}, axi_numeros:generar(kethari, 26)).
