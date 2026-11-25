%% ============================================================
%% axi_db: la base de datos del proyecto.
%%
%% Usamos DETS, que es como una tabla de Erlang pero guardada en un
%% archivo del disco (así no se pierde nada al cerrar el programa).
%%
%% La tabla es de tipo "bag": eso quiere decir que una misma clave
%% puede tener varios registros. Lo usamos así: la clave es el TIPO
%% de dato y cada registro es {Tipo, Datos}, donde Datos es un mapa.
%%
%% Los tipos que guardamos son:
%%
%%   meta          info de cuándo se creó la base
%%   lexico        una palabra alienígena, qué significa y desde/hasta cuándo vale
%%   vocab_es      una palabra del español
%%   verbo_es      un verbo en infinitivo y si es transitivo o no
%%   morfo         una regla de morfología (irregulares o sufijos)
%%   numero_es     un número escrito en español
%%   numero_alien  un número en Kethari y en Ozh
%%   regla_alien   una regla gramatical alienígena (sufijos, partículas...)
%%   regla_es      reglas del español (por ejemplo, cuando no hay sujeto)
%%   senal         una señal que nos llegó
%%   correccion    una corrección que vino del manual
%%   pregunta      una pregunta que ya tradujimos (para el historial)
%%
%% ============================================================
-module(axi_db).

%% Funciones que pueden usar los otros módulos
-export([abrir/0, iniciar/0, usar/1, archivo/0, reiniciar/0, cerrar/0,
         todos/1, insertar/2, insertar_directo/2, reemplazar/3,
         ahora/0, nuevo_id/0]).

%% Nombre interno de la tabla y archivo que se usa si no decimos otro
-define(TABLA, axios_db).
-define(ARCHIVO_POR_DEFECTO, "data/axios.dets").

%% ------------------------------------------------------------
%% ¿Qué archivo estamos usando?
%% Normalmente es data/axios.dets, pero en las pruebas usamos otro
%% para no dañar la base de verdad.
%% ------------------------------------------------------------

%% Devuelve el archivo actual. Lo guardamos en persistent_term, que es
%% como una variable global de Erlang. Si no hay nada guardado,
%% devuelve el archivo por defecto.
archivo() ->
    persistent_term:get({axios, archivo_db}, ?ARCHIVO_POR_DEFECTO).

%% Cambia el archivo que se va a usar. Primero cerramos la tabla
%% que esté abierta, si no seguiría escribiendo en el archivo viejo.
usar(Archivo) ->
    cerrar(),
    persistent_term:put({axios, archivo_db}, Archivo),
    ok.

%% ------------------------------------------------------------
%% Abrir la base de datos.
%% Si está vacía (no tiene el registro "meta"), la llenamos con los
%% datos del manual v0.7. De eso se encarga axi_semillas, que es
%% nuestro "script que crea la base de datos".
%% ------------------------------------------------------------
abrir() ->
    case abrir_tabla() of
        ok ->
            %% Revisamos si ya existe el registro meta
            case dets:lookup(?TABLA, meta) of
                [] -> axi_semillas:cargar_manual();  %% vacía: la llenamos
                _ -> ok                              %% ya tenía datos
            end;
        Error -> Error
    end.

%% Antes esta función se llamaba iniciar(). La cambiamos a abrir(),
%% pero la dejamos para que no se dañen los módulos que todavía
%% llaman a axi_db:iniciar(). Hace exactamente lo mismo que abrir().
iniciar() -> abrir().

%% Abre el archivo DETS, pero solo si no está abierto ya.
%% dets:info devuelve undefined cuando la tabla no está abierta.
abrir_tabla() ->
    case dets:info(?TABLA) of
        undefined ->
            Archivo = archivo(),
            %% Crea la carpeta "data/" si no existe
            ok = filelib:ensure_dir(Archivo),
            case dets:open_file(?TABLA, [{file, Archivo}, {type, bag}]) of
                {ok, ?TABLA} -> ok;
                Error -> Error
            end;
        _ -> ok  %% ya estaba abierta, no hacemos nada
    end.

%% Borra TODO lo que hay en la base y la vuelve a crear desde el manual.
%% Ojo: esto no se puede deshacer.
reiniciar() ->
    ok = abrir_tabla(),
    ok = dets:delete_all_objects(?TABLA),
    abrir().  %% como quedó vacía, abrir() vuelve a cargar el manual

%% Cierra la tabla si está abierta (si no, no pasa nada).
cerrar() ->
    case dets:info(?TABLA) of
        undefined -> ok;
        _ -> _ = dets:close(?TABLA), ok
    end.

%% ------------------------------------------------------------
%% Operaciones básicas: leer, insertar y reemplazar
%% ------------------------------------------------------------

%% Devuelve todos los registros de un tipo (por ejemplo todos(lexico)).
%% DETS no garantiza el orden, así que los ordenamos por su id para
%% que salgan en el orden en que los insertamos.
todos(Tipo) ->
    ok = abrir(),
    Datos = [D || {_, D} <- dets:lookup(?TABLA, Tipo)],
    lists:sort(fun(A, B) -> orden(A) =< orden(B) end, Datos).

%% Saca el id de un registro para poder ordenarlo.
%% Si el registro no tiene id, le ponemos 0 (queda de primero).
orden(#{id := Id}) -> Id;
orden(_) -> 0.

%% Inserta un registro nuevo. Primero se asegura de que la base
%% esté abierta y con el manual cargado.
insertar(Tipo, Datos) ->
    ok = abrir(),
    insertar_directo(Tipo, Datos).

%% Inserta sin revisar si el manual ya está cargado.
%% La usa axi_semillas mientras carga el manual: si llamara a abrir()
%% se quedaría en un ciclo, porque abrir() vería la base vacía y
%% volvería a llamar a cargar_manual().
%% dets:sync obliga a escribir en el disco de una vez.
insertar_directo(Tipo, Datos) ->
    ok = abrir_tabla(),
    ok = dets:insert(?TABLA, {Tipo, Datos}),
    dets:sync(?TABLA).

%% Cambia un registro viejo por uno nuevo.
%% Como la tabla es bag, no hay "actualizar": toca borrar el viejo
%% y meter el nuevo. Lo usamos por ejemplo cuando llega una corrección
%% y hay que cerrar la vigencia de una palabra.
reemplazar(Tipo, Viejo, Nuevo) ->
    ok = abrir(),
    ok = dets:delete_object(?TABLA, {Tipo, Viejo}),
    ok = dets:insert(?TABLA, {Tipo, Nuevo}),
    dets:sync(?TABLA).

%% ------------------------------------------------------------
%% Fechas e identificadores
%% ------------------------------------------------------------

%% Devuelve la fecha y hora actual como texto: "AAAA-MM-DD HH:MM:SS".
%% El truco de este formato es que se puede comparar como texto:
%% "2026-01-05" < "2026-11-25" da lo mismo que comparar las fechas.
%% El ~2..0B rellena con ceros a la izquierda (5 -> "05").
ahora() ->
    {{A, M, D}, {H, Mi, S}} = calendar:local_time(),
    lists:flatten(io_lib:format("~4..0B-~2..0B-~2..0B ~2..0B:~2..0B:~2..0B",
                                [A, M, D, H, Mi, S])).

%% Genera un id que siempre va creciendo, así sabemos qué llegó primero.
%% Usamos la hora en microsegundos y le sumamos un entero único por si
%% dos registros se crean en el mismo microsegundo.
nuevo_id() ->
    erlang:system_time(microsecond) + erlang:unique_integer([positive, monotonic]).