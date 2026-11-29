%% ============================================================
%% axios_gui: interfaz gráfica del traductor Axios (bonus, semana 3).
%%
%% Es una ventana hecha con wx, la librería gráfica que viene con
%% Erlang. No traduce por su cuenta: usa las mismas órdenes que la
%% interfaz de comandos (axios:ejecutar/1) y muestra lo que imprimen.
%%
%% Uso:
%%   axios_gui.bat                       (Windows)
%%   erl -pa ebin -s axios_gui main      (cualquier sistema)
%%   axios_gui:iniciar().                (desde la consola de Erlang)
%% ============================================================
-module(axios_gui).
-include_lib("wx/include/wx.hrl").

-export([main/0, iniciar/0, capturar/1]).

%% Identificadores de los controles
-define(ID_PREGUNTA, 101).
-define(ID_TRADUCIR, 102).
-define(ID_PALABRA, 103).
-define(ID_BUSCAR, 104).
-define(ID_CARGAR, 105).
-define(ID_HISTORIAL, 106).
-define(ID_SENALES, 107).
-define(ID_INICIAR, 108).

%% Abre la ventana y cierra Erlang cuando se cierra la ventana.
main() ->
    iniciar(),
    halt().

%% Abre la ventana y espera hasta que se cierre.
iniciar() ->
    ok = axi_db:abrir(),
    Wx = wx:new(),
    Ventana = wxFrame:new(Wx, ?wxID_ANY, "Axios: traductor español → Kethari y Ozh",
                          [{size, {980, 680}}]),
    Panel = wxPanel:new(Ventana),
    Controles = construir(Panel),
    wxFrame:connect(Ventana, close_window),
    wxFrame:center(Ventana),
    wxFrame:show(Ventana),
    mostrar(Controles, "Escriba una pregunta en español y pulse Traducir.\n\n"
                       "Si es la primera vez, pulse «Cargar señales…» y cargue\n"
                       "data/senales_semana1.txt y data/senales_semana2.txt."),
    wxTextCtrl:setFocus(maps:get(pregunta, Controles)),
    bucle(Ventana, Controles),
    wx:destroy(),
    ok.

%% ------------------------------------------------------------
%% Construcción de la ventana
%% ------------------------------------------------------------
construir(Panel) ->
    Principal = wxBoxSizer:new(?wxVERTICAL),

    %% Fila 1: pregunta + Traducir
    Fila1 = wxBoxSizer:new(?wxHORIZONTAL),
    etiqueta(Panel, Fila1, "Pregunta:"),
    Pregunta = wxTextCtrl:new(Panel, ?ID_PREGUNTA, [{style, ?wxTE_PROCESS_ENTER}]),
    wxSizer:add(Fila1, Pregunta, [{proportion, 1}, {flag, ?wxEXPAND}]),
    boton(Panel, Fila1, ?ID_TRADUCIR, "Traducir"),

    %% Fila 2: modo traza
    Traza = wxCheckBox:new(Panel, ?wxID_ANY, "Mostrar traza (salida de cada fase)"),

    %% Fila 3: palabra + fecha + Buscar
    Fila3 = wxBoxSizer:new(?wxHORIZONTAL),
    etiqueta(Panel, Fila3, "Palabra:"),
    Palabra = wxTextCtrl:new(Panel, ?ID_PALABRA, [{style, ?wxTE_PROCESS_ENTER},
                                                  {size, {200, -1}}]),
    wxSizer:add(Fila3, Palabra, []),
    etiqueta(Panel, Fila3, "  Fecha (opcional, AAAA-MM-DD):"),
    Fecha = wxTextCtrl:new(Panel, ?wxID_ANY, [{size, {120, -1}}]),
    wxSizer:add(Fila3, Fecha, []),
    boton(Panel, Fila3, ?ID_BUSCAR, "Buscar palabra"),

    %% Fila 4: otras órdenes
    Fila4 = wxBoxSizer:new(?wxHORIZONTAL),
    boton(Panel, Fila4, ?ID_CARGAR, "Cargar señales…"),
    boton(Panel, Fila4, ?ID_HISTORIAL, "Historial"),
    boton(Panel, Fila4, ?ID_SENALES, "Señales"),
    boton(Panel, Fila4, ?ID_INICIAR, "Reiniciar base"),

    %% Resultado
    Salida = wxTextCtrl:new(Panel, ?wxID_ANY,
                            [{style, ?wxTE_MULTILINE bor ?wxTE_READONLY bor ?wxHSCROLL}]),
    Fuente = wxFont:new(11, ?wxFONTFAMILY_TELETYPE, ?wxFONTSTYLE_NORMAL,
                        ?wxFONTWEIGHT_NORMAL, [{face, "Consolas"}]),
    wxTextCtrl:setFont(Salida, Fuente),

    Borde = [{flag, ?wxEXPAND bor ?wxALL}, {border, 8}],
    wxSizer:add(Principal, Fila1, Borde),
    wxSizer:add(Principal, Traza, [{flag, ?wxLEFT bor ?wxRIGHT}, {border, 8}]),
    wxSizer:add(Principal, Fila3, Borde),
    wxSizer:add(Principal, Fila4, Borde),
    wxSizer:add(Principal, Salida, [{proportion, 1} | Borde]),
    wxPanel:setSizer(Panel, Principal),

    wxTextCtrl:connect(Pregunta, command_text_enter),
    wxTextCtrl:connect(Palabra, command_text_enter),
    #{pregunta => Pregunta, traza => Traza, palabra => Palabra, fecha => Fecha,
      salida => Salida, panel => Panel}.

