-module(parser_es).
-export([analizar/1]).

%% Parser descendente para la gramática documentada en docs/BNF.md.
% Se encarga de analizar una oración en español y obtener su estructura.

% Es la función principal que recibe un texto, lo normaliza y comienza a analizarlo.
analizar(Texto) ->
    Normalizada = normalizador:normalizar(Texto),

    % Envía el texto al analizador léxico para obtener los tokens.
    case lexer_es:analizar(Normalizada) of
        {ok, Tokens} ->
            % Extrae las palabras y los números encontrados en los tokens.
            Palabras = [P || {palabra, P, _} <- Tokens] ++
                       [N || {numero, N, _} <- Tokens],
            signos_pregunta(Texto, Tokens, Palabras);
        Error -> Error
    end.

% Esta función verifica si el texto contiene signos de interrogación y corrige las palabras.
signos_pregunta(Texto, Tokens, Palabras) ->

    % Comprueba si existe el signo de apertura o cierre de pregunta.
    EsPregunta = lists:member($?, Texto) orelse lists:member($¿, Texto),
    
    % Intenta corregir las palabras antes de analizar la gramática.
    case corregir_palabras(Palabras, []) of
        {ok, Corregidas} -> analizar_gramatica(Texto, Tokens, Corregidas,
                                              EsPregunta);
        Error -> Error
    end.

% Esta función recorre las palabras para comprobarlas y corregirlas.
corregir_palabras([], Acum) -> {ok, lists:reverse(Acum)};
corregir_palabras([P | R], Acum) ->

    % Los números no necesitan pasar por el corrector ortográfico.
    case es_numero(P) of
        true -> corregir_palabras(R, [P | Acum]);
        false ->
            % Comprueba si la palabra está correcta o necesita corrección.
            case corrector:corregir(P) of
                {correcta, C} -> corregir_palabras(R, [C | Acum]);
                {corregida, C} -> corregir_palabras(R, [C | Acum]);
                {desconocida, _} -> {error, {palabra_desconocida, P}};
                Error -> {error, {error_corrector, P, Error}}
            end
    end.

% Esta función realiza el análisis gramatical y construye la estructura de la oración.
analizar_gramatica(Texto, Tokens, Palabras0, EsPregunta0) ->

    % Identifica si la oración contiene una palabra interrogativa.
    {Interrogativo, RolInterrogativo, Palabras1} = sacar_interrogativo(Palabras0),
    
    % Determina si el texto es una pregunta.
    EsPregunta = EsPregunta0 orelse Interrogativo =/= undefined,
    
    % Identifica y elimina la negación, si existe.
    {Negada, Palabras2} = sacar_negacion(Palabras1),

    % Busca el verbo dentro de las palabras.
    case encontrar_verbo(Palabras2) of
        {ok, Forma, Verbo, Prefijo, Infinitivo} ->

            % Intenta identificar primero un sujeto mediante un pronombre.
            {SujetoPronombre, RestoPronombres} = sacar_sujeto(Palabras2, Forma),
            
            % Si no encuentra un pronombre, intenta identificar un sujeto nominal.
            {SujetoExplicito, Palabras3} = case SujetoPronombre of
                undefined -> sacar_sujeto_nominal(RestoPronombres, Forma, Infinitivo,
                                                  Verbo, Interrogativo,
                                                  RolInterrogativo);
                _ -> {SujetoPronombre, RestoPronombres}
            end,

            VerboIR = ajustar_verbo(Verbo, SujetoExplicito, Interrogativo,
                                    RolInterrogativo),
            Sujeto = sujeto_final(SujetoExplicito, VerboIR, Interrogativo,
                                  RolInterrogativo),
            
            % Analiza el complemento de la oración.
            case complemento(Palabras3, Forma, Infinitivo) of
                {ok, Complemento, Posesion} ->
                    {ok, #{tipo => case EsPregunta of true -> pregunta;
                                              false -> enunciado end,
                           interrogativo => Interrogativo,
                           rol_interrogativo => RolInterrogativo,
                           sujeto => Sujeto,
                           sujeto_explicito => SujetoExplicito =/= undefined,
                           negacion => Negada,
                           verbo => VerboIR,
                           forma_verbal => Forma,
                           infinitivo_futuro => Infinitivo,
                           prefijo_ir => Prefijo,
                           complemento => Complemento,
                           posesion => Posesion,
                           tokens => Tokens,
                           texto_normalizado => normalizador:normalizar(Texto)}};
                Error -> Error
            end;
        Error -> Error
    end.

