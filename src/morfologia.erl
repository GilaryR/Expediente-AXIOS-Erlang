-module(morfologia).

%% Análisis morfológico del verbo español con reglas propias.
%% Obtiene raíz (infinitivo), persona, número y tiempo.
%% Las reglas y los infinitivos están en la base de datos
%% (se cargan desde data/reglas_morfologicas.txt y data/verbos_es.txt).

-export([analizar/1, analizar/2, analizar_todas/1, analizar_frase/1,
         analizar_frase/2, es_infinitivo/1, formas_conocidas/0, leer_regla/1]).


% Analiza un verbo con las reglas de la base de datos.
% Si la forma tiene varias lecturas ("llego": yo llego / él llegó),
% devuelve la primera; analizar_todas/1 las devuelve todas.
analizar(Verbo) ->
    case analizar_todas(Verbo) of
        [Primera | _] -> {ok, Primera};
        [] -> {error, verbo_no_reconocido}
    end.

% Todas las lecturas posibles de una forma verbal.
analizar_todas(VerboOriginal) ->
    Verbo = string:lowercase(string:trim(VerboOriginal)),
    {Irregulares, Sufijos} = reglas_bd(),
    lecturas(Verbo, Irregulares, Sufijos, axi_lexico:verbos()).

% Analiza el verbo usando un archivo de reglas (se usa en las pruebas).
analizar(VerboOriginal, ArchivoReglas) ->
    Verbo = string:lowercase(string:trim(VerboOriginal)),
    case cargar_reglas(ArchivoReglas) of
        {ok, Irregulares, Sufijos} ->
            case cargar_verbos("data/verbos_es.txt") of
                {ok, Verbos} ->
                    case lecturas(Verbo, Irregulares, Sufijos, Verbos) of
                        [Primera | _] -> {ok, Primera};
                        [] -> {error, verbo_no_reconocido}
                    end;
                Error -> {error, {no_se_pudo_cargar_lista_de_verbos, Error}}
            end;
        Error -> {error, {no_se_pudieron_cargar_reglas, Error}}
    end.

% Primero se buscan las formas irregulares y después los sufijos regulares.
lecturas(Verbo, Irregulares, Sufijos, Verbos) ->
    DeIrregulares = [resultado(L, P, N, T) || {F, L, P, N, T} <- Irregulares, F =:= Verbo],
    DeSufijos = [resultado(Raiz, P, N, T)
                 || {Term, FinalInf, P, N, T} <- Sufijos,
                    length(Verbo) > length(Term),
                    lists:suffix(Term, Verbo),
                    Raiz <- [lists:sublist(Verbo, length(Verbo) - length(Term)) ++ FinalInf],
                    lists:member(Raiz, Verbos)],
    quitar_repetidas(DeIrregulares ++ DeSufijos).

quitar_repetidas([]) -> [];
quitar_repetidas([X | R]) -> [X | quitar_repetidas([Y || Y <- R, Y =/= X])].


% Analiza frases con la estructura: verbo ir + a + infinitivo.
analizar_frase(Frase) ->
    analizar_frase_con(Frase, fun analizar/1).

analizar_frase(Frase, ArchivoReglas) ->
    analizar_frase_con(Frase, fun(V) -> analizar(V, ArchivoReglas) end).

analizar_frase_con(Frase, Analizar) ->
    Palabras = string:tokens(string:lowercase(Frase), " \t\n\r¿?¡!.,;:"),
    case Palabras of
        [FormaIr, "a", Infinitivo] ->
            case Analizar(FormaIr) of
                {ok, #{raiz := "ir", persona := Persona, numero := Numero}} ->
                    case es_infinitivo(Infinitivo) of
                        true ->
                            {ok, resultado(Infinitivo, Persona, Numero, futuro)};
                        false ->
                            {error, infinitivo_no_reconocido}
                    end;
                _ ->
                    {error, expresion_no_reconocida}
            end;
        _ ->
            {error, expresion_no_reconocida}
    end.

% Un infinitivo es válido si está en la lista de verbos conocidos.
es_infinitivo(Verbo) ->
    lists:member(Verbo, axi_lexico:verbos()).

% Formas irregulares conocidas (las usa el corrector como candidatas).
formas_conocidas() ->
    {Irregulares, _} = reglas_bd(),
    lists:usort([F || {F, _, _, _, _} <- Irregulares, F =:= normalizador:normalizar(F)]).


% Reglas guardadas en la base de datos, en el orden del archivo.
reglas_bd() ->
    Reglas = [R || #{regla := R} <- axi_db:todos(morfo)],
    {[D || {irregular, D} <- Reglas], [D || {sufijo, D} <- Reglas]}.

% Carga las reglas desde un archivo (versión usada en las pruebas).
cargar_reglas(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Binario} ->
            Texto = unicode:characters_to_list(Binario),
            Lineas = string:split(Texto, "\n", all),
            Datos = [leer_regla(string:trim(L)) || L <- Lineas,
                     string:trim(L) =/= "",
                     hd(string:trim(L)) =/= $#],
            {ok, [D || {irregular, D} <- Datos], [D || {sufijo, D} <- Datos]};
        Error ->
            Error
    end.


% Lee cada regla y reconoce si es irregular o de sufijo.
leer_regla(Line) ->
    case string:split(Line, "|", all) of
        ["irregular", Forma, Lema, PersonaTxt, NumeroTxt, TiempoTxt] ->
            {irregular, {Forma, Lema, atom(PersonaTxt),
                         atom(NumeroTxt), atom(TiempoTxt)}};
        ["sufijo", Terminacion, FinalInf, PersonaTxt, NumeroTxt, TiempoTxt] ->
            {sufijo, {Terminacion, FinalInf, atom(PersonaTxt),
                      atom(NumeroTxt), atom(TiempoTxt)}};
        _ ->
            error
    end.


% Convierte los textos en atomos de Erlang.
atom("primera") -> primera;
atom("segunda") -> segunda;
atom("tercera") -> tercera;
atom("singular") -> singular;
atom("plural") -> plural;
atom("presente") -> presente;
atom("pasado") -> pasado;
atom("futuro") -> futuro.


% Carga la lista de verbos en infinitivo desde el archivo.
% Cada línea es "infinitivo|tipo": se toma el infinitivo.
cargar_verbos(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Binario} ->
            Texto = unicode:characters_to_list(Binario),
            Lineas = string:split(Texto, "\n", all),
            {ok, [string:trim(hd(string:split(L, "|"))) || L <- Lineas,
                   string:trim(L) =/= "",
                   hd(string:trim(L)) =/= $#]};
        Error ->
            Error
    end.


% Construye el resultado con la informacion morfologica.
resultado(Raiz, Persona, Numero, Tiempo) ->
    #{raiz => Raiz, persona => Persona, numero => Numero, tiempo => Tiempo}.
