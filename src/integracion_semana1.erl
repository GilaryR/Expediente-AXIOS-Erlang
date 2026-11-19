-module(integracion_semana1).
-export([probar/0]).

probar() ->
    Pregunta = "¿CUÁNDO vendrán quince naves?",
    Normalizada = normalizador:normalizar(Pregunta),
    {ok, Tokens} = lexer_es:analizar(Normalizada),
    {ok, Vocabulario} = corrector:cargar_vocabulario("data/vocabulario_es.txt"),
    Correccion = corrector:corregir("naves", Vocabulario),
    Morfologia = morfologia:analizar("vendran"),
    {ok, #{
        entrada => Pregunta,
        normalizada => Normalizada,
        tokens => Tokens,
        revision_vocabulario => Correccion,
        morfologia => Morfologia
    }}.
