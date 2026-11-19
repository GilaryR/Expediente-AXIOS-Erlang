-module(procesador_senales).

-export([procesar_archivo/0, procesar_archivo/1,
         mostrar_resultados/0, mostrar_resultados/1]).

%% Procesa el archivo de señales del profesor usando los cuatro módulos
%% desarrollados durante la Semana 1.

procesar_archivo() ->
    procesar_archivo("data/senales_semana1.txt").

procesar_archivo(Archivo) ->
    case corrector:cargar_vocabulario("data/vocabulario_es.txt") of
        {ok, Vocabulario} ->
            case file:read_file(Archivo) of
                {ok, Binario} ->
                    Texto = unicode:characters_to_list(Binario),
                    Lineas = string:split(Texto, "\n", all),
                    procesar_lineas(Lineas, 1, Vocabulario, []);
                Error ->
                    {error, {no_se_pudo_leer_archivo, Archivo, Error}}
            end;
        Error ->
            {error, {no_se_pudo_cargar_vocabulario, Error}}
    end.

procesar_lineas([], _NumeroLinea, _Vocabulario, Acumulado) ->
    {ok, lists:reverse(Acumulado)};
procesar_lineas([LineaOriginal | Resto], NumeroLinea, Vocabulario, Acumulado) ->
    Linea = string:trim(LineaOriginal),
    case es_linea_senal(Linea) of
        false ->
            procesar_lineas(Resto, NumeroLinea + 1, Vocabulario, Acumulado);
        true ->
            case separar_senal(Linea) of
                {ok, Senal} ->
                    case procesar_senal(Senal, Vocabulario) of
                        {ok, Resultado} ->
                            procesar_lineas(Resto, NumeroLinea + 1,
                                            Vocabulario, [Resultado | Acumulado]);
                        {error, Razon} ->
                            {error, {fallo_al_procesar_linea, NumeroLinea, Razon}}
                    end;
                {error, Razon} ->
                    {error, {linea_de_senal_invalida, NumeroLinea, Razon}}
            end
    end.

es_linea_senal(Linea) ->
    lists:prefix("SENAL|", Linea).

separar_senal(Linea) ->
    case string:split(Linea, "|", all) of
        ["SENAL", DiaTexto, Voz, Transcripcion, Salida] ->
            try list_to_integer(string:trim(DiaTexto)) of
                Dia ->
                    {ok, #{dia => Dia,
                           voz => string:lowercase(string:trim(Voz)),
                           transcripcion_original => string:trim(Transcripcion),
                           salida_decodificador => string:trim(Salida)}}
            catch
                _:_ -> {error, dia_no_numerico}
            end;
        _ ->
            {error, se_esperaban_cinco_campos}
    end.

procesar_senal(Senal, Vocabulario) ->
    Salida = maps:get(salida_decodificador, Senal),
    Normalizada = normalizador:normalizar(Salida),
    case lexer_es:analizar(Normalizada) of
        {ok, Tokens} ->
            DetalleTokens = analizar_tokens(Tokens, Vocabulario, []),
            {ok, Senal#{normalizada => Normalizada,
                        tokens => Tokens,
                        detalle_tokens => DetalleTokens}};
        Error ->
            {error, {error_en_lexer, Error}}
    end.

analizar_tokens([], _Vocabulario, Acumulado) ->
    lists:reverse(Acumulado);
analizar_tokens([{palabra, Palabra, Posicion} | Resto], Vocabulario, Acumulado) ->
    Correccion = corrector:corregir(Palabra, Vocabulario),
    PalabraParaAnalizar = palabra_corregida(Correccion, Palabra),
    Morfologia = analizar_morfologia(PalabraParaAnalizar),
    Detalle = #{tipo => palabra,
                lexema => Palabra,
                posicion => Posicion,
                correccion => Correccion,
                morfologia => Morfologia},
    analizar_tokens(Resto, Vocabulario, [Detalle | Acumulado]);
analizar_tokens([{numero, Numero, Posicion} | Resto], Vocabulario, Acumulado) ->
    Detalle = #{tipo => numero,
                lexema => Numero,
                posicion => Posicion,
                correccion => no_aplica,
                morfologia => no_aplica},
    analizar_tokens(Resto, Vocabulario, [Detalle | Acumulado]);
analizar_tokens([{signo, Signo, Posicion} | Resto], Vocabulario, Acumulado) ->
    Detalle = #{tipo => signo,
                lexema => Signo,
                posicion => Posicion,
                correccion => no_aplica,
                morfologia => no_aplica},
    analizar_tokens(Resto, Vocabulario, [Detalle | Acumulado]);
analizar_tokens([{desconocido, Caracter, Posicion} | Resto], Vocabulario, Acumulado) ->
    Detalle = #{tipo => desconocido,
                lexema => Caracter,
                posicion => Posicion,
                correccion => no_aplica,
                morfologia => no_aplica},
    analizar_tokens(Resto, Vocabulario, [Detalle | Acumulado]).

palabra_corregida({correcta, Palabra}, _Original) -> Palabra;
palabra_corregida({corregida, Palabra}, _Original) -> Palabra;
palabra_corregida({desconocida, _}, Original) -> Original;
palabra_corregida(_, Original) -> Original.

analizar_morfologia(Palabra) ->
    case morfologia:analizar(Palabra) of
        {ok, Datos} -> {verbo_reconocido, Datos};
        {error, verbo_no_reconocido} -> no_reconocido;
        {error, Razon} -> {error, Razon};
        Otro -> {respuesta_inesperada, Otro}
    end.

%% Imprime un informe legible de todas las señales procesadas.
mostrar_resultados() ->
    mostrar_resultados("data/senales_semana1.txt").

mostrar_resultados(Archivo) ->
    case procesar_archivo(Archivo) of
        {ok, Resultados} ->
            imprimir_resultados(Resultados),
            {ok, Resultados};
        Error ->
            Error
    end.

imprimir_resultados(Resultados) ->
    io:format("~n========== PROCESAMIENTO DE SENALES =========~n"),
    io:format("Total de senales procesadas: ~B~n", [length(Resultados)]),
    lists:foreach(fun imprimir_senal/1, Resultados),
    io:format("~n============= FIN DEL PROCESAMIENTO =========~n").

imprimir_senal(Senal) ->
    io:format("~n---------------------------------------------~n"),
    io:format("Dia: ~B | Voz: ~ts~n",
              [maps:get(dia, Senal), maps:get(voz, Senal)]),
    io:format("Transcripcion original: ~ts~n",
              [maps:get(transcripcion_original, Senal)]),
    io:format("Salida del decodificador: ~ts~n",
              [maps:get(salida_decodificador, Senal)]),
    io:format("Texto normalizado: ~ts~n", [maps:get(normalizada, Senal)]),
    io:format("Tokens y analisis:~n"),
    lists:foreach(fun imprimir_token/1, maps:get(detalle_tokens, Senal)).

imprimir_token(Detalle) ->
    io:format("  - ~ts [~p, posicion ~B]~n",
              [maps:get(lexema, Detalle), maps:get(tipo, Detalle),
               maps:get(posicion, Detalle)]),
    case maps:get(tipo, Detalle) of
        palabra ->
            io:format("      Corrector: ~tp~n", [maps:get(correccion, Detalle)]),
            io:format("      Morfologia: ~tp~n", [maps:get(morfologia, Detalle)]);
        _ -> ok
    end.
