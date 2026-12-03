-module(procesador_senales).

%% Carga archivos de señales y correcciones (orden "cargar").
%%
%% Formato de las líneas (ver data/senales_semana2.txt):
%%   SENAL|dia|voz|transcripcion|salida del decodificador
%%   CORRECCION|lengua|palabra|significado anterior|significado nuevo
%%
%% Decisión del profesor (bitácora semana 2): de cada señal se guarda
%% solo la señal (no se sacan equivalencias palabra por palabra). Las
%% correcciones sí cambian el léxico, con fecha, para poder responder
%% qué significaba una palabra en cada momento.
%%
%% Además cada señal se revisa: se vuelve a leer con el validador y se
%% comparan sus números con la tabla del manual. Si no coinciden, la
%% señal se guarda igual pero queda marcada como inconsistente
%% (por ejemplo "ra-sel" vale 23 según la tabla, no 15).

-export([procesar_archivo/0, procesar_archivo/1,
         mostrar_resultados/0, mostrar_resultados/1, verificar/3]).


% ============================================================
% 1. PROCESAMIENTO DEL ARCHIVO
% ============================================================

procesar_archivo() ->
    procesar_archivo("data/senales_semana1.txt").

% Devuelve {ok, SenalesProcesadas}. Las correcciones se aplican
% en la base y se informan con imprimir/1 desde la interfaz.
procesar_archivo(Archivo) ->
    case procesar_archivo_detalle(Archivo) of
        {ok, #{senales := Senales}} -> {ok, Senales};
        Error -> Error
    end.

procesar_archivo_detalle(Archivo) ->
    ok = axi_db:abrir(),
    case file:read_file(Archivo) of
        {ok, Binario} ->
            Lineas = string:split(unicode:characters_to_list(Binario), "\n", all),
            procesar_lineas(Lineas, 1, Archivo, #{senales => [], correcciones => []});
        Error ->
            {error, {no_se_pudo_leer_archivo, Archivo, Error}}
    end.


% ============================================================
% 2. PROCESAMIENTO DE CADA LÍNEA
% ============================================================

procesar_lineas([], _N, _Archivo, #{senales := S, correcciones := C}) ->
    {ok, #{senales => lists:reverse(S), correcciones => lists:reverse(C)}};
procesar_lineas([LineaOriginal | Resto], N, Archivo, Acc) ->
    Linea = string:trim(LineaOriginal),
    case tipo_linea(Linea) of
        senal ->
            case separar_senal(Linea) of
                {ok, Senal} ->
                    Procesada = procesar_senal(Senal),
                    ok = guardar_senal(Procesada, Archivo),
                    procesar_lineas(Resto, N + 1, Archivo,
                                    Acc#{senales := [Procesada | maps:get(senales, Acc)]});
                {error, Razon} ->
                    {error, {linea_de_senal_invalida, N, Razon}}
            end;
        correccion ->
            case separar_correccion(Linea) of
                {ok, C} ->
                    Resultado = aplicar_correccion(C, Archivo),
                    procesar_lineas(Resto, N + 1, Archivo,
                                    Acc#{correcciones := [C#{resultado => Resultado}
                                                          | maps:get(correcciones, Acc)]});
                {error, Razon} ->
                    {error, {linea_de_correccion_invalida, N, Razon}}
            end;
        otra ->
            % Comentarios y líneas vacías se ignoran.
            procesar_lineas(Resto, N + 1, Archivo, Acc)
    end.

tipo_linea(Linea) ->
    case {lists:prefix("SENAL|", Linea), lists:prefix("CORRECCION|", Linea)} of
        {true, _} -> senal;
        {_, true} -> correccion;
        _ -> otra
    end.


% ============================================================
% 3. SEPARACIÓN DE CAMPOS
% ============================================================

separar_correccion(Linea) ->
    case string:split(Linea, "|", all) of
        ["CORRECCION", Lengua, Palabra, Anterior, Nuevo] ->
            case string:lowercase(string:trim(Lengua)) of
                L when L =:= "kethari"; L =:= "ozh" ->
                    {ok, #{lengua => list_to_atom(L),
                           palabra => string:trim(Palabra),
                           significado_anterior => string:trim(Anterior),
                           significado_nuevo => string:trim(Nuevo)}};
                Otra -> {error, {lengua_no_valida, Otra}}
            end;
        _ -> {error, se_esperaban_cinco_campos}
    end.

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


% ============================================================
% 4. ANÁLISIS DE UNA SEÑAL
% ============================================================

procesar_senal(Senal) ->
    Salida = maps:get(salida_decodificador, Senal),
    Normalizada = normalizador:normalizar(Salida),
    {ok, Tokens} = lexer_es:analizar(Normalizada),
    Verificacion = verificar(maps:get(voz, Senal),
                             maps:get(transcripcion_original, Senal), Normalizada),
    Senal#{normalizada => Normalizada,
           tokens => Tokens,
           detalle_tokens => [detalle(T) || T <- Tokens],
           verificacion => Verificacion}.

% Análisis de cada token de la salida en español (corrector y morfología).
detalle({palabra, Palabra, Posicion}) ->
    Correccion = corrector:corregir(Palabra),
    Base = case Correccion of
        {corregida, C} -> C;
        _ -> Palabra
    end,
    Morfologia = case morfologia:analizar(Base) of
        {ok, Datos} -> {verbo_reconocido, Datos};
        {error, verbo_no_reconocido} -> no_reconocido;
        Otro -> Otro
    end,
    #{tipo => palabra, lexema => Palabra, posicion => Posicion,
      correccion => Correccion, morfologia => Morfologia};
