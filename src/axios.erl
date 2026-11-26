%% ============================================================
%% axios: interfaz de línea de comandos (sección 5.6).
%%
%%   iniciar                         crea la base de datos desde el manual v0.7
%%   traducir "<pregunta>"           traduce a Kethari y Ozh y lo registra todo
%%   traducir --traza "<pregunta>"   igual, mostrando la salida de cada fase
%%   cargar <archivo>                incorpora señales y correcciones
%%   historial [desde <fecha>]       lista lo traducido y su resultado
%%   palabra <termino> [en <fecha>]  lo que se sabe de una palabra (y en una fecha)
%%   senales                         lista las señales guardadas
%%
%% Uso: ver README.md (axios.sh / axios.bat).
%% Desde la consola de Erlang: axios:ejecutar(["traducir", "¿Cuándo llegan?"]).
%% ============================================================
-module(axios).
-export([main/0, main/1, ejecutar/1]).

%% Punto de entrada desde axios.sh y axios.bat (lee argumentos tras -extra).
main() -> main(init:get_plain_arguments()).

main(Args0) ->
    _ = io:setopts(standard_io, [{encoding, unicode}]),
    Args = [texto_unicode(A) || A <- Args0],
    Codigo = try ejecutar(Args) of
        ok -> 0;
        {error, _} -> 1
    catch
        Clase:Razon ->
            io:format("Error interno: ~tp:~tp~n", [Clase, Razon]),
            2
    end,
    axi_db:cerrar(),
    halt(Codigo).

%% ------------------------------------------------------------
%% Despacho de órdenes CLI
%% ------------------------------------------------------------
ejecutar(["iniciar"]) ->
    ok = axi_db:reiniciar(),
    io:format("Base de datos creada en ~ts con el Manual de decodificación v0.7.~n",
              [axi_db:archivo()]),
    ok;

ejecutar(["traducir", "--traza" | Partes]) when Partes =/= [] ->
    traducir(string:join(Partes, " "), true);
ejecutar(["traducir" | Partes]) when Partes =/= [] ->
    traducir(string:join(Partes, " "), false);

ejecutar(["cargar", Archivo]) ->
    case procesador_senales:mostrar_resultados(Archivo) of
        {ok, _} -> ok;
        {error, Motivo} -> io:format("No se pudo cargar: ~tp~n", [Motivo]), {error, Motivo}
    end;

ejecutar(["historial"]) -> historial("0000");
ejecutar(["historial", "desde" | Fecha]) when Fecha =/= [] ->
    historial(string:join(Fecha, " "));

ejecutar(["palabra", Termino]) -> palabra(Termino, ninguna);
ejecutar(["palabra", Termino, "en" | Fecha]) when Fecha =/= [] ->
    palabra(Termino, string:join(Fecha, " "));

ejecutar(["senales"]) -> senales();

ejecutar(_) ->
    io:format("Órdenes:~n"
              "  iniciar~n"
              "  traducir [--traza] \"<pregunta>\"~n"
              "  cargar <archivo>~n"
              "  historial [desde AAAA-MM-DD]~n"
              "  palabra <termino> [en AAAA-MM-DD]~n"
              "  senales~n"),
    {error, uso}.

