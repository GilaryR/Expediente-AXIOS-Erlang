%% ============================================================
%% axi_semillas: llena la base de datos por primera vez.
%%
%% Lee los archivos .txt de la carpeta data/ (el manual v0.7 y los
%% datos del español) y los guarda en la base DETS.
%% Después el programa solo lee de la base. Si hay cambios, se cargan
%% con "axios cargar <archivo>" y no hay que volver a compilar.
%% ============================================================
-module(axi_semillas).

-export([cargar_manual/0, lineas/1]).

%% De dónde vienen las palabras (se guarda en cada registro del léxico)
-define(FUENTE_MANUAL, "manual-0.7").

%% Carga todo, en orden. axi_db la llama cuando la base está vacía.
%% Primero guarda "meta" para que la base ya no cuente como vacía.
%% Si alguna carga falla, el "ok =" hace que se detenga con error.
cargar_manual() ->
    Ahora = axi_db:ahora(),
    ok = axi_db:insertar_directo(meta, #{creada => Ahora, manual => "0.7"}),
    ok = cargar_lexico(Ahora),
    ok = cargar_vocabulario(),
    ok = cargar_verbos(),
    ok = cargar_morfologia(),
    ok = cargar_numeros_es(),
    ok = cargar_numeros_alien(),
    ok = cargar_reglas_alien(),
    ok = cargar_reglas_es(),
    ok.

%% ------------------------------------------------------------
%% Léxico (palabras alienígenas)
%% ------------------------------------------------------------

%% Cada línea de lexico.txt es: español | kethari | ozh | categoría
%%   Ej: nave | kum | gor | ...
%% De cada línea salen registros para Kethari y para Ozh:
%%   kum -> "nave" (kethari)     gor -> "nave" (ozh)
%% Si una línea no tiene 4 campos, se salta.
cargar_lexico(Ahora) ->
    lists:foreach(
      fun([Es, K, O, Categoria]) ->
              guardar_formas(kethari, K, Es, Categoria, Ahora),
              guardar_formas(ozh, O, Es, Categoria, Ahora);
         (_) -> ok
      end, lineas("data/lexico.txt")),
    ok.

%% Si la palabra es "-" o está vacía, esa lengua no la tiene: no guardamos nada.
%% (El manual tiene huecos, por ejemplo Kethari no tiene palabra para "seis".)
guardar_formas(_Lengua, "-", _Es, _Cat, _Ahora) -> ok;
guardar_formas(_Lengua, "", _Es, _Cat, _Ahora) -> ok;
%% Una palabra puede tener varias formas separadas por coma.
%%   Ej: nosotros | anul, anir | ʔenka  ->  se guardan anul y anir por separado
%% Guardamos un registro por cada forma.
%% "hasta => vigente" quiere decir que la palabra todavía sirve
%% (se cambia cuando llega una corrección).
guardar_formas(Lengua, Formas, Es, Categoria, Ahora) ->
    lists:foreach(
      fun(Forma) ->
              axi_db:insertar_directo(lexico,
                  #{id => axi_db:nuevo_id(), lengua => Lengua,
                    palabra => string:trim(Forma), significado => Es,
                    categoria => Categoria, fuente => ?FUENTE_MANUAL,
                    desde => Ahora, hasta => vigente})
      end, string:split(Formas, ",", all)).

%% ------------------------------------------------------------
%% Español
%% ------------------------------------------------------------

%% Cada línea es: palabra | categoría | rasgos (opcional)
%% Los rasgos vienen separados por coma y se guardan como lista.
%% Si no hay rasgos, se guarda una lista vacía.
cargar_vocabulario() ->
    lists:foreach(
      fun([Palabra, Categoria | Resto]) ->
              Rasgos = case Resto of
                  [R] when R =/= "" -> string:split(R, ",", all);
                  _ -> []
              end,
              axi_db:insertar_directo(vocab_es,
                  #{id => axi_db:nuevo_id(), palabra => Palabra,
                    categoria => Categoria, rasgos => Rasgos});
         (_) -> ok
      end, lineas("data/vocabulario_es.txt")),
    ok.

%% Cada línea es: infinitivo | tipo
%%   Ej: enviar | transitivo      llegar | intransitivo
%% Si la línea solo trae el verbo, asumimos que es transitivo.
cargar_verbos() ->
    lists:foreach(
      fun([Inf, Tipo]) ->
              axi_db:insertar_directo(verbo_es, #{infinitivo => Inf, tipo => Tipo});
         ([Inf]) ->
              axi_db:insertar_directo(verbo_es, #{infinitivo => Inf,
                                                  tipo => "transitivo"});
         (_) -> ok
      end, lineas("data/verbos_es.txt")),
    ok.

