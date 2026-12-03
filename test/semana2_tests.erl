%% ============================================================
%% semana2_tests: suite EUnit para los requerimientos de semana 2.
%%
%% Cubre importación de señales, versionado temporal del léxico,
%% registro completo en historial, numerales posicionales, faltantes
%% de vocabulario y desambiguación del corrector.
%% ============================================================
-module(semana2_tests).
-include_lib("eunit/include/eunit.hrl").

%% Ejecuta cada prueba sobre una base de datos limpia e independiente.
semana2_test_() ->
    {foreach, fun prueba_util:base_limpia/0, fun prueba_util:terminar/1,
     [fun carga_archivo_semana2/0,
      fun importacion_idempotente/0,
      fun senales_con_numeros_inconsistentes/0,
      fun correccion_cambia_la_traduccion/0,
      fun version_del_lexico_por_fecha/0,
      fun historial_registra_todo/0,
      fun pregunta_rechazada_tambien_se_registra/0,
      fun numeros_segun_tabla/0,
      fun kethari_no_tiene_seis/0,
      fun teka_no_tiene_equivalente_ozh/0,
      fun anul_y_anir_son_validos/0,
      fun corrector_no_altera_palabras_validas/0,
      fun corrector_corrige_errores/0,
      fun corrector_no_adivina_empates/0,
      fun poseedor_y_numero_juntos/0]}.

%% Importa las señales y correcciones de la semana 2 verificando conteos.
carga_archivo_semana2() ->
    {ok, Senales} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    ?assertEqual([8, 8, 9, 9, 10, 10], [maps:get(dia, S) || S <- Senales]),
    ?assertEqual(6, length(axi_db:todos(senal))),
    ?assertEqual(1, length(axi_db:todos(correccion))).

%% Verifica que procesar dos veces el mismo archivo no duplica registros.
importacion_idempotente() ->
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    ?assertEqual(6, length(axi_db:todos(senal))),
    ?assertEqual(1, length(axi_db:todos(correccion))).

%% Las señales con numerales fuera de la tabla se marcan como inconsistentes pero se guardan.
senales_con_numeros_inconsistentes() ->
    {ok, S1} = procesador_senales:procesar_archivo("data/senales_semana1.txt"),
    {ok, S2} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    Inconsistentes = [{maps:get(dia, S), maps:get(transcripcion_original, S)}
                      || S <- S1 ++ S2, inconsistente(maps:get(verificacion, S))],
    ?assertEqual([{3, "ra-sel kumesh vinok"}, {7, "anul ti-vo lunesh tepime"},
                  {10, "anir mok-ra sorinesh korok"}], Inconsistentes),
    ?assertEqual(21, length(axi_db:todos(senal))).

inconsistente({inconsistente, _}) -> true;
inconsistente(_) -> false.

%% Comprueba que una corrección en el léxico altera las traducciones posteriores.
correccion_cambia_la_traduccion() ->
    {ok, Antes} = traductor:traducir("Ellos visitaron la tierra."),
    ?assertEqual("iresh teka dunok", maps:get(texto, maps:get(kethari, Antes))),
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    {ok, Despues} = traductor:traducir("Ellos visitaron la tierra."),
    ?assertEqual(no_aprobada, maps:get(estado, Despues)),
    ?assertEqual(no_generada, maps:get(estado, maps:get(kethari, Despues))),
    ?assertEqual("ʔoka kesh zi oruvi mak", maps:get(texto, maps:get(ozh, Despues))),
    {ok, Territorio} = traductor:traducir("Ellos no quieren territorios reclamados."),
    ?assertEqual("iresh tekaesh nuthal", maps:get(texto, maps:get(kethari, Territorio))).

