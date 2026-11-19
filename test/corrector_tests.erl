%% Declaración del módulo de pruebas unitarias para el módulo 'corrector'
-module(corrector_tests).

%% Inclusión de la librería estándar de pruebas EUnit de Erlang (provee macros como ?assertEqual)
-include_lib("eunit/include/eunit.hrl").

%% -------------------------------------------------------------------
%% Pruebas para la función distancia/2 (Distancia de Levenshtein / edición)
%% -------------------------------------------------------------------

%% Verifica que la distancia de edición sea 1 cuando cambia una sola letra (sustitución: 'g' por 'p')
distancia_test() ->
    ?assertEqual(1, corrector:distancia("gato", "pato")).

%% Verifica que la distancia entre dos cadenas idénticas sea 0
distancia_cadenas_iguales_test() ->
    ?assertEqual(0, corrector:distancia("nave", "nave")).

%% Verifica que la distancia sea 1 cuando se añade un carácter al final (inserción de 's')
distancia_insercion_test() ->
    ?assertEqual(1, corrector:distancia("nave", "naves")).

%% -------------------------------------------------------------------
%% Pruebas para la función corregir/2
%% -------------------------------------------------------------------

%% Verifica que una palabra escrita exactamente como en el diccionario se identifique como 'correcta'
palabra_correcta_test() ->
    ?assertEqual({correcta, "planeta"},
        corrector:corregir("planeta", ["planeta", "estrella", "agua"])).

%% Verifica que la validación ignore diferencias entre mayúsculas y minúsculas
palabra_correcta_mayuscula_test() ->
    ?assertEqual({correcta, "planeta"},
        corrector:corregir("PLANETA", ["planeta", "estrella", "agua"])).

%% Verifica que una palabra con un error tipográfico leve devuelva la tupla 'corregida' con la sugerencia adecuada
corregir_error_test() ->
    ?assertEqual({corregida, "planeta"},
        corrector:corregir("planetta", ["planeta", "estrella", "agua"])).

%% Verifica que una palabra sin coincidencias cercanas en el vocabulario se marque como 'desconocida'
desconocida_test() ->
    ?assertEqual({desconocida, "xyzabc"},
        corrector:corregir("xyzabc", ["planeta", "estrella", "agua"])).

%% -------------------------------------------------------------------
%% Pruebas para la carga de datos externos
%% -------------------------------------------------------------------

%% Verifica que el archivo de texto del vocabulario se lea correctamente y contenga palabras esperadas
vocabulario_desde_archivo_test() ->
    {ok, Vocabulario} = corrector:cargar_vocabulario("data/vocabulario_es.txt"),
    ?assert(lists:member("planeta", Vocabulario)).