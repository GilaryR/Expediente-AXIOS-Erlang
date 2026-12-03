% axi_explicar: convierte los motivos internos en frases en español.
%
% Este módulo se encarga de mostrar los errores y resultados del sistema
% de una forma más clara para que el usuario pueda entenderlos.
% También permite mostrar información sobre las verificaciones
% y las correcciones.

-module(axi_explicar).
-export([texto/1, verificacion/1, correccion/1, lengua/1]).

% Devuelve el nombre del idioma correspondiente.
lengua(kethari) -> "Kethari";
lengua(ozh) -> "Ozh";

% Si recibe otro valor, lo convierte a texto.
lengua(Otra) -> io_lib:format("~tp", [Otra]).

% Español 
% Convierte los diferentes motivos de error en mensajes en español.

% Informa cuando una palabra no está en el vocabulario.
texto({palabra_desconocida, P}) ->
    f("La palabra «~ts» no está en el vocabulario y no se parece lo suficiente "
      "a ninguna conocida.", [P]);

% Informa cuando una palabra tiene varias posibles correcciones.
texto({palabra_ambigua, P, Opciones}) ->
    f("La palabra «~ts» se parece por igual a ~ts; no se adivina cuál es.",
      [P, lista(Opciones)]);

% Informa cuando no se reconoce ningún verbo.
texto(verbo_no_reconocido) ->
    "No se encontró un verbo conocido en la frase.";

% Informa cuando el infinitivo no se reconoce.
texto({infinitivo_no_reconocido, I}) ->
    f("«~ts» no es un infinitivo conocido (se esperaba «ir a + infinitivo»).", [I]);

% Informa cuando una palabra no cumple con la gramática.
texto({no_se_pudo_analizar, P}) ->
    f("La palabra «~ts» no encaja en la gramática que entiende el sistema (docs/BNF.md).", [P]);

% Informa cuando la cantidad no coincide con el sustantivo.
texto({cantidad_no_concuerda, N, Lema}) ->
    f("La cantidad ~B no concuerda con «~ts».", [N, Lema]);

% Informa cuando la frase tiene más complementos de los permitidos.
texto({demasiados_complementos, C}) ->
    f("La frase tiene más complementos de los que entiende el sistema («~ts»).", [C]);

% Informa cuando no se puede identificar qué elemento se está preguntando.
texto({interrogativo_sin_lugar, C}) ->
    f("No se pudo decidir qué pregunta «~ts» en esta frase.", [C]);

% Informa cuando no se puede determinar el sujeto.
texto({sujeto_no_deducible, P, N}) ->
    f("No se pudo deducir el sujeto (~p persona, ~p).", [P, N]);

% Léxico y números

% Palabras del español que el manual no permite traducir (semana 3).
texto({preposicion_sin_equivalente, P}) ->
    f("El manual no dice cómo se expresa «~ts» en Kethari ni en Ozh (no tienen "
      "preposiciones conocidas). No se inventa: escriba la pregunta sin «~ts».", [P, P]);
texto({conjuncion_no_soportada, P}) ->
    f("El sistema traduce una oración a la vez: separe la pregunta en dos, sin «~ts».", [P]);
texto({adverbio_sin_equivalente, P}) ->
    f("El manual no tiene palabra para «~ts» en Kethari ni en Ozh. No se inventa.", [P]);
texto({interrogativo_sin_equivalente, T}) ->
    f("El manual no tiene palabra interrogativa para «~ts». No se inventa.", [T]);

% Informa cuando un concepto no tiene una palabra equivalente en el idioma.
texto({sin_equivalencia, L, Concepto, no_esta_en_el_manual_ni_en_las_senales}) ->
    f("No hay palabra en ~ts para «~ts»: no aparece en el manual ni en las "
      "correcciones registradas. No se inventa.", [lengua(L), Concepto]);

% Informa cuando una palabra fue corregida y ya no tiene el significado anterior.
texto({sin_equivalencia, L, Concepto, {palabra_corregida, P, Fecha, Nuevos}}) ->
    f("En ~ts ya no hay palabra para «~ts»: «~ts» se corrigió el ~ts y ahora "
      "significa ~ts. No se inventa otra.", [lengua(L), Concepto, P, Fecha, lista(Nuevos)]);

