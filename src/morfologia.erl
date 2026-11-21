
-module(morfologia).

% Funciones disponibles para otros modulos.
-export([analizar/1, analizar/2, analizar_frase/1, analizar_frase/2]).


% Analiza un verbo usando el archivo de reglas predeterminado.
analizar(Verbo) ->
    analizar(Verbo, "data/reglas_morfologicas.txt").


% Analiza el verbo y busca primero si es irregular o regular.
analizar(VerboOriginal, ArchivoReglas) ->
    Verbo = string:lowercase(string:trim(VerboOriginal)),
    case cargar_reglas(ArchivoReglas) of
        {ok, Irregulares, Reglas} ->
            case maps:find(Verbo, Irregulares) of
                {ok, Resultado} -> {ok, Resultado};
                error -> analizar_regular(Verbo, Reglas, ArchivoReglas)
            end;
        Error -> {error, {no_se_pudieron_cargar_reglas, Error}}
    end.


% Analiza frases con la estructura: verbo ir + a + infinitivo.
analizar_frase(Frase) ->
    analizar_frase(Frase, "data/reglas_morfologicas.txt").

analizar_frase(Frase, ArchivoReglas) ->
    Palabras = string:tokens(string:lowercase(Frase), " \t\n\r¿?¡!.,;:"),
    case Palabras of
        [FormaIr, "a", Infinitivo] ->
            case analizar(FormaIr, ArchivoReglas) of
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


% Carga las reglas del archivo y separa los verbos irregulares
% de las reglas para los verbos regulares.
cargar_reglas(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Binario} ->
            Texto = unicode:characters_to_list(Binario),
            Lineas = string:split(Texto, "\n", all),
            Datos = [leer_regla(string:trim(L)) || L <- Lineas,
                     string:trim(L) =/= "",
                     hd(string:trim(L)) =/= $#],
            Irregulares = [D || {irregular, D} <- Datos],
            Reglas = [D || {sufijo, D} <- Datos],
            Mapa = maps:from_list([{Forma, resultado(Lema, Persona, Numero, Tiempo)}
                    || {Forma, Lema, Persona, Numero, Tiempo} <- Irregulares]),
            {ok, Mapa, Reglas};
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


% Analiza los verbos regulares utilizando las reglas y el diccionario.
analizar_regular(Verbo, Reglas, _ArchivoReglas) ->
    case cargar_verbos("data/verbos_es.txt") of
        {ok, Verbos} ->
            case buscar_regla(Verbo, Reglas, Verbos) of
                {ok, Resultado} -> {ok, Resultado};
                error -> {error, verbo_no_reconocido}
            end;
        Error -> {error, {no_se_pudo_cargar_lista_de_verbos, Error}}
    end.


% Carga la lista de verbos en infinitivo desde el archivo.
cargar_verbos(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Binario} ->
            Texto = unicode:characters_to_list(Binario),
            Lineas = string:split(Texto, "\n", all),
            {ok, [string:trim(L) || L <- Lineas,
                   string:trim(L) =/= "",
                   hd(string:trim(L)) =/= $#]};
        Error ->
            Error
    end.


% Busca la terminacion del verbo y reconstruye su infinitivo.
buscar_regla(_Verbo, [], _Verbos) ->
    error;
buscar_regla(Verbo, [{Terminacion, FinalInf, Persona, Numero, Tiempo} | Resto],
             Verbos) ->
    Largo = length(Verbo) - length(Terminacion),
    case Largo > 0 andalso lists:suffix(Terminacion, Verbo) of
        true ->
            Raiz = lists:sublist(Verbo, Largo) ++ FinalInf,
            case lists:member(Raiz, Verbos) of
                true -> {ok, resultado(Raiz, Persona, Numero, Tiempo)};
                false -> buscar_regla(Verbo, Resto, Verbos)
            end;
        false ->
            buscar_regla(Verbo, Resto, Verbos)
    end.


% Comprueba si el verbo termina en ar, er o ir.
es_infinitivo(Verbo) ->
    lists:suffix("ar", Verbo) orelse
    lists:suffix("er", Verbo) orelse
    lists:suffix("ir", Verbo).


% Construye el resultado con la informacion morfologica.
resultado(Raiz, Persona, Numero, Tiempo) ->
    #{raiz => Raiz, persona => Persona, numero => Numero, tiempo => Tiempo}.