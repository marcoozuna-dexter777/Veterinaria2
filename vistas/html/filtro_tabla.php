<!-- =========================================================================
     ESTILO DEL MODAL DE FILTROS

     Es el MISMO lenguaje visual del formulario de Unidades de Medida: franja
     azul #405189 con icono en el encabezado, etiquetas chicas en mayusculas,
     controles de 44px con fondo gris claro y radio de 8px, y el pie sobre
     fondo #f9fafb.

     TODO ESTA COLGADO DE #modalfiltro1 A PROPOSITO. Son las mismas clases de
     Bootstrap que usa el resto del sistema (.modal-header, .form-control,
     .btn-primary), asi que una regla suelta cambiaria los veinte modulos de
     golpe. Con el id adelante, esto solo pinta este modal.

     Y ESTE MODAL ES UNO SOLO para todas las pantallas: lo incluye cada
     index.php con require_once("../html/filtro_tabla.php"). Asi que el
     cambio de aspecto vale para las 50 grillas sin tocar ningun modulo.

     Nada de lo de aca abajo cambia que hace el filtro: ni un id, ni un name,
     ni un value de las opciones, ni el type de un boton. Filtro.js sigue
     leyendo #filtro, #inputId, #inputId2, name='mema', #campos y
     #fijarFiltro exactamente como antes.
     ========================================================================= -->
<style>
  #modalfiltro1 .modal-dialog { max-width: 520px; }
  #modalfiltro1 .modal-content { border: 0; border-radius: 12px; overflow: hidden;
      box-shadow: 0 18px 48px rgba(16,24,40,.28); }

  /* ---- Encabezado: la misma franja azul del sistema ---- */
  #modalfiltro1 .modal-header { background: #405189; border-bottom: 0;
      padding: 1rem 1.5rem; align-items: center; gap: .875rem; }
  #modalfiltro1 .flt-icono { width: 38px; height: 38px; flex-shrink: 0;
      border-radius: 9px; background: rgba(255,255,255,.16);
      display: flex; align-items: center; justify-content: center; color: #fff; }
  #modalfiltro1 .flt-icono .material-symbols-outlined { font-size: 20px; }
  #modalfiltro1 .modal-title { color: #fff; font-size: 1.0625rem; font-weight: 600;
      letter-spacing: -.01em; line-height: 1.3; }
  /* #campos es la columna que se esta filtrando. Vive en el encabezado porque
     es el sujeto de todo el modal: antes era una etiqueta suelta en el medio
     del cuerpo y se leia como un titulo sin relacion con nada. */
  #modalfiltro1 .flt-columna { margin: 2px 0 0; font-size: .8125rem;
      color: rgba(255,255,255,.78); display: block;
      white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }

  /* ---- Cuerpo ---- */
  #modalfiltro1 .modal-body { padding: 1.5rem; }
  #modalfiltro1 .form-label { font-size: .75rem; font-weight: 600; color: #475467;
      text-transform: uppercase; letter-spacing: .05em; margin-bottom: .4rem; }
  #modalfiltro1 .form-control,
  #modalfiltro1 .form-select { height: 44px; padding: 0 .875rem; font-size: .9375rem;
      color: #101828; background-color: #f9fafb; border: 1px solid #d0d5dd;
      border-radius: 8px; }
  #modalfiltro1 textarea.form-control { height: auto; padding: .625rem .875rem; }
  #modalfiltro1 .form-control:focus,
  #modalfiltro1 .form-select:focus { background-color: #fff; border-color: #405189;
      box-shadow: 0 0 0 4px #eef1f8; }

  /* ---- Orden: los dos radios como un control de dos posiciones ----
     Siguen siendo <input type=radio name=mema>, con los mismos value y los
     mismos id. Lo unico que cambia es que el circulito no se dibuja y el
     <label> de al lado toma todo el espacio. */
  #modalfiltro1 .flt-orden { display: grid; grid-template-columns: 1fr 1fr; gap: 0;
      background: #f9fafb; border: 1px solid #d0d5dd; border-radius: 8px;
      padding: 3px; }
  #modalfiltro1 .flt-orden input[type=radio] { position: absolute; opacity: 0;
      width: 0; height: 0; pointer-events: none; }
  #modalfiltro1 .flt-orden label { margin: 0; height: 36px; border-radius: 6px;
      display: inline-flex; align-items: center; justify-content: center; gap: .375rem;
      font-size: .8125rem; font-weight: 500; color: #667085; cursor: pointer;
      transition: background .12s, color .12s, box-shadow .12s; }
  #modalfiltro1 .flt-orden label .material-symbols-outlined { font-size: 17px; }
  #modalfiltro1 .flt-orden label:hover { color: #101828; }
  #modalfiltro1 .flt-orden input[type=radio]:checked + label { background: #fff;
      color: #405189; font-weight: 600; box-shadow: 0 1px 3px rgba(16,24,40,.12); }
  /* Sin esto, moverse con el teclado no se ve: el circulito esta escondido,
     asi que el foco tiene que dibujarse sobre la etiqueta. */
  #modalfiltro1 .flt-orden input[type=radio]:focus-visible + label {
      box-shadow: 0 0 0 3px #eef1f8, 0 1px 3px rgba(16,24,40,.12); }

  /* ---- Fijar: una tarjeta, no un tilde perdido al pie ---- */
  #modalfiltro1 .flt-fijar { background: #f9fafb; border: 1px solid #eaecf0;
      border-radius: 8px; padding: .75rem .875rem; }
  #modalfiltro1 .flt-fijar .form-check-input { margin-top: .15rem; }
  #modalfiltro1 .flt-fijar .form-check-input:checked { background-color: #405189;
      border-color: #405189; }
  #modalfiltro1 .flt-fijar .form-check-label { font-size: .875rem; color: #344054;
      font-weight: 500; cursor: pointer; }
  #modalfiltro1 .flt-fijar small { font-size: .75rem; color: #667085;
      font-weight: 400; }

  /* ---- Lista de valores de "Es uno de" ---- */
  #modalfiltro1 .flt-ayuda { font-size: .75rem; color: #667085; font-weight: 400;
      text-transform: none; letter-spacing: 0; }
  #modalfiltro1 #chipsLista .badge { font-size: .75rem; font-weight: 500;
      padding: .3rem .5rem; border-radius: 6px; }

  /* ---- El pie ---- */
  #modalfiltro1 .modal-footer { background: #f9fafb; border-top: 1px solid #eaecf0;
      padding: 1rem 1.5rem; gap: .625rem; }
  #modalfiltro1 .modal-footer .btn { height: 44px; padding: 0 1.25rem; border-radius: 8px;
      font-size: .875rem; font-weight: 500; display: inline-flex; align-items: center; }
  #modalfiltro1 .modal-footer .btn-primary { background: #405189; border-color: #405189;
      font-weight: 600; padding: 0 1.5rem; }
