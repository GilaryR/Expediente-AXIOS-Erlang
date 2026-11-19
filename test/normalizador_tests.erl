%% Declaración del módulo de pruebas unitarias para el módulo 'normalizador'
-module(normalizador_tests).

%% Inclusión de la librería estándar de pruebas EUnit de Erlang (provee macros como ?assertEqual)
-include_lib("eunit/include/eunit.hrl").

%% -------------------------------------------------------------------
%% Pruebas de limpieza de texto, mayúsculas, tildes y signos
%% -------------------------------------------------------------------

%% Verifica que el texto se convierta a minúsculas y se eliminen tanto las tildes como los signos de puntuación
minusculas_y_tildes_test() ->
    ?assertEqual("cuando vendran", normalizador:normalizar("¿CUÁNDO vendrán?")).

%% Verifica que al convertir a minúsculas se preserve correctamente la letra 'ñ' sin alterarla
conservar_enie_test() ->
    ?assertEqual("año", normalizador:normalizar("AÑO")).

%% Verifica la eliminación de signos de interrogación y tildes en una oración completa
signos_test() ->
    ?assertEqual("donde esta la nave", normalizador:normalizar("¿Dónde está la nave?")).

%% Verifica que las etiquetas o anotaciones entre corchetes (como '[zi]') sean filtradas del texto final
anotacion_decodificador_test() ->
    ?assertEqual("antes enviamos un mensaje",
                 normalizador:normalizar("Antes enviamos un mensaje. [zi]")).

%% -------------------------------------------------------------------
%% Pruebas de conversión de números escritos en palabras a dígitos
%% -------------------------------------------------------------------

%% Verifica la conversión de un número simple de dos cifras ("quince" -> "15")
numero_quince_test() ->
    ?assertEqual("15 naves", normalizador:normalizar("quince naves")).

%% Verifica la conversión de la serie del veinte escrita en una sola palabra ("veinticinco" -> "25")
numero_veinticinco_test() ->
    ?assertEqual("25 ciclos", normalizador:normalizar("veinticinco ciclos")).

%% Verifica la conversión de decenas compuestas unidas por la conjunción 'y' ("treinta y cinco" -> "35")
numero_compuesto_test() ->
    ?assertEqual("35 naves", normalizador:normalizar("treinta y cinco naves")).

%% Verifica la combinación de centenas con decenas ("trescientos veinticinco" -> "325")
numero_centenas_test() ->
    ?assertEqual("325 ciclos", normalizador:normalizar("trescientos veinticinco ciclos")).

%% Verifica la combinación de miles con números menores ("dos mil quince" -> "2015")
numero_mil_test() ->
    ?assertEqual("2015 ciclos", normalizador:normalizar("dos mil quince ciclos")).

%% Verifica la combinación de miles con decenas compuestas por 'y' ("dos mil treinta y cinco" -> "2035")
numero_mil_con_y_test() ->
    ?assertEqual("2035 ciclos", normalizador:normalizar("dos mil treinta y cinco ciclos")).

%% Verifica la conversión completa de una cifra de cuatro dígitos con miles, centenas, decenas y unidades
numero_miles_compuesto_test() ->
    ?assertEqual("4321 ciclos", normalizador:normalizar("cuatro mil trescientos veintiuno ciclos")).

%% Verifica el límite superior soportado de cuatro cifras ("nueve mil novecientos noventa y nueve" -> "9999")
numero_maximo_test() ->
    ?assertEqual("9999 ciclos", normalizador:normalizar("nueve mil novecientos noventa y nueve ciclos")).