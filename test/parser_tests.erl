%% Pruebas del analizador sintáctico y de la representación intermedia.
-module(parser_tests).
-include_lib("eunit/include/eunit.hrl").

parser_test_() ->
    {setup, fun prueba_util:base_limpia/0, fun prueba_util:terminar/1,
     [fun pregunta_con_interrogativo/0,
      fun sujeto_omitido/0,
      fun futuro_con_ir_a/0,
      fun sujeto_despues_del_verbo/0,
      fun posesivo_y_plural/0,
      fun cuantos_pregunta_la_cantidad/0,
      fun quien_sujeto_y_a_quien_objeto/0,
      fun forma_ambigua_elige_por_sujeto/0,
      fun pregunta_sin_signos_por_inversion/0,
      fun palabra_que_no_encaja/0,
      fun ir_no_depende_de_la_lengua/0]}.

ir(Texto) ->
    {ok, IR} = parser_es:analizar(Texto),
    IR.

pregunta_con_interrogativo() ->
    IR = ir("¿Cuándo vendrán ustedes?"),
    ?assertEqual(pregunta, maps:get(tipo, IR)),
    ?assertEqual(#{concepto => "cuando", rol => adverbio}, maps:get(interrogativo, IR)),
    ?assertMatch(#{concepto := "venir", tiempo := futuro}, maps:get(verbo, IR)),
    ?assertMatch(#{clase := pronombre, concepto := "ustedes", explicito := true},
                 maps:get(sujeto, IR)).

sujeto_omitido() ->
    ?assertMatch(#{concepto := "nosotros", explicito := false}, maps:get(sujeto, ir("Queremos paz"))),
    ?assertMatch(#{concepto := "ustedes", explicito := false}, maps:get(sujeto, ir("¿Cuándo llegan?"))).

futuro_con_ir_a() ->
    IR = ir("Nosotros vamos a llegar"),
    ?assertMatch(#{concepto := "llegar", tiempo := futuro, persona := primera, numero := plural},
                 maps:get(verbo, IR)).

sujeto_despues_del_verbo() ->
    IR = ir("¿Dónde está tu planeta?"),
    ?assertMatch(#{clase := nominal, concepto := "planeta", poseedor := "tu"}, maps:get(sujeto, IR)),
    ?assertEqual(ninguno, maps:get(objeto, IR)).

posesivo_y_plural() ->
    IR = ir("Ellos visitaron nuestros mundos"),
    ?assertMatch(#{concepto := "mundo", plural := true, poseedor := "nosotros"}, maps:get(objeto, IR)),
    ?assertMatch(#{cantidad := 15, plural := true}, maps:get(sujeto, ir("Quince naves llegaron"))).

cuantos_pregunta_la_cantidad() ->
    IR = ir("¿Cuántos ciclos esperan ustedes?"),
    ?assertMatch(#{rol := cantidad}, maps:get(interrogativo, IR)),
    ?assertMatch(#{concepto := "ciclo", cantidad := interrogativa}, maps:get(objeto, IR)).

quien_sujeto_y_a_quien_objeto() ->
    ?assertMatch(#{rol := sujeto}, maps:get(interrogativo, ir("¿Quién envió el mensaje?"))),
    ?assertMatch(#{rol := objeto}, maps:get(interrogativo, ir("¿A quién escuchan ustedes?"))).

%% "llego" sin tilde puede ser "yo llego" o "él llegó".
forma_ambigua_elige_por_sujeto() ->
    ?assertMatch(#{tiempo := presente, persona := primera}, maps:get(verbo, ir("yo llego"))),
    ?assertMatch(#{tiempo := pasado, persona := tercera}, maps:get(verbo, ir("¿quién llegó?"))).

pregunta_sin_signos_por_inversion() ->
    ?assertEqual(pregunta, maps:get(tipo, ir("quieren ustedes paz"))),
    ?assertEqual(enunciado, maps:get(tipo, ir("ustedes quieren paz"))).

palabra_que_no_encaja() ->
    ?assertEqual({error, {no_se_pudo_analizar, "ninguna"}},
                 parser_es:analizar("No vimos ninguna nave")).

%% La IR no contiene palabras de Kethari ni de Ozh.
ir_no_depende_de_la_lengua() ->
    Texto = lists:flatten(io_lib:format("~p", [ir("¿Cuándo vendrán ustedes?")])),
    [?assertEqual(nomatch, string:find(Texto, P)) || P <- ["kom", "vin", "ulesh", "wem", "sur"]].