% Informa cuando no existe una palabra para representar alguna cifra.
texto({cifra_sin_palabra, L, N, Faltan}) ->
    f("No se puede escribir ~B en ~ts: el manual no tiene palabra para la cifra ~ts.",
      [N, lengua(L), lista([integer_to_list(C) || C <- Faltan])]);

% Informa cuando una cantidad está por fuera del rango permitido.
texto({numero_fuera_de_rango, _L, N}) ->
    f("La cantidad ~tp está fuera del rango permitido (0 a 9999).", [N]);

%% Validador

% Informa cuáles palabras no reconoce el validador del idioma.
texto({palabras_no_reconocidas, L, Ps}) ->
    f("El validador de ~ts no reconoce: ~ts.", [lengua(L), lista(Ps)]);

% Compara el valor esperado con el que encontró el validador.
texto({no_coincide_con_la_pregunta, L, Campo, Esperado, Leido}) ->
    f("El validador de ~ts leyó ~p=~p, pero la pregunta tiene ~p=~p.",
      [lengua(L), Campo, Leido, Campo, Esperado]);

% Informa cuando una frase no cumple las reglas del idioma.
texto({L, Motivo}) when L =:= kethari; L =:= ozh ->
    f("Frase inválida en ~ts: ~ts.", [lengua(L), legible(Motivo)]);

% Muestra también la palabra relacionada con el error.
texto({L, Motivo, Palabra}) when L =:= kethari; L =:= ozh ->
    f("Frase inválida en ~ts: ~ts («~ts»).", [lengua(L), legible(Motivo), Palabra]);

% Muestra las dos palabras relacionadas con el error.
texto({L, Motivo, P1, P2}) when L =:= kethari; L =:= ozh ->
    f("Frase inválida en ~ts: ~ts («~ts ~ts»).", [lengua(L), legible(Motivo), P1, P2]);

% Informa cuando el resultado de la traducción está vacío.
texto(frase_vacia) -> "La traducción quedó vacía.";

% Si el motivo no coincide con ninguno de los casos anteriores,
% lo convierte a texto para mostrarlo.
texto(Otro) -> f("~tp", [Otro]).

%% Señales y correcciones 

% Devuelve el estado cuando la verificación fue correcta.
verificacion(consistente) -> "consistente";

% Informa cuando no hay transcripción y se conserva el dato original.
verificacion(sin_transcripcion) -> "sin transcripción (se guarda tal cual)";

% Informa cuando no se reconoce la voz recibida.
verificacion({voz_desconocida, V}) -> f("voz desconocida (~ts): se guarda tal cual", [V]);

% Compara los números encontrados en la tabla con los del decodificador.
verificacion({inconsistente, {numero_no_coincide, SegunTabla, SegunDecodificador}}) ->
    Tabla = lista([f("~ts = ~B", [P, V]) || {P, V} <- SegunTabla]),
    Dec = case SegunDecodificador of
        [] -> "ningún número";
        _ -> lista([integer_to_list(N) || N <- SegunDecodificador])
    end,
    f("INCONSISTENTE: según la tabla ~ts, pero el decodificador dice ~ts", [Tabla, Dec]);

% Si hay otro motivo de inconsistencia, utiliza la función texto/1
% para convertirlo en un mensaje.
verificacion({inconsistente, Motivo}) ->
    "INCONSISTENTE: " ++ texto(Motivo).

% Devuelve el resultado de una corrección según el estado recibido.
correccion(anterior_cerrado) -> "aplicada";
correccion(anterior_no_encontrado) -> "aplicada; no se encontró el significado anterior";
correccion(ya_aplicada) -> "ya estaba aplicada".

% Auxiliares 

% Convierte un átomo en texto y reemplaza los guiones bajos por espacios.
legible(Atomo) when is_atom(Atomo) ->
    string:replace(atom_to_list(Atomo), "_", " ", all);

% Si recibe otro tipo de dato, lo convierte a texto.
legible(Otro) -> f("~tp", [Otro]).

% Une una lista de elementos y coloca comillas alrededor de cada uno.
lista(Elementos) ->
    string:join(["«" ++ E ++ "»" || E <- Elementos], ", ").

% Da formato a un mensaje utilizando los valores que recibe.
% También convierte el resultado en una lista de caracteres.
f(Formato, Args) ->
    lists:flatten(io_lib:format(Formato, Args)).