</style>

<div id="modalfiltro1" class="modal fade" tabindex="-1" aria-labelledby="lbltitu" aria-hidden="true" style="display: none;">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

            <div class="modal-header">
                <span class="flt-icono" aria-hidden="true">
                    <span class="material-symbols-outlined">filter_alt</span>
                </span>
                <div class="flex-grow-1" style="min-width:0">
                    <!-- Tenia este h5 VACIO y nadie se lo llenaba: ni Filtro.js
                         ni los filtro_*.js de los modulos escriben #lbltitu,
                         asi que el modal se abria sin titulo. Ahora trae uno
                         fijo; si algun modulo decide escribirlo, lo pisa igual. -->
                    <h5 class="modal-title" id="lbltitu">Filtrar columna</h5>
                    <!-- #campos lo escribe Filtro.js con el nombre de la
                         columna que se toco. Se lee con .text(), asi que
                         cambiarlo de lugar no lo afecta. -->
                    <label class="flt-columna" id="campos">.encabezado.</label>
                </div>
                <!-- btn-close-white: la X de Bootstrap es negra y sobre el azul
                     no se veria. Es la unica clase agregada; data-bs-dismiss
                     queda igual. -->
                <button type="button" class="btn-close btn-close-white" data-bs-dismiss="modal" aria-label="Cerrar"></button>
            </div>

            <form method="post" id="filtro_form1">
                <div class="modal-body">

                    <div class="row gy-3">

                        <!-- ===== ORDEN =====
                             Los dos radios de siempre: name='mema', value
                             'desc' y 'asc', ids mayormenor y menormayor. El
                             'checked' sigue en el primero. -->
                        <div class="col-12">
                            <label class="form-label">Orden</label>
                            <div class="flt-orden">
                                <input type="radio" name="mema" value="desc" id="mayormenor" checked>
                                <label for="mayormenor">
                                    <span class="material-symbols-outlined">arrow_downward</span>
                                    Mayor a menor
                                </label>
                                <input type="radio" name="mema" value="asc" id="menormayor">
                                <label for="menormayor">
                                    <span class="material-symbols-outlined">arrow_upward</span>
                                    Menor a mayor
                                </label>
                            </div>
                        </div>

                        <!-- ===== CONDICION =====
                             Los ocho operadores, con los MISMOS value: son los
                             que el procedimiento sabe armar. El 'selected'
                             queda donde estaba, en "No es igual". -->
                        <div class="col-12">
                            <label class="form-label" for="filtro">Condición</label>
                            <select class="form-select" name="filtro" id="filtro">
                                <option value="=">Es igual</option>
                                <option value="<>" selected>No es igual</option>
                                <option value="like">Contiene</option>
                                <option value=">">Mayor a</option>
                                <option value="<">Menor a</option>
                                <option value="()">Entre</option>
                                <!-- Operadores de varios valores a la vez (IN y NOT IN). -->
                                <option value="in">Es uno de</option>
                                <option value="notin">No es uno de</option>
                            </select>
                        </div>

                        <!-- ===== VALOR =====
                             El contenedor tiene que ser el div inmediato de
                             #inputId: acomodarCampos() lo esconde con
                             $('#inputId').closest('div') cuando el operador
                             trabaja con una lista. -->
                        <div class="col-12">
                            <div>
                                <label class="form-label" for="inputId" id="lblValor">Valor</label>
                                <input type="text" class="form-control" id="inputId" name="inputId" autocomplete="off" placeholder="Escribí el valor a buscar">
                            </div>
                        </div>

                        <!-- ===== SEGUNDO VALOR, solo para "Entre" =====
                             El input arranca oculto igual que antes. El
                             envoltorio tambien, y lo abre acomodarCampos(). -->
                        <div class="col-12" id="bloqueValor2" style="display:none">
                            <label class="form-label" for="inputId2">Hasta</label>
                            <input type="text" class="form-control" id="inputId2" name="inputId2" autocomplete="off" style="display:none" placeholder="Fin del rango">
                        </div>

                        <!-- ======================================================================
                             "ES UNO DE": carga de varios valores

                             Se escribe uno y se agrega con Enter o con el boton, o se pega una
                             lista entera -un valor debajo del otro- y entran todos de una. Cada
                             valor queda como una etiqueta que se puede sacar sola.

                             De las etiquetas se muestran las primeras 6 y el resto queda detras
                             de "ver todas": con 30 valores pegados, la lista tapaba el modal
                             entero y habia que scrollear para llegar al boton Aplicar.
                             ====================================================================== -->
                        <div class="col-12" id="bloqueLista" style="display:none">
                            <label class="form-label" for="inputLista">
                                <span id="tituloLista">Valores</span>
                                <span class="flt-ayuda">— uno por línea, o de a uno con Enter</span>
                            </label>
                            <div class="d-flex gap-2">
                                <textarea id="inputLista" class="form-control" rows="2"
                                          autocomplete="off" placeholder="Escribí un valor y Enter, o pegá una lista"></textarea>
                                <button type="button" id="btnAgregarValor" class="btn btn-outline-primary align-self-start" style="height:44px;border-radius:8px">Agregar</button>
                            </div>

                            <div id="chipsLista" class="d-flex flex-wrap gap-1 mt-2"></div>

                            <div class="mt-1">
                                <a href="#" id="verTodosValores" class="small" style="display:none"></a>
                                <a href="#" id="limpiarValores" class="small text-muted ms-2" style="display:none">limpiar todo</a>
                            </div>
                        </div>

                        <!-- ======================================================================
                             FIJAR

                             El filtro se guarda igual, tildado o no. La diferencia es que si
                             esta fijado, el boton "Borrar Filtro" no lo saca: hay que
                             destildarlo primero. Sirve para el filtro que usas todos los dias
                             y no queres perder de un clic distraido.
                             ====================================================================== -->
                        <div class="col-12">
                            <div class="flt-fijar">
                                <div class="form-check mb-0">
                                    <input class="form-check-input" type="checkbox" id="fijarFiltro" name="fijarFiltro">
                                    <label class="form-check-label" for="fijarFiltro">
                                        Fijar este filtro
                                        <small class="d-block">Queda puesto y el botón "Borrar Filtro" no lo saca.</small>
                                    </label>
                                </div>
                            </div>
                        </div>

                    </div>

                </div><!-- /modal-body -->

                <!-- =============================================================
                     PIE

                     AHORA ESTA FUERA DEL modal-body. Antes estaba ANIDADO
                     adentro, dentro del .col-md-12 de la grilla de campos: por
                     eso los dos botones aparecian con el fondo del cuerpo, sin
                     la franja gris ni la linea de arriba, y no quedaban
                     pegados al borde del modal.

                     Los dos botones conservan su id, su type y su value:
                     Filtro.js engancha el 'submit' del formulario para aplicar
                     y el 'reset' para borrar. Cambiarle el type a cualquiera de
                     los dos dejaria el filtro sin funcionar.
                     ============================================================= -->
                <div class="modal-footer">
                    <button id="borrarmodalfiltro" type="reset" class="btn btn-light" data-bs-dismiss="modal">Borrar Filtro</button>
                    <button id="guardarmodalfiltro" type="submit" name="action" value="add" class="btn btn-primary">Aplicar Filtro</button>
                </div>

            </form>

        </div><!-- /modal-content -->
    </div><!-- /modal-dialog -->