detalle({Tipo, Lexema, Posicion}) ->
    #{tipo => Tipo, lexema => Lexema, posicion => Posicion,
      correccion => no_aplica, morfologia => no_aplica}.


% ============================================================
% 5. VERIFICACIÓN DE LA SEÑAL
% ============================================================

% 1) La transcripción debe poder leerse con el validador.
% 2) Los números deben valer lo mismo según la tabla del manual y
%    según la salida del decodificador.
verificar(Voz, Transcripcion, SalidaNormalizada) when Voz =:= "kethari"; Voz =:= "ozh" ->
    Lengua = list_to_atom(Voz),
    case validador_alien:validar(Lengua, Transcripcion) of
        {error, Motivo} -> {inconsistente, Motivo};
        {ok, _} ->
            {ok, Tokens} = validador_alien:tokens(Lengua, Transcripcion),
            SegunTabla = [{P, V} || {num, P, V} <- Tokens],
            SegunDecodificador = [list_to_integer(N) || {numero, N, _}
                                      <- element(2, lexer_es:analizar(SalidaNormalizada))],
            case [V || {_, V} <- SegunTabla] =:= SegunDecodificador of
                true -> consistente;
                false -> {inconsistente, {numero_no_coincide, SegunTabla, SegunDecodificador}}
            end
    end;
verificar(_Voz, "", _) -> sin_transcripcion;
verificar(Voz, _, _) -> {voz_desconocida, Voz}.


% ============================================================
% 6. GUARDAR EN LA BASE
% ============================================================

% Una señal que ya está guardada no se repite (cargar dos veces el
% mismo archivo no duplica nada).
guardar_senal(S, Archivo) ->
    Clave = {maps:get(dia, S), maps:get(voz, S), maps:get(transcripcion_original, S),
             maps:get(salida_decodificador, S)},
    Existentes = [{D, V, T, Sa} || #{dia := D, voz := V, transcripcion := T, salida := Sa}
                                      <- axi_db:todos(senal)],
    case lists:member(Clave, Existentes) of
        true -> ok;
        false ->
            axi_db:insertar(senal, #{id => axi_db:nuevo_id(),
                                     dia => maps:get(dia, S),
                                     voz => maps:get(voz, S),
                                     transcripcion => maps:get(transcripcion_original, S),
                                     salida => maps:get(salida_decodificador, S),
                                     verificacion => maps:get(verificacion, S),
                                     archivo => Archivo,
                                     fecha => axi_db:ahora()})
    end.

aplicar_correccion(#{lengua := L, palabra := P, significado_anterior := A,
                     significado_nuevo := N}, Archivo) ->
    case axi_lexico:aplicar_correccion(L, P, A, N, "correccion:" ++ Archivo) of
        {ok, ya_aplicada} -> ya_aplicada;
        {ok, Aviso} ->
            ok = axi_db:insertar(correccion, #{id => axi_db:nuevo_id(), lengua => L,
                                               palabra => P, anterior => A, nuevo => N,
                                               archivo => Archivo, fecha => axi_db:ahora()}),
            Aviso
    end.


% ============================================================
% 7. MOSTRAR LOS RESULTADOS
% ============================================================

mostrar_resultados() ->
    mostrar_resultados("data/senales_semana1.txt").

mostrar_resultados(Archivo) ->
    case procesar_archivo_detalle(Archivo) of
        {ok, Detalle = #{senales := Senales}} ->
            imprimir(Detalle),
            {ok, Senales};
        Error ->
            Error
    end.

imprimir(#{senales := Senales, correcciones := Correcciones}) ->
    io:format("Señales leídas: ~B~n", [length(Senales)]),
    lists:foreach(
      fun(S) ->
              io:format("  día ~2B ~-11ts ~-30ts -> ~ts~n",
                        [maps:get(dia, S), maps:get(voz, S),
                         maps:get(transcripcion_original, S),
                         axi_explicar:verificacion(maps:get(verificacion, S))])
      end, Senales),
    io:format("Correcciones: ~B~n", [length(Correcciones)]),
    lists:foreach(
      fun(#{lengua := L, palabra := P, significado_anterior := A,
            significado_nuevo := N, resultado := R}) ->
              io:format("  ~ts '~ts': \"~ts\" -> \"~ts\" (~ts)~n",
                        [L, P, A, N, axi_explicar:correccion(R)])
      end, Correcciones).