% Esta función identifica las palabras interrogativas y la función que cumple en la oración.
sacar_interrogativo(["a", "quien" | R]) -> {"quien", objeto, R};

sacar_interrogativo([P | R]) ->

    % Comprueba si la primera palabra corresponde a un interrogativo conocido.
    case lists:member(P, ["que", "cuando", "donde", "cuantos", "quien"]) of
        true -> {P, case P of "quien" -> sujeto; "cuantos" -> cantidad;
                            _ -> objeto end, R};
        false -> {undefined, ninguno, [P | R]}
    end;
sacar_interrogativo([]) -> {undefined, ninguno, []}.

% Esta función busca la palabra "no" para determinar si la oración es negativa.
sacar_negacion(Palabras) ->
    case lists:member("no", Palabras) of
        true -> {true, lists:delete("no", Palabras)};
        false -> {false, Palabras}
    end.

% Esta función busca el verbo de la oración y reconoce algunas construcciones de futuro.
encontrar_verbo(Palabras) ->
    encontrar_verbo(Palabras, Palabras).

encontrar_verbo([], _Todo) -> {error, verbo_no_reconocido};

encontrar_verbo(["a", Inf | R], Todo) ->
    case morfologia:analizar(Inf) of
        {ok, _} -> encontrar_verbo(R, Todo);
        _ -> encontrar_verbo_regular("a", Inf, R, Todo)
    end;

encontrar_verbo([P | R], Todo) ->

    % Intenta analizar la palabra como una forma verbal.
    case morfologia:analizar(P) of
        {ok, Datos} ->
            case Datos of
                % Si el verbo es "ir" y está seguido de "a" más un infinitivo, se entiende como una construcción de futuro.
                #{raiz := "ir"} ->
                    case R of
                        ["a", Inf | _] ->
                            {ok, P, Datos#{raiz => infinitivo_objetivo(Inf),
                                           tiempo => futuro}, true, Inf};
                        _ -> {ok, P, Datos, false, undefined}
                    end;
                _ -> {ok, P, Datos, false, undefined}
            end;
            % Si la palabra no es un verbo, continúa buscando.
        _ -> encontrar_verbo(R, Todo)
    end.

% Esta función reconoce una construcción de futuro cuando aparece "a" seguida de un infinitivo.
encontrar_verbo_regular("a", Inf, R, _Todo) ->
    case listas_infinitivos() of
        {ok, Infinitivos} ->
            case lists:member(Inf, Infinitivos) of
                true ->
                    % Si el infinitivo está registrado, crea los datos del verbo.
                    Persona = tercera, Numero = singular,
                    {ok, Inf, #{raiz => Inf, persona => Persona,
                                numero => Numero, tiempo => futuro}, true, Inf};
                false -> encontrar_verbo(R, R)
            end;
        _ -> {error, verbo_no_reconocido}
    end.

