%% ============================================================
%% validador_tests: pruebas unitarias del analizador Kethari y Ozh.
%%
%% Comprueba la aceptación de señales válidas, la extracción de
%% rasgos morfológicos y el rechazo de errores sintácticos.
%% ============================================================
-module(validador_tests).
-include_lib("eunit/include/eunit.hrl").

validador_test_() ->
    {setup, fun prueba_util:base_limpia/0, fun prueba_util:terminar/1,
     [fun acepta_senales_del_manual/0,
      fun lee_tiempo_negacion_y_pregunta/0,
      fun rechaza_kethari_invalido/0,
      fun rechaza_ozh_invalido/0]}.

%% Valida todas las oraciones de ejemplo documentadas en el manual.
acepta_senales_del_manual() ->
    [?assertMatch({ok, _}, validador_alien:validar(kethari, S))
     || S <- ["anir ombraesh salok", "anul parn thal", "anir ulesh nukorok",
              "kom ulesh vinime ka", "sem ombra salok ka", "ir yorr mi ka"]],
    [?assertMatch({ok, _}, validador_alien:validar(ozh, S))
     || S <- ["ʔoka dra zi ʔenka vesh", "lom tho oruvi ilu", "venu sur tho ois-ulo gor",
              "ne ʔim zi ʔenka gor", "ʔasur mar shavi wem", "ne tal mar shavi",
              "bo mar ʔen sab drüm", "ʔanem tho shavi wis"]].

%% Verifica que el mapa devuelto refleje tiempo, negación, pregunta e interrogativo.
lee_tiempo_negacion_y_pregunta() ->
    {ok, K} = validador_alien:validar(kethari, "anir ulesh nukorok"),
    ?assertMatch(#{tiempo := pasado, negacion := true, pregunta := false}, K),
    {ok, O} = validador_alien:validar(ozh, "venu ʔasur mar shavi wem"),
    ?assertMatch(#{tiempo := futuro, pregunta := true, interrogativo := "wem"}, O).

%% Comprueba el rechazo de construcciones mal formadas en Kethari.
rechaza_kethari_invalido() ->
    Invalidas = ["ulesh vin kom ka",      % interrogativo fuera del principio
                 "kom ulesh vin",         % pregunta sin ka
                 "kom vin ka",            % sin sujeto
                 "ulesh kumesh",          % sin verbo
                 "ra kum vinok",          % número sin plural
                 "ulesh thal parn",       % el verbo no va al final
                 "ulesh dahl gor thal",   % palabra de Ozh
                 "the ulesh vin"],        % artículo / palabra desconocida
    [?assertMatch({error, _}, validador_alien:validar(kethari, S)) || S <- Invalidas].

%% Comprueba el rechazo de construcciones mal formadas en Ozh.
rechaza_ozh_invalido() ->
    Invalidas = ["sur shavi",             % falta la partícula
                 "sur shavi mar",         % partícula fuera de lugar
                 "ʔasur mar wem shavi",   % interrogativo no va al final
                 "sur mar shavi wem",     % interrogativo sin ʔa- en el verbo
                 "sur mar",               % sin sujeto
                 "shavi sur mar",         % el verbo no va primero
                 "sur mar shavi goresh"], % Ozh no tiene plural
    [?assertMatch({error, _}, validador_alien:validar(ozh, S)) || S <- Invalidas].