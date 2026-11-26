-module(corrector).
-export([distancia/2, corregir/1, corregir/2, cargar_vocabulario/1]).

% Corrige una palabra con el vocabulario guardado en la base de datos.
% Una palabra es válida si está en el vocabulario o si el analizador
% morfológico la reconoce como forma de un verbo conocido. 
% 
% Las palabras válidas nunca se cambian.
corregir(PalabraOriginal) ->
    % Convierte la palabra a minúsculas y elimina los espacios al inicio y al final.
    Palabra = string:lowercase(string:trim(PalabraOriginal)),
    
    % Obtiene el vocabulario guardado en la base de datos.
    Vocabulario = axi_lexico:vocabulario(),

    % Comprueba si la palabra existe en el vocabulario o si es un verbo válido.
    case lists:member(Palabra, Vocabulario) orelse es_verbo(Palabra) of
        true -> {correcta, Palabra};
        false -> buscar_correccion(Palabra, Vocabulario ++ morfologia:formas_conocidas())
    end.

% Comprueba si una palabra es reconocida como una forma verbal.
es_verbo(Palabra) ->

    % Envía la palabra al analizador morfológico para comprobar si puede
    % identificarla como una forma verbal válida.
    case morfologia:analizar(Palabra) of
        % Si el análisis devuelve una respuesta con la estructura {ok, ...},
        % significa que la palabra fue reconocida correctamente.
        {ok, _} -> true;

        % Si devuelve cualquier otro resultado, la palabra no se reconoce
        % como una forma verbal válida.
        _ -> false
    end.