etiqueta(Panel, Fila, Texto) ->
    wxSizer:add(Fila, wxStaticText:new(Panel, ?wxID_ANY, Texto),
                [{flag, ?wxALIGN_CENTER_VERTICAL bor ?wxRIGHT}, {border, 6}]).

boton(Panel, Fila, Id, Texto) ->
    B = wxButton:new(Panel, Id, [{label, Texto}]),
    wxButton:connect(B, command_button_clicked),
    wxSizer:add(Fila, B, [{flag, ?wxLEFT}, {border, 6}]).

%% ------------------------------------------------------------
%% Eventos
%% ------------------------------------------------------------
bucle(Ventana, C) ->
    receive
        #wx{event = #wxClose{}} ->
            wxFrame:destroy(Ventana),
            ok;
        #wx{id = Id} when Id =:= ?ID_TRADUCIR; Id =:= ?ID_PREGUNTA ->
            traducir(C),
            bucle(Ventana, C);
        #wx{id = Id} when Id =:= ?ID_BUSCAR; Id =:= ?ID_PALABRA ->
            buscar_palabra(C),
            bucle(Ventana, C);
        #wx{id = ?ID_CARGAR} ->
            cargar(Ventana, C),
            bucle(Ventana, C);
        #wx{id = ?ID_HISTORIAL} ->
            Fecha = texto(fecha, C),
            Orden = case Fecha of
                "" -> ["historial"];
                _ -> ["historial", "desde", Fecha]
            end,
            ejecutar(C, Orden),
            bucle(Ventana, C);
        #wx{id = ?ID_SENALES} ->
            ejecutar(C, ["senales"]),
            bucle(Ventana, C);
        #wx{id = ?ID_INICIAR} ->
            reiniciar(Ventana, C),
            bucle(Ventana, C);
        _ ->
            bucle(Ventana, C)
    end.

traducir(C) ->
    case texto(pregunta, C) of
        "" -> mostrar(C, "Escriba una pregunta.");
        Pregunta ->
            case wxCheckBox:isChecked(maps:get(traza, C)) of
                true -> ejecutar(C, ["traducir", "--traza", Pregunta]);
                false -> ejecutar(C, ["traducir", Pregunta])
            end
    end.