% Esta función lee el archivo de verbos y devuelve los infinitivos registrados.
listas_infinitivos() ->
    case file:read_file("data/verbos_es.txt") of
        % Divide el contenido por líneas y elimina espacios sobrantes, además, descarta las líneas vacías y los comentarios.
        {ok, B} -> {ok, [string:trim(L) || L <-
                            string:split(unicode:characters_to_list(B), "\n", all),
                            string:trim(L) =/= "", hd(string:trim(L)) =/= $#]};
        Error -> Error
    end.

% Esta función devuelve el infinitivo que se recibió sin realizar modificaciones.
infinitivo_objetivo(Inf) -> Inf.

% Esta función busca un pronombre personal que pueda funcionar como sujeto.
sacar_sujeto(Palabras, Forma) ->
    Pronombres = ["yo", "tu", "usted", "el", "ella", "nosotros", "nosotras",
                  "ustedes", "ellos", "ellas"],
    
    % Obtiene las palabras que aparecen antes del verbo.
    AntesDelVerbo = lists:takewhile(fun(P) -> P =/= Forma end, Palabras),
    
    % Filtra los pronombres que pueden funcionar como sujeto.
    Candidatos = [P || P <- Palabras, lists:member(P, Pronombres),
                        not es_posesivo_delante(P, Palabras),
                        (P =/= "el" orelse lists:member("el", AntesDelVerbo)
                         orelse es_pronombre_el(Palabras))],
    case Candidatos of
        [P | _] -> {P, lists:delete(P, Palabras)};
        [] -> {undefined, Palabras}
    end.

% Esta función busca un sujeto nominal cuando no se encontró un pronombre personal.
sacar_sujeto_nominal(Palabras, Forma, Infinitivo, Verbo, Interrogativo, Rol) ->
    
    % Obtiene la raíz del verbo
    Raiz = maps:get(raiz, Verbo),

    % Determina si el verbo pertenece a los casos tratados como intransitivos
    % o si forma parte de una construcción de futuro.
    Intransitivo = lists:member(Raiz, ["ser", "estar", "llegar", "venir"]) orelse
                   Infinitivo =/= undefined,
    case Intransitivo andalso not (Interrogativo =:= "quien" andalso Rol =:= sujeto) of
        false -> {undefined, Palabras};
        true ->
            % Busca palabras que puedan ser sustantivos.
            Nombres = [P || P <- Palabras, P =/= Forma,
                            not es_numero(P),
                            not lists:member(P, articulos_y_posesivos()),
                            es_sustantivo(P)],
            case Nombres of
                [NombreOriginal | _] ->

                    % Convierte el sustantivo a su forma singular.
                    Nombre = singularizar(NombreOriginal),

                    % Comprueba si aparece la palabra "reclamado" en alguna forma.
                    Reclamado = lists:member("reclamados", Palabras) orelse
                                lists:member("reclamadas", Palabras),
                    
                    % Construye el lema del sujeto.
                    Lema = case {Nombre, Reclamado} of
                        {"territorio", true} -> "territorio reclamado";
                        _ -> Nombre
                    end,

                    % Busca un número dentro de las palabras de la oración.
                    Numero = case [N || N <- Palabras, es_numero(N)] of
                        [N | _] -> list_to_integer(N);
                        [] -> undefined
                    end,

                    % Construye un mapa con la información del sujeto.
                    Sujeto = #{lema => Lema,
                               plural => es_plural(Nombre, Palabras),
                               numero => Numero,
                               posesion => posesivo_en(Palabras)},

                    % Elimina del resto de palabras los elementos que ya se utilizaron.
                    Restantes = [P || P <- Palabras, P =/= NombreOriginal,
                                      P =/= Forma,
                                      not lists:member(P, articulos_y_posesivos()),
                                      not es_numero(P),
                                      not es_adjetivo_reclamado(P)],
                    {Sujeto, Restantes};
                [] -> {undefined, Palabras}
            end
    end.

% Devuelve la lista de artículos y palabras posesivas que se deben identificar.
articulos_y_posesivos() ->
    ["el","la","los","las","un","una","unos","unas","tu","tus",
     "su","sus","mi","mis","nuestro","nuestra","nuestros","nuestras"].

% Comprueba si una palabra está registrada como sustantivo en el léxico.
es_sustantivo(P) ->
    case axi_lexico:buscar_es(singularizar(P)) of
        {ok, #{categoria := "sustantivo"}} -> true;
        _ -> false
    end.

% Comprueba si una palabra corresponde a alguna forma de "reclamado".
es_adjetivo_reclamado(P) ->
    lists:member(P, ["reclamado","reclamados","reclamada","reclamadas"]).

% Comprueba si "el" puede interpretarse como un pronombre personal.
es_pronombre_el(["es", "el", "un" | _]) -> true;
es_pronombre_el(["es", "el", "una" | _]) -> true;
es_pronombre_el(["esta", "el" ]) -> true;
es_pronombre_el(_) -> false.

% Comprueba si "tu", "tus", "su" o "sus" funcionan como posesivos.
es_posesivo_delante(P, Palabras) when P =:= "tu"; P =:= "tus";
                                      P =:= "su"; P =:= "sus" ->
    case siguiente_a(P, Palabras) of
        undefined -> false;
        Nombre ->
            % Comprueba si la palabra siguiente es un sustantivo.
            case axi_lexico:buscar_es(singularizar(Nombre)) of
                {ok, #{categoria := "sustantivo"}} -> true;
                _ -> false
            end
    end;
es_posesivo_delante(_, _) -> false.

% Busca una palabra en la lista y devuelve la palabra que aparece después.
siguiente_a(P, [P, N | _]) -> N;
siguiente_a(P, [_ | R]) -> siguiente_a(P, R);
siguiente_a(_, []) -> undefined.

% Determina el sujeto final cuando se trata de una pregunta con "quien".
sujeto_final(undefined, Verbo, "quien", sujeto) ->
    Verbo;

% Si no se encontró un sujeto, conserva el verbo como referencia.
sujeto_final(undefined, Verbo, _Interrogativo, _Rol) -> Verbo;

% Si existe un sujeto, lo devuelve.
sujeto_final(P, _Verbo, _Interrogativo, _Rol) -> P.

% Ajusta algunos datos del verbo cuando la pregunta utiliza "quien" como sujeto.
ajustar_verbo(Verbo, undefined, "quien", sujeto) ->
    case Verbo of
        % Modifica los datos cuando el verbo está en primera persona,
        % singular y presente.
        #{persona := primera, numero := singular, tiempo := presente} ->
            Verbo#{persona => tercera, numero => singular, tiempo => pasado};
        _ -> Verbo
    end;
ajustar_verbo(Verbo, _Sujeto, _Interrogativo, _Rol) -> Verbo.

% Analiza las palabras restantes para identificar el complemento de la oración.
complemento(Palabras, Forma, Infinitivo) ->

    % Define las palabras que deben excluirse del complemento.
    Excluir = [Forma] ++ case Infinitivo of undefined -> []; I -> [I] end,
    
    % Elimina verbos, pronombres, artículos y otras palabras que no forman
    % parte del sustantivo que se busca como complemento.
    Contenido = [P || P <- Palabras, not lists:member(P, Excluir),
        not lists:member(P, ["yo","tu","usted","el","ella","nosotros",
            "nosotras","ustedes","ellos","ellas","a","el","la","los",
            "las","un","una","unos","unas","no","que","cuando",
            "donde","cuantos","quien","tu","tus","nuestro","nuestra","nuestros",
            "nuestras","mi","mis","su","sus"])],
    
    % Obtiene el primer número encontrado, si existe.
    Numero = case [N || N <- Contenido, es_numero(N)] of
        [N | _] -> list_to_integer(N);
        [] -> undefined
    end,

    % Comprueba si aparece alguna forma del adjetivo "reclamado".
    Reclamado = lists:any(fun(P) -> lists:member(P, ["reclamado", "reclamados",
                                                     "reclamada", "reclamadas"])
                          end, Contenido),
    
    % Convierte los sustantivos a singular y elimina los adjetivos identificados.
    Nombres0 = [singularizar(P) || P <- Contenido, not es_numero(P),
                                      P =/= "reclamado", P =/= "reclamados",
                                      P =/= "reclamada", P =/= "reclamadas"],
    
    % Une "territorio" y "reclamado" cuando aparecen juntos.
    Nombres = case {Nombres0, Reclamado} of
        {["territorio" | R], true} -> ["territorio reclamado" | R];
        _ -> Nombres0
    end,
    case Nombres of

        % Si no hay sustantivos, devuelve un complemento indefinido.
        [] -> {ok, undefined, posesivo_en(Palabras)};
        [Nombre | _] ->

            % Comprueba que el nombre esté registrado en el léxico.
            case axi_lexico:buscar_es(Nombre) of
                {ok, #{categoria := "sustantivo"}} ->
                    {ok, #{lema => Nombre, numero => Numero,
                           plural => es_plural(Nombre, Palabras)}, posesivo_en(Palabras)};
                
                % Devuelve un error si la palabra existe, pero no es sustantivo.
                {ok, _} -> {error, {no_es_sustantivo, Nombre}};

                % Devuelve un error si el sustantivo no está registrado.
                _ -> {error, {sustantivo_no_registrado, Nombre}}
            end
    end.

% Busca y devuelve el posesivo que aparece en la oración.
posesivo_en(Palabras) ->
    case [P || P <- Palabras,
               lists:member(P, ["nuestro","nuestra","nuestros","nuestras",
                                "mi","mis","tu","tus","su","sus"])] of
        [P | _] -> P;
        [] -> undefined
    end.

% Determina si un sustantivo está en plural.
es_plural(Nombre, Palabras) ->
    case Nombre of
        % Caso especial para el sustantivo compuesto.
        "territorio reclamado" -> lists:member("territorios", Palabras);

        % Comprueba si aparece el nombre terminado en "s" o "es".
        _ -> lists:any(fun(P) -> P =:= Nombre ++ "s" orelse
                                 P =:= Nombre ++ "es" end, Palabras)
    end.

% Convierte algunas palabras conocidas de plural a singular.
singularizar(P) ->
    case P of
        "naves" -> "nave";
        "estrellas" -> "estrella";
        "territorios" -> "territorio";
        "mundos" -> "mundo";
        "ciclos" -> "ciclo";
        "mensajes" -> "mensaje";
        "criaturas" -> "criatura";
        _ -> P
    end.

% Comprueba si una palabra contiene un número entero.
es_numero(P) ->
    try _ = list_to_integer(P), true catch _:_ -> false end.