%% Las reglas morfológicas las entiende el módulo morfologia.
%% Volvemos a unir los campos con "|" y se los pasamos a leer_regla.
%% Si la regla está mal escrita (devuelve error), la ignoramos.
cargar_morfologia() ->
    lists:foreach(
      fun(Campos) ->
              case morfologia:leer_regla(string:join(Campos, "|")) of
                  error -> ok;
                  Regla -> axi_db:insertar_directo(morfo, #{id => axi_db:nuevo_id(),
                                                            regla => Regla})
              end
      end, lineas("data/reglas_morfologicas.txt")),
    ok.

%% Los números en español los lee el módulo normalizador.
%% Nos devuelve un mapa palabra => valor (ej. "quince" => 15)
%% Así se entiende "dos mil quince" aunque venga escrito en letras.
%% y guardamos cada pareja como un registro.
cargar_numeros_es() ->
    {ok, Mapa} = normalizador:cargar_numeros("data/numeros_es.txt"),
    lists:foreach(fun({P, V}) ->
                          axi_db:insertar_directo(numero_es, #{palabra => P, valor => V})
                  end, maps:to_list(Mapa)),
    ok.

%% Por ahora solo hay reglas de sujeto omitido:
%% sujeto_omitido | persona | número | pronombre
%% Sirven para saber qué pronombre poner cuando la frase no trae sujeto.
%% Ej: "¿Cuándo llegan?" no dice quién, pero Kethari y Ozh
%% siempre necesitan sujeto, así que hay que ponerlo.
%% list_to_atom convierte el texto "primera" en el átomo primera.
cargar_reglas_es() ->
    lists:foreach(
      fun(["sujeto_omitido", Persona, Numero, Pronombre]) ->
              axi_db:insertar_directo(regla_es,
                  #{regla => sujeto_omitido, persona => list_to_atom(Persona),
                    numero => list_to_atom(Numero), pronombre => Pronombre});
         (_) -> ok
      end, lineas("data/reglas_es.txt")),
    ok.

%% ------------------------------------------------------------
%% Números y gramática de Kethari y Ozh
%% ------------------------------------------------------------

%% Cada línea es: valor | kethari | ozh (si hay más campos, se ignoran)
%%   Ej: 5 | pai | ulo
%%       6 | -   | sab   (Kethari no tiene seis)
%% El valor viene como texto y lo pasamos a entero.
cargar_numeros_alien() ->
    lists:foreach(
      fun([V, K, O | _]) ->
              axi_db:insertar_directo(numero_alien,
                  #{valor => list_to_integer(V), kethari => K, ozh => O});
         (_) -> ok
      end, lineas("data/numeros_alien.txt")),
    ok.

%% Cada línea es: lengua | regla | valor
%% Ej: kethari | plural | esh   (kum -> kumesh, "naves")
%%     kethari | pregunta | ka  (partícula al final de la pregunta)
%%     ozh | pasado | ʔoka      (va al principio de la oración)
cargar_reglas_alien() ->
    lists:foreach(
      fun([Lengua, Regla, Valor]) ->
              axi_db:insertar_directo(regla_alien,
                  #{lengua => list_to_atom(Lengua), regla => list_to_atom(Regla),
                    valor => Valor});
         (_) -> ok
      end, lineas("data/gramatica_alien.txt")),
    ok.

%% ------------------------------------------------------------
%% Función de ayuda: leer un archivo .txt
%% ------------------------------------------------------------

%% Lee el archivo y devuelve una lista de líneas, donde cada línea
%% ya viene partida por "|" y sin espacios sobrantes.
%%   "agua | dahl | naʔ"  ->  ["agua", "dahl", "naʔ"]
%% Se salta las líneas vacías y las que empiezan con # (comentarios).
%% Se lee como UTF-8 para que funcionen las tildes y la ñ.
%% Si el archivo no existe, para el programa con un error claro.
lineas(Archivo) ->
    case file:read_file(Archivo) of
        {ok, Bin} ->
            Texto = unicode:characters_to_list(Bin),
            [[string:trim(C) || C <- string:split(L, "|", all)]
             || L0 <- string:split(Texto, "\n", all),
                L <- [string:trim(L0)],
                L =/= "", hd(L) =/= $#];
        {error, Razon} ->
            erlang:error({no_se_pudo_leer, Archivo, Razon})
    end.