</div><!-- /modalfiltro1 -->



<script>
$(document).ready(function () {
    // Esperar a que el DataTable se inicialice desde los scripts dinámicos
    // No inicializar aquí para evitar conflictos

    // Agregar evento click a las cabeceras, excepto la última columna
    $(document).on("click", "#tabla_datos thead th", function () {
        var index = $(this).index();
        var totalColumns = $("#tabla_datos thead th").length;

        if (index !== totalColumns - 1) {
            var encabezado = $(this).text();
            var label = document.getElementById("campos");
            if (label) {
            label.innerHTML = encabezado;
            }
            $("#modalfiltro1").modal("show");
        }
    });
});

document.getElementById('filtro_form1').addEventListener('submit', function(event) {
  event.preventDefault();

  // Ocultar el modal
  var modalElement = document.getElementById('modalfiltro1');
  var modal = bootstrap.Modal.getInstance(modalElement);
  modal.hide();

  // Asegúrate de reiniciar el estado del modal
  modalElement.classList.remove('show');
  modalElement.style.display = 'none';
  document.body.classList.remove('modal-open');
  document.querySelectorAll('.modal-backdrop').forEach((el) => el.remove());
});


/* =========================================================================
   LISTA DE VALORES DEL OPERADOR "ES UNO DE"

   Vive aca, junto al HTML que maneja, y no en Filtro.js: Filtro.js se ocupa
   del ida y vuelta con el servidor, esto es la interaccion del modal.

   Filtro.js lee los valores con window.filtroValoresLista(), que es lo unico
   que se expone hacia afuera.
   ========================================================================= */
