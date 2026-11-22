-module(axi_db).

% Funciones que pueden utilizar otros módulos del proyecto.
-export([iniciar/0, guardar_senal/1, aplicar_correccion/1, historial/0,
         historial/1, buscar_palabra/1, registrar_pregunta/1, cerrar/0]).

% Define el nombre de la tabla donde se almacenarán los eventos.
% La tabla se llama axi_eventos.
-define(TABLA, axi_eventos).


% ============================================================
% 1. INICIALIZAR LA BASE DE DATOS
% ============================================================

% Abre o crea el archivo DETS donde se almacenarán los datos.
iniciar() ->
    case dets:open_file(?TABLA, [{file, "data/axios.dets"},
                                 {type, set}, {auto_save, 1000}]) of

        % Si se abre correctamente, devuelve ok.
        {ok, ?TABLA} -> ok;

        % Si la base de datos ya estaba abierta, también considera
        % que la inicialización fue exitosa.
        {error, {already_started, ?TABLA}} -> ok;

        % Si ocurre otro error, devuelve la información del problema.
        Error -> Error
    end.


% ============================================================
% 2. GUARDAR SEÑALES
% ============================================================

% Recibe una señal procesada y organiza sus datos como un evento.
guardar_senal(Senal) ->

    % Extrae los datos del mapa de la señal:
    % día, voz, transcripción original y salida del decodificador.
    % También agrega la fecha y hora del registro.
    evento_versionado({senal, maps:get(dia, Senal), maps:get(voz, Senal),
                       maps:get(transcripcion_original, Senal),
                       maps:get(salida_decodificador, Senal), timestamp()}).


% ============================================================
% 3. APLICAR CORRECCIONES
% ============================================================

% Recibe una corrección y comprueba a qué lengua pertenece.
aplicar_correccion(C) ->
    case maps:get(lengua, C) of

        % Solo acepta correcciones para las lenguas kethari y ozh.
        Lengua when Lengua =:= "kethari"; Lengua =:= "ozh" ->

            % Organiza la corrección con la palabra,
            % su significado anterior y su nuevo significado.
            evento_versionado({correccion, Lengua, maps:get(palabra, C),
                               maps:get(significado_anterior, C),
                               maps:get(significado_nuevo, C)});

        % Si la lengua no está permitida, devuelve un error.
        Otra -> {error, {lengua_no_valida, Otra}}
    end.


% ============================================================
% 4. REGISTRAR PREGUNTAS
% ============================================================

% Guarda una pregunta como un evento en la base de datos.
% Agrega la fecha y hora en que se registra.
registrar_pregunta(Datos) ->
    evento({pregunta, timestamp(), Datos}).


% ============================================================
% 5. REGISTRAR EVENTOS
% ============================================================

% Recibe un dato, inicializa la base de datos y lo almacena.
evento(Dato) ->
    case iniciar() of

        % Si la base de datos está lista, intenta insertar el evento.
        ok -> insertar_unico(Dato);

        % Si no se pudo inicializar, devuelve el error.
        Error -> Error
    end.


% Guarda eventos evitando registrar información repetida.
evento_versionado(Dato) ->
    case iniciar() of

        ok ->

            % Comprueba si el evento ya existe en la base de datos.
            case existe_evento(Dato) of

                % Si ya existe, no vuelve a guardarlo.
                true -> ok;

                false ->

                    % Si es una corrección, le agrega una fecha
                    % para conservar el momento en que se realizó.
                    % Los demás eventos se guardan sin modificar.
                    Persistido = case Dato of
                        {correccion, _, _, _, _} -> append_fecha(Dato);
                        _ -> Dato
                    end,

                    % Inserta el evento en la base de datos.
                    insertar_unico(Persistido)
            end;

        % Si falla la inicialización, devuelve el error.
        Error -> Error
    end.


% ============================================================
% 6. AGREGAR FECHA A LAS CORRECCIONES
% ============================================================

% Recibe una corrección y agrega la fecha y hora del registro.
% Esto permite conservar el historial de los cambios.
append_fecha({correccion, Lengua, Palabra, Anterior, Nuevo}) ->
    {correccion, Lengua, Palabra, Anterior, Nuevo, timestamp()}.