% Lee el archivo que contiene el vocabulario en español que se estableció para el corrector ortográfico.
cargar_vocabulario(Archivo) ->
    % Intenta abrir y leer el contenido del archivo indicado.
    case file:read_file(Archivo) of
        {ok, Binario} ->
            % Convierte el contenido binario del archivo en una lista de caracteres.
            Texto = unicode:characters_to_list(Binario),

            % Separa el vocabulario del archivo por líneas.
            Lineas = string:split(Texto, "\n", all),

            % Elimina las líneas vacías y los comentarios.
            % También convierte las palabras a minúsculas y toma únicamente
            % el primer campo de cada línea, que corresponde a la palabra.
            % Cada línea es "palabra|categoria|rasgos": se toma la palabra.
            Palabras = [string:lowercase(string:trim(hd(string:split(L, "|")))) || L <- Lineas,
                        string:trim(L) =/= "",
                        hd(string:trim(L)) =/= $#],
            
            % Elimina las palabras duplicadas y ordena el vocabulario.
            {ok, lists:usort(Palabras)};
        Error ->
            % Devuelve error si no se puede leer el archivo.
            Error
    end.

% Comprueba si una palabra existe en el vocabulario recibido como parámetro.
corregir(PalabraOriginal, Vocabulario) ->
    % Normaliza la palabra que se desea comprobar, convirtiéndola a minúsculas
    % y eliminando los espacios que pueda tener en los extremos.
    Palabra = string:lowercase(string:trim(PalabraOriginal)),
    
    % Recorre el vocabulario recibido y aplica la misma normalización
    % a cada una de sus palabras para evitar diferencias por mayúsculas
    % o espacios demás.
    VocabularioLimpio =
        [string:lowercase(string:trim(P)) || P <- Vocabulario],
    
    % Verifica si la palabra se encuentra en el vocabulario.
    case lists:member(Palabra, VocabularioLimpio) of
        % Si existe, devuelve una tupla indicando que la palabra es correcta.
        true ->
            {correcta, Palabra};

        % Si no existe, envía la palabra a buscar una posible corrección dentro del vocabulario recibido.
        false ->
            buscar_correccion(Palabra, VocabularioLimpio)
    end.

% Caso base de la búsqueda de correcciones.
%
% Se ejecuta cuando el vocabulario está vacío y no existen palabras
% con las cuales comparar la palabra recibida.
% En esta situación no es posible tener una corrección.
buscar_correccion(_Palabra, []) ->
    {desconocida, _Palabra};

% Busca la palabra del vocabulario que más se parece a la original.
buscar_correccion(Palabra, Vocabulario) ->
    {_Mejor, Distancia} =
        buscar_mejor(Palabra, Vocabulario, {"", 100000}),

    % Establece la distancia máxima permitida para aceptar una corrección.
    % Las palabras de menos de 4 letras no se corrigen: cambiar "ni" por
    % "no" o "su" por "tu" cambiaría el sentido del mensaje.
    Largo = length(string:to_graphemes(Palabra)),
    Limite = case Largo < 4 of

        % Para palabras cortas, el límite es cero.
        true -> 0;

        % Para las demás palabras, el límite corresponde a un tercio
        % de su longitud, con un mínimo de una operación.
        false -> max(1, Largo div 3)
    end,

    % Todas las palabras que quedan a la distancia mínima.
    Empatadas = lists:usort([C || C <- Vocabulario, distancia(Palabra, C) =:= Distancia]),

    % Si hay una sola candidata dentro del límite, se corrige.
    % Si hay empate se desempata y si aun así quedan
    % varias, no se adivina: se informa.
    case {Distancia =< Limite, desempatar(Palabra, Empatadas)} of
        
        % Si la distancia es aceptable y queda una candidata,
        % devuelve esa palabra como corrección.
        {true, [Unica]} -> {corregida, Unica};

        % Si la distancia es aceptable, pero quedan varias candidatas,
        % se informa que no existe una única corrección.
        {true, Varias} -> {ambigua, Palabra, Varias};

        % Si la distancia supera el límite permitido, no propone una corrección.
        {false, _} -> {desconocida, Palabra}
    end.

% Desempate entre candidatas a la misma distancia:
%  1. La que termina con la misma letra (en español la última letra
%     marca plural o persona: "llegn" -> "llegan", no "llego");
%  2. La que tiene el mismo largo (error de una letra cambiada:
%     "navez" -> "naves").
desempatar(_Palabra, [Unica]) -> [Unica];

% Aplica los criterios de desempate cuando existen varias candidatas.
desempatar(Palabra, Candidatas) ->
    MismaFinal = [C || C <- Candidatas, lists:last(C) =:= lists:last(Palabra)],
    MismoLargo = [C || C <- Candidatas, length(C) =:= length(Palabra)],
    case {MismaFinal, MismoLargo} of
        {[Una], _} -> [Una];
        {[], [Una]} -> [Una];
        {[_, _ | _], _} -> filtrar_largo(Palabra, MismaFinal);
        _ -> Candidatas
    end.

% Filtra una lista de palabras candidatas utilizando la longitud
% de la palabra original como criterio de comparación.
filtrar_largo(Palabra, Candidatas) ->

    % Obtiene las candidatas que tienen la misma longitud que la palabra original.
    case [C || C <- Candidatas, length(C) =:= length(Palabra)] of
        [Una] -> [Una];
        _ -> Candidatas
    end.

% Devuelve la mejor coincidencia cuando termina de recorrer el vocabulario.
buscar_mejor(_Palabra, [], Mejor) ->
    Mejor;

% Compara la palabra original con cada candidata del vocabulario.
buscar_mejor(Palabra, [Candidata | Resto], {MejorPalabra, MejorDistancia}) ->
    D = distancia(Palabra, Candidata),

    % Compara la distancia actual con la menor distancia encontrada.
    case D < MejorDistancia of
        true -> buscar_mejor(Palabra, Resto, {Candidata, D});
        false -> buscar_mejor(Palabra, Resto, {MejorPalabra, MejorDistancia})
    end.

% Calcula la distancia de Levenshtein entre dos palabras.
% Esta medida permite determinar cuántas operaciones de edición se necesitan
% para transformar una palabra en otra.
distancia(A, B) ->
    % Convierte ambas palabras en listas de caracteres.
    ListaA = string:to_graphemes(A),
    ListaB = string:to_graphemes(B),

    % Inicializa la primera fila de la matriz de comparación.
    FilaInicial = lists:seq(0, length(ListaB)),

    % Calcula las filas necesarias para obtener la distancia.
    FilaFinal = calcular_filas(ListaA, ListaB, FilaInicial, 1),
    lists:last(FilaFinal).

% Finaliza el cálculo cuando no quedan caracteres por comparar.
calcular_filas([], _B, Fila, _Indice) ->
    Fila;

% Calcula una nueva fila por cada carácter de la primera palabra.
calcular_filas([Caracter | Resto], B, FilaAnterior, Indice) ->
    FilaNueva = calcular_columnas(B, Caracter, FilaAnterior, [Indice], 1),
    calcular_filas(Resto, B, FilaNueva, Indice + 1).

% Finaliza el cálculo cuando no quedan caracteres en la segunda palabra.
calcular_columnas([], _Caracter, _Anterior, Acumulado, _Columna) ->
    lists:reverse(Acumulado);

% Calcula los costos de inserción, eliminación y sustitución.
calcular_columnas([Otro | Resto], Caracter, Anterior, Acumulado, Columna) ->
    Insercion = hd(Acumulado) + 1,
    Eliminacion = lists:nth(Columna + 1, Anterior) + 1,

    % Asigna un costo de cero si los caracteres son iguales.
    Costo = case Caracter =:= Otro of true -> 0; false -> 1 end,
    Sustitucion = lists:nth(Columna, Anterior) + Costo,
    
    % Selecciona el menor costo de las tres operaciones.
    Valor = min(Insercion, min(Eliminacion, Sustitucion)),
    calcular_columnas(Resto, Caracter, Anterior,
                      [Valor | Acumulado], Columna + 1).