%% Consulta el significado histórico de un término según la fecha de vigencia.
version_del_lexico_por_fecha() ->
    Creacion = maps:get(creada, hd(axi_db:todos(meta))),
    timer:sleep(1100),
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    Antes = [S || #{lengua := kethari, significado := S} <- axi_lexico:en_fecha("teka", Creacion)],
    Ahora = [S || #{lengua := kethari, significado := S} <- axi_lexico:en_fecha("teka", axi_db:ahora())],
    ?assertEqual(["tierra"], Antes),
    ?assertEqual(["territorio reclamado"], Ahora),
    ?assertEqual(2, length(axi_lexico:historia("teka"))).

historial_registra_todo() ->
    {ok, _} = traductor:traducir("¿Cuándo vendrán ustedes?"),
    [P] = axi_db:todos(pregunta),
    ?assertEqual("¿Cuándo vendrán ustedes?", maps:get(texto_original, P)),
    ?assertEqual(aprobada, maps:get(estado, P)),
    ?assertMatch(#{tipo := pregunta}, maps:get(ir, P)),
    ?assert(lists:member({"vin", "venir", "manual-0.7"},
                         maps:get(significados, maps:get(kethari, P)))).

pregunta_rechazada_tambien_se_registra() ->
    {ok, R} = traductor:traducir("hola amigos"),
    ?assertEqual(rechazada, maps:get(estado, R)),
    [P] = axi_db:todos(pregunta),
    ?assertEqual(rechazada, maps:get(estado, P)),
    ?assert(is_list(maps:get(explicacion, P))).

%% Verifica generación y lectura de números compuestos y límites de rango.
numeros_segun_tabla() ->
    ?assertEqual({ok, ["ti-pai"]}, axi_numeros:generar(kethari, 15)),
    ?assertEqual({ok, ["ois-ulo"]}, axi_numeros:generar(ozh, 15)),
    ?assertEqual({ok, ["ra-vo-ti-pai"]}, axi_numeros:generar(kethari, 2015)),
    ?assertEqual({ok, ["hev-hev-hev-hev"]}, axi_numeros:generar(ozh, 9999)),
    ?assertEqual({ok, 23}, axi_numeros:leer(kethari, "ra-sel")),
    ?assertMatch({error, {numero_fuera_de_rango, _, _}}, axi_numeros:generar(ozh, 10000)).

%% Comprueba que Kethari rechaza números con el dígito 6 sin bloquear Ozh.
kethari_no_tiene_seis() ->
    ?assertEqual({error, {cifra_sin_palabra, kethari, 26, [6]}}, axi_numeros:generar(kethari, 26)),
    {ok, R} = traductor:traducir("Nosotros esperaremos seis ciclos."),
    ?assertEqual(no_aprobada, maps:get(estado, R)),
    ?assertEqual(no_generada, maps:get(estado, maps:get(kethari, R))),
    ?assertEqual("venu bo zi ʔenka sab drüm", maps:get(texto, maps:get(ozh, R))).

teka_no_tiene_equivalente_ozh() ->
    {ok, _} = procesador_senales:procesar_archivo("data/senales_semana2.txt"),
    ?assertMatch({error, {sin_equivalencia, ozh, "territorio reclamado", _}},
                 axi_lexico:traducir(ozh, "territorio reclamado")).

anul_y_anir_son_validos() ->
    ?assertMatch({ok, #{palabra := "anul"}}, axi_lexico:traducir(kethari, "nosotros")),
    ?assertMatch({ok, _}, validador_alien:validar(kethari, "anir ombraesh salok")),
    ?assertMatch({ok, _}, validador_alien:validar(kethari, "anul parn thal")).

%% Pruebas del corrector: palabras válidas, edición Levenshtein y empates ambiguos.
corrector_no_altera_palabras_validas() ->
    [?assertMatch({correcta, _}, corrector:corregir(P))
     || P <- ["llegan", "vendran", "queremos", "esperaremos", "nuestro", "no", "su", "visitaron"]].

corrector_corrige_errores() ->
    ?assertEqual({corregida, "naves"}, corrector:corregir("navez")),
    ?assertEqual({corregida, "llegan"}, corrector:corregir("llegn")),
    ?assertEqual({corregida, "cuando"}, corrector:corregir("kuando")),
    ?assertEqual({desconocida, "ni"}, corrector:corregir("ni")).

corrector_no_adivina_empates() ->
    ?assertEqual({ambigua, "enviaro", ["enviar", "enviaron"]}, corrector:corregir("enviaro")).

%% El manual no especifica el orden cuando coinciden poseedor y cuantificador.
poseedor_y_numero_juntos() ->
    {ok, R} = traductor:traducir("Nuestras dos naves llegaron."),
    ?assertEqual("anul ra kumesh vinok", maps:get(texto, maps:get(kethari, R))),
    ?assertEqual("ʔoka sur zi dav gor ʔenka", maps:get(texto, maps:get(ozh, R))).