% ============================================================
% 7. COMPROBAR SI UN EVENTO YA EXISTE
% ============================================================

% Recorre todos los registros de la tabla DETS para comprobar
% si existe un evento equivalente al que se quiere guardar.
existe_evento(Dato) ->
    dets:foldl(fun({_Id, Existente}, Encontrado) ->

                       % Si ya se encontró una coincidencia, la conserva.
                       % Si no, compara el evento actual con el existente.
                       Encontrado orelse equivalente(Dato, Existente)

               end, false, ?TABLA).


% Compara dos correcciones sin tener en cuenta la fecha.
% Así evita guardar varias veces la misma corrección.
equivalente({correccion, L, P, A, N}, {correccion, L, P, A, N, _}) -> true;


% Compara dos señales utilizando sus datos principales,
% sin importar la fecha en que fueron registradas.
equivalente({senal, D, V, T, S, _}, {senal, D, V, T, S, _}) -> true;


% También permite comparar una señal nueva con una señal
% almacenada en un formato anterior que no tiene fecha.
equivalente({senal, D, V, T, S, _}, {senal, D, V, T, S}) -> true;


% Si los dos eventos son exactamente iguales, son equivalentes.
equivalente(Dato, Dato) -> true;

% Si no coincide ninguno de los casos anteriores, no son equivalentes.
equivalente(_, _) -> false.


% ============================================================
% 8. INSERTAR EVENTOS EN DETS
% ============================================================

% Inserta un evento utilizando un identificador único.
insertar_unico(Dato) ->

    % Genera un identificador basado en el tiempo en microsegundos.
    Id = erlang:system_time(microsecond),

    % Intenta insertar el identificador y el evento en DETS.
    % insert_new evita reemplazar un registro con el mismo identificador.
    case dets:insert_new(?TABLA, {Id, Dato}) of

        % Si se insertó correctamente, sincroniza los datos en disco.
        true -> dets:sync(?TABLA);

        % Si el identificador ya existe, genera otro e intenta nuevamente.
        false -> insertar_unico(Dato)
    end.


% ============================================================
% 9. CONSULTAR TODO EL HISTORIAL
% ============================================================

% Obtiene todos los eventos almacenados en la base de datos.
historial() ->
    case iniciar() of

        ok ->

            % Recorre la tabla DETS y reúne todos los eventos en una lista.
            Eventos = dets:foldl(fun({_Id, D}, A) -> [D | A] end, [], ?TABLA),

            % Ordena los eventos según su fecha y devuelve el resultado.
            {ok, lists:sort(fun(A, B) -> fecha_evento(A) < fecha_evento(B) end,
                            Eventos)};

        % Si ocurre un error al inicializar, lo devuelve.
        Error -> Error
    end.


% ============================================================
% 10. CONSULTAR EL HISTORIAL DESDE UNA FECHA
% ============================================================

% Recibe una fecha como lista de caracteres.
historial(Desde) when is_list(Desde) ->
    case historial() of

        {ok, Eventos} ->

            % Filtra los eventos y conserva únicamente aquellos
            % cuya fecha sea igual o posterior a la indicada.
            {ok, lists:sort([E || E <- Eventos, fecha_evento(E) >= Desde])};

        % Si no se puede consultar el historial, devuelve el error.
        Error -> Error
    end.


% ============================================================
% 11. OBTENER LA FECHA DE CADA EVENTO
% ============================================================

% Obtiene la fecha de una corrección.
fecha_evento({correccion, _, _, _, _, Fecha}) -> Fecha;

% Obtiene la fecha de una señal.
fecha_evento({senal, _, _, _, _, Fecha}) -> Fecha;

% Obtiene la fecha de una pregunta.
fecha_evento({pregunta, Fecha, _}) -> Fecha;

% Si el evento no tiene fecha, devuelve una fecha inicial
% para ubicarlo al comienzo cuando se ordena.
fecha_evento(_) -> "0000-00-00".


% ============================================================
% 12. BUSCAR UNA PALABRA EN EL LÉXICO
% ============================================================