(function () {

    var MAX_VISIBLES = 6;   // cuantas etiquetas se ven antes de "ver todas"

    var valores  = [];      // los valores cargados, sin repetidos
    var expandido = false;

    /* Un valor por linea; tambien se aceptan coma y punto y coma, porque es
       lo que sale al copiar de una planilla o de un correo. Se descartan los
       vacios y los repetidos: mandar dos veces el mismo al IN no cambia el
       resultado y solo ensucia la pantalla. */
    function agregarTexto(texto) {
        if (!texto) { return; }
        texto.split(/[\n,;]+/).forEach(function (v) {
            v = v.trim();
            if (v !== '' && valores.indexOf(v) === -1) { valores.push(v); }
        });
        pintar();
    }

    function quitar(v) {
        var i = valores.indexOf(v);
        if (i !== -1) { valores.splice(i, 1); }
        pintar();
    }

    /* textContent y no innerHTML: los valores los escribe el usuario y
       podrian traer < o >. Con innerHTML eso se interpretaria como HTML. */
    function chip(v) {
        var span = document.createElement('span');
        span.className = 'badge bg-primary-subtle text-primary d-inline-flex align-items-center gap-1';

        var txt = document.createElement('span');
        txt.textContent = v;
        span.appendChild(txt);

        var x = document.createElement('a');
        x.href = '#';
        x.className = 'text-primary';
        x.textContent = '×';
        x.title = 'Quitar';
        x.addEventListener('click', function (e) { e.preventDefault(); quitar(v); });
        span.appendChild(x);

        return span;
    }

    function pintar() {
        var cont = document.getElementById('chipsLista');
        var ver  = document.getElementById('verTodosValores');
        var limp = document.getElementById('limpiarValores');
        if (!cont) { return; }

        cont.innerHTML = '';
        var muestra = expandido ? valores : valores.slice(0, MAX_VISIBLES);
        muestra.forEach(function (v) { cont.appendChild(chip(v)); });

        var ocultos = valores.length - muestra.length;
        if (valores.length > MAX_VISIBLES) {
            ver.style.display = '';
            ver.textContent = expandido
                ? 'ver menos'
                : 'ver todas (' + valores.length + ', hay ' + ocultos + ' más)';
        } else {
            ver.style.display = 'none';
        }

        limp.style.display = valores.length ? '' : 'none';
    }

    function limpiar() {
        valores = [];
        expandido = false;
        var ta = document.getElementById('inputLista');
        if (ta) { ta.value = ''; }
        pintar();
    }

    /* Lo unico publico: Filtro.js pregunta por los valores al momento de
       aplicar, y los repone cuando el servidor devuelve un filtro guardado. */
    window.filtroValoresLista = function (nuevos) {
        if (nuevos === undefined) { return valores.slice(); }
        valores = [];
        expandido = false;
        agregarTexto(Array.isArray(nuevos) ? nuevos.join('\n') : String(nuevos));
        return valores.slice();
    };
    window.filtroLimpiarLista = limpiar;

    $(document).on('click', '#btnAgregarValor', function () {
        var ta = document.getElementById('inputLista');
        agregarTexto(ta.value);
        ta.value = '';
        ta.focus();
    });

    /* Enter agrega el valor; Shift+Enter deja escribir varias lineas antes de
       agregarlas todas juntas. */
    $(document).on('keydown', '#inputLista', function (e) {
        if (e.key === 'Enter' && !e.shiftKey) {
            e.preventDefault();
            $('#btnAgregarValor').click();
        }
    });

    /* Al pegar, se agrega solo: es el caso que pediste, pegar una columna
       entera de una planilla y que queden todas las etiquetas. */
    $(document).on('paste', '#inputLista', function (e) {
        var texto = (e.originalEvent || e).clipboardData.getData('text');
        if (texto && texto.indexOf('\n') !== -1) {
            e.preventDefault();
            agregarTexto(texto);
        }
    });

    $(document).on('click', '#verTodosValores', function (e) {
        e.preventDefault();
        expandido = !expandido;
        pintar();
    });

    $(document).on('click', '#limpiarValores', function (e) {
        e.preventDefault();
        limpiar();
    });

    /* Que campos se ven segun el operador elegido. Reemplaza al bloque que
       solo mostraba y ocultaba inputId2 para "Entre". */
    /* Los dos operadores que trabajan con una lista de valores. Filtro.js
       tambien la usa, para saber de donde sacar el valor al aplicar. */
    window.filtroEsOperadorLista = function (op) {
        return op === 'in' || op === 'notin';
    };

    function acomodarCampos() {
        var op      = $('#filtro').val();
        var esLista = window.filtroEsOperadorLista(op);

        $('#inputId2').toggle(op === '()');
        /* El input ya se mostraba solo; ahora tambien hay que abrir su
           envoltorio, que es el que lleva la etiqueta "Hasta". Sin esta linea
           el input aparece sin etiqueta o la etiqueta queda colgada sola. */
        $('#bloqueValor2').toggle(op === '()');
        $('#bloqueLista').toggle(esLista);

        /* Con "Entre" los dos campos son los extremos de un rango, asi que el
           primero se lee "Desde" y no "Valor". */
        $('#lblValor').text(op === '()' ? 'Desde' : 'Valor');

        /* Con estos operadores el valor sale de las etiquetas, asi que el
           campo de un solo valor no va: dejarlo visible invita a escribir ahi
           y que despues no se aplique. */
        $('#inputId').closest('div').toggle(!esLista);

        /* El titulo cambia para que se lea como la frase entera:
           "Estado - No es uno de - Valores a excluir: Anulado, Eliminado". */
        $('#tituloLista').text(op === 'notin' ? 'Valores a excluir' : 'Valores');
    }

    $(document).on('change', '#filtro', acomodarCampos);
    $(document).on('shown.bs.modal', '#modalfiltro1', acomodarCampos);

})();
</script>