%% ------------------------------------------------------------
%% traducir
%% ------------------------------------------------------------
traducir(Pregunta, Traza) ->
    {ok, R} = traductor:traducir(Pregunta, #{traza => Traza}),
    imprimir_resultado(R),
    ok.

imprimir_resultado(R) ->
    io:format("~nPregunta:    ~ts~n", [maps:get(texto_original, R)]),
    io:format("Normalizada: ~ts~n", [maps:get(texto_normalizado, R)]),
    case maps:get(correcciones, R) of
        [] -> ok;
        Cs -> io:format("Corregido:   ~ts~n",
                        [string:join([O ++ " -> " ++ C || {O, C} <- Cs], ", ")])
    end,
    imprimir_lengua("Kethari", maps:get(kethari, R)),
    imprimir_lengua("Ozh", maps:get(ozh, R)),
    io:format("Estado:      ~ts~n", [estado(maps:get(estado, R))]),
    case maps:get(explicacion, R, none) of
        none -> ok;
        E -> io:format("Motivo:      ~ts~n", [E])
    end.

imprimir_lengua(Nombre, #{estado := aprobada, texto := T}) ->
    io:format("~-12ts ~ts   (validada)~n", [Nombre ++ ":", T]);
imprimir_lengua(Nombre, #{texto := T, explicacion := E}) ->
    io:format("~-12ts ~ts   (RECHAZADA POR EL VALIDADOR: ~ts)~n", [Nombre ++ ":", T, E]);
imprimir_lengua(Nombre, #{explicacion := E}) ->
    io:format("~-12ts sin traducción: ~ts~n", [Nombre ++ ":", E]).

estado(aprobada) -> "APROBADA: lista para transmitir";
estado(no_aprobada) -> "NO APROBADA: no se transmite (falta una de las dos lenguas)";
estado(rechazada) -> "RECHAZADA: no se pudo analizar la pregunta".

%% ------------------------------------------------------------
%% historial [desde <fecha>]
%% ------------------------------------------------------------
historial(Desde) ->
    Preguntas = [P || P = #{fecha := F} <- axi_db:todos(pregunta), F >= Desde],
    io:format("~B pregunta(s) registradas~n", [length(Preguntas)]),
    lists:foreach(
      fun(P) ->
              io:format("~n~ts  ~ts~n  «~ts»~n",
                        [maps:get(fecha, P), estado_corto(maps:get(estado, P)),
                         maps:get(texto_original, P)]),
              case maps:get(correcciones, P, []) of
                  [] -> ok;
                  Cs -> io:format("  corregido: ~ts~n",
                                  [string:join([O ++ " -> " ++ C || {O, C} <- Cs], ", ")])
              end,
              lists:foreach(fun({L, Nombre}) -> historial_lengua(Nombre, maps:get(L, P)) end,
                            [{kethari, "Kethari"}, {ozh, "Ozh"}])
      end, Preguntas),
    ok.

historial_lengua(Nombre, #{texto := T} = X) ->
    Validez = case maps:get(estado, X) of
        aprobada -> "válida";
        _ -> "rechazada por el validador"
    end,
    io:format("  ~ts: ~ts (~ts)~n", [Nombre, T, Validez]),
    io:format("     significados usados: ~ts~n",
              [string:join([io_lib:format("~ts=«~ts»", [Pa, S])
                            || {Pa, S, _} <- maps:get(significados, X, [])], ", ")]);
historial_lengua(Nombre, #{explicacion := E}) ->
    io:format("  ~ts: sin traducción. ~ts~n", [Nombre, E]).

estado_corto(aprobada) -> "[APROBADA]";
estado_corto(no_aprobada) -> "[NO APROBADA]";
estado_corto(rechazada) -> "[RECHAZADA]".

%% ------------------------------------------------------------
%% palabra <termino> [en <fecha>]
%% ------------------------------------------------------------
%% Busca la evolución histórica de un término y las señales donde aparece.
palabra(Termino0, Fecha) ->
    Termino = string:lowercase(Termino0),
    Normal = normalizador:normalizar(Termino),
    Entradas = lists:usort(fun(A, B) -> maps:get(id, A) =< maps:get(id, B) end,
                           axi_lexico:historia(Termino) ++ axi_lexico:historia(Normal)),
    io:format("~nPalabra: ~ts~n", [Termino]),
    case axi_lexico:vocab(Normal) of
        [] -> ok;
        Vs -> io:format("Español: ~ts~n",
                        [string:join(lists:usort([C || #{categoria := C} <- Vs]), ", ")])
    end,
    case Fecha of
        ninguna ->
            imprimir_entradas("Léxico (todas las versiones)", Entradas);
        _ ->
            Vigentes = axi_lexico:en_fecha(Termino, Fecha) ++ axi_lexico:en_fecha(Normal, Fecha),
            imprimir_entradas("Significado el " ++ axi_lexico:completar_fecha(Fecha),
                              lists:usort(Vigentes))
    end,
    Senales = [S || S = #{transcripcion := T} <- axi_db:todos(senal),
                    lists:any(fun(Pal) -> string:find(Pal, Termino) =/= nomatch end,
                              string:lexemes(T, " "))],
    case Senales of
        [] -> ok;
        _ ->
            io:format("Señales donde aparece:~n"),
            [io:format("  día ~B ~ts: ~ts  (~ts)~n",
                       [D, V, T, axi_explicar:verificacion(Ve)])
             || #{dia := D, voz := V, transcripcion := T, verificacion := Ve} <- Senales]
    end,
    ok.

imprimir_entradas(Titulo, []) ->
    io:format("~ts: no hay entradas en Kethari ni en Ozh.~n", [Titulo]);
imprimir_entradas(Titulo, Entradas) ->
    io:format("~ts:~n", [Titulo]),
    lists:foreach(
      fun(#{lengua := L, palabra := P, significado := S, categoria := C,
            fuente := F, desde := D, hasta := H}) ->
              Hasta = case H of vigente -> "vigente"; _ -> "hasta " ++ H end,
              io:format("  ~-8ts ~-8ts = «~ts» (~ts) | fuente: ~ts | desde ~ts, ~ts~n",
                        [axi_explicar:lengua(L), P, S, C, F, D, Hasta])
      end, Entradas).

%% ------------------------------------------------------------
%% senales
%% ------------------------------------------------------------
senales() ->
    Ss = axi_db:todos(senal),
    io:format("~B señal(es) guardadas~n", [length(Ss)]),
    [io:format("  día ~2B ~-11ts ~-30ts ~ts~n   -> ~ts~n",
               [D, V, T, S, axi_explicar:verificacion(Ve)])
     || #{dia := D, voz := V, transcripcion := T, salida := S, verificacion := Ve} <- Ss],
    ok.

%% Convierte argumentos recibidos como bytes UTF-8 a caracteres Unicode.
texto_unicode(A) ->
    case lists:all(fun(C) -> C < 256 end, A) of
        true ->
            case unicode:characters_to_list(list_to_binary(A), utf8) of
                L when is_list(L) -> L;
                _ -> A
            end;
        false -> A
    end.