% Recibe un término y busca coincidencias en el archivo lexico.txt.
buscar_palabra(Termino) ->

    % Intenta leer el archivo del léxico.
    case file:read_file("data/lexico.txt") of

        {ok, Bin} ->

            % Convierte el contenido del archivo a caracteres.
            % Después separa el contenido en líneas.
            Lineas = string:split(unicode:characters_to_list(Bin), "\n", all),

            % Separa cada línea por el símbolo |.
            % También elimina las líneas vacías y los comentarios.
            Filtradas = [string:split(string:trim(L), "|", all) || L <- Lineas,
                         string:trim(L) =/= "", hd(string:trim(L)) =/= $#],

            % Conserva las filas que contienen el término buscado.
            Encontradas = [F || F <- Filtradas, contiene(F, Termino)],

            % Aplica las correcciones registradas en el historial
            % antes de devolver los resultados.
            {ok, aplicar_correcciones(Termino, Encontradas)};

        % Si no se puede leer el archivo, devuelve el error.
        Error -> Error
    end.


% ============================================================
% 13. APLICAR CORRECCIONES DEL HISTORIAL AL LÉXICO
% ============================================================

% Recibe el término buscado y las filas encontradas en el léxico.
aplicar_correcciones(Termino, Filas) ->
    case historial() of

        {ok, Eventos} ->

            % Busca las correcciones relacionadas con el término.
            % Solo considera las correcciones que tienen fecha.
            Cambios = lists:sort(
                [Cambio || Cambio = {correccion, _, Palabra, _, _, _} <- Eventos,
                           correccion_relevante(Palabra, Termino, Filas)]),

            % Invierte los cambios para revisar primero el más reciente.
            case lists:reverse(Cambios) of

                % Si encuentra una corrección, obtiene su nuevo significado.
                [{correccion, Lengua, Palabra, _Anterior, Nuevo, Fecha} | _] ->

                    % Construye un registro con el significado vigente.
                    Vigente = {significado_vigente, Lengua, Palabra, Nuevo, Fecha},

                    % Elimina de los resultados las filas que contienen
                    % la palabra corregida, para evitar mostrar el dato viejo.
                    FilasVigentes = [Fila || Fila <- Filas,
                                             not contiene(Fila, Palabra)],

                    % Devuelve el significado actualizado junto con
                    % las demás filas que no fueron modificadas.
                    [Vigente | FilasVigentes];

                % Si no hay correcciones relacionadas, conserva el léxico original.
                [] -> Filas
            end;

        % Si falla la consulta del historial, devuelve las filas originales.
        _ -> Filas
    end.


% ============================================================
% 14. COMPROBAR SI UNA CORRECCIÓN ESTÁ RELACIONADA
% ============================================================

% Comprueba si la palabra corregida es igual al término buscado.
% También comprueba si aparece dentro de alguna fila del léxico.
correccion_relevante(Palabra, Termino, Filas) ->
    string:lowercase(Palabra) =:= string:lowercase(Termino) orelse
        lists:any(fun(Fila) -> contiene(Fila, Palabra) end, Filas).


% ============================================================
% 15. BUSCAR COINCIDENCIAS EN UNA FILA
% ============================================================

% Recorre los elementos de una fila y compara cada uno con el término.
% Convierte ambos a minúsculas para evitar diferencias entre mayúsculas
% y minúsculas.
contiene([E | R], T) ->
    case string:lowercase(E) =:= string:lowercase(T) of

        % Si encuentra una coincidencia, devuelve true.
        true -> true;

        % Si no coincide, continúa revisando los demás elementos.
        false -> contiene(R, T)
    end;

% Si ya no quedan elementos y no encontró coincidencias, devuelve false.
contiene([], _) -> false.


% ============================================================
% 16. GENERAR FECHA Y HORA
% ============================================================

% Obtiene la fecha y hora actual del sistema.
% Convierte el tiempo a formato RFC3339 y utiliza UTC (Z).
timestamp() ->
    calendar:system_time_to_rfc3339(erlang:system_time(second),
                                    [{unit, second}, {offset, "Z"}]).


% ============================================================
% 17. CERRAR LA BASE DE DATOS
% ============================================================

% Cierra la tabla DETS cuando ya no se necesita utilizar.
cerrar() ->
    dets:close(?TABLA).