buscar_palabra(C) ->
    case {texto(palabra, C), texto(fecha, C)} of
        {"", _} -> mostrar(C, "Escriba una palabra.");
        {P, ""} -> ejecutar(C, ["palabra", P]);
        {P, F} -> ejecutar(C, ["palabra", P, "en", F])
    end.

cargar(Ventana, C) ->
    Dialogo = wxFileDialog:new(Ventana, [{message, "Archivo de señales"},
                                         {defaultDir, "data"},
                                         {wildCard, "Señales (*.txt)|*.txt"}]),
    case wxFileDialog:showModal(Dialogo) of
        ?wxID_OK -> ejecutar(C, ["cargar", wxFileDialog:getPath(Dialogo)]);
        _ -> ok
    end,
    wxFileDialog:destroy(Dialogo).

reiniciar(Ventana, C) ->
    Dialogo = wxMessageDialog:new(Ventana,
                  "Se borrarán las señales, las correcciones y el historial.\n¿Continuar?",
                  [{caption, "Reiniciar base"}, {style, ?wxYES_NO bor ?wxICON_QUESTION}]),
    case wxMessageDialog:showModal(Dialogo) of
        ?wxID_YES -> ejecutar(C, ["iniciar"]);
        _ -> ok
    end,
    wxMessageDialog:destroy(Dialogo).

texto(Campo, C) ->
    string:trim(wxTextCtrl:getValue(maps:get(Campo, C))).

mostrar(C, Texto) ->
    wxTextCtrl:setValue(maps:get(salida, C), Texto).

%% Ejecuta una orden de la interfaz de comandos y muestra lo que imprime.
ejecutar(C, Orden) ->
    mostrar(C, capturar(fun() -> axios:ejecutar(Orden) end)).

%% ------------------------------------------------------------
%% Captura lo que una función imprime con io:format.
%% Se ejecuta en otro proceso cuyo "group leader" es un recolector
%% que guarda el texto en vez de mostrarlo en la consola.
%% ------------------------------------------------------------
capturar(Funcion) ->
    Recolector = spawn(fun() -> recolectar([]) end),
    Yo = self(),
    spawn(fun() ->
                  group_leader(Recolector, self()),
                  Resultado = try Funcion() of
                      _ -> ok
                  catch
                      Clase:Razon -> {error, Clase, Razon}
                  end,
                  Yo ! {terminado, self(), Resultado}
          end),
    Resultado = receive
        {terminado, _, R} -> R
    end,
    Recolector ! {dame, self()},
    Texto = receive
        {texto, T} -> T
    end,
    case Resultado of
        ok -> Texto;
        {error, Cl, Ra} -> Texto ++ io_lib:format("~nError interno: ~tp:~tp~n", [Cl, Ra])
    end.

recolectar(Acc) ->
    receive
        {io_request, De, Ref, Pedido} ->
            {Respuesta, Acc2} = atender(Pedido, Acc),
            De ! {io_reply, Ref, Respuesta},
            recolectar(Acc2);
        {dame, De} ->
            De ! {texto, lists:flatten(lists:reverse(Acc))}
    end.

atender({put_chars, Cod, Chars}, Acc) ->
    {ok, [unicode:characters_to_list(Chars, Cod) | Acc]};
atender({put_chars, Cod, M, F, A}, Acc) ->
    atender({put_chars, Cod, apply(M, F, A)}, Acc);
atender({put_chars, Chars}, Acc) ->
    atender({put_chars, latin1, Chars}, Acc);
atender({put_chars, M, F, A}, Acc) ->
    atender({put_chars, latin1, apply(M, F, A)}, Acc);
atender({requests, Pedidos}, Acc) ->
    lists:foldl(fun(P, {_, A}) -> atender(P, A) end, {ok, Acc}, Pedidos);
atender(getopts, Acc) ->
    {[{binary, false}, {encoding, unicode}], Acc};
atender(_, Acc) ->
    {{error, enotsup}, Acc}.