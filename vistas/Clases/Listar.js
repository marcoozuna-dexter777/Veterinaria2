function initTablaDatos(config) {
    // Configuración por defecto, sobreescribible
    var settings = $.extend({
        tableId: '#tabla_datos',
        ajaxUrl: '../../controladores/compras.php?op=listar',
        exportTitle: 'Productos',
        totalLabelId: '#totalRegistros',
        linkColumnIndex: 1,   // la 0 es la columna de seleccion
        linkClass: 'compra-link',
        linkDataAttr: 'codigo_compra',
        order: [[0, "desc"]],
        /* De donde sale el CODIGO del registro que abre cada fila.

           Por convencion la clave es la primera columna de datos -la 0 es la
           de seleccion-, este a la vista o no. Tenerlo aparte de
           linkColumnIndex es lo que permite que el enlace este sobre una
           columna (NUMERO OC) y el codigo salga de otra (CODIGO COMPRAS,
           escondida). */
        idColumnIndex: 1,
        columnDefs: null // si se pasa, sobreescribe el render por defecto
    }, config);

    /* =====================================================================
       COLUMNAS QUE VIAJAN PERO NO SE PINTAN

       El <th> lleva data-oculta="SI" cuando el campo tiene visible='NO' en
       dbo.campos. El <th> TIENE que estar: DataTables cuenta las columnas por
       los <th>, y si el servidor manda una celda de mas la grilla revienta
       con "Requested unknown parameter". Por eso la columna se declara y se
       esconde con visible:false, que la saca del DOM pero deja el dato
       disponible en row[i] -que es de donde se saca el codigo del registro- y
       la deja afuera de la exportacion a Excel y CSV.

       Se leen los <th> ANTES de inicializar: despues DataTables reordena y
       clona el encabezado. */
    var columnasOcultas = [];
    $(settings.tableId + ' thead th').each(function (i) {
        if (String($(this).data('oculta')).toUpperCase() === 'SI') { columnasOcultas.push(i); }
    });

    /* Si el enlace para abrir el registro cayo justo en una columna
       escondida, se corre a la primera que si se ve. Asi el modulo no tiene
       que saber cuantas columnas hay escondidas ni en que posicion: se
       configura linkColumnIndex: 1 como siempre y esto lo acomoda. */
    var totalColumnas = $(settings.tableId + ' thead th').length;
    while (columnasOcultas.indexOf(settings.linkColumnIndex) !== -1
           && settings.linkColumnIndex < totalColumnas - 1) {
        settings.linkColumnIndex++;
    }

    var defaultColumnDefs = [
        {
            /* La columna de seleccion. La celda la manda el servidor, pero la
               CLASE hay que ponerla aca: DataTables arma los <td> y no copia
               las clases del <th>. Sin esto, el ancho fijo y el centrado no se
               aplican a las celdas del cuerpo, y el clic en cualquier parte de
               la celda -no solo en el cuadradito- no funciona.

               orderable false: ordenar por el checkbox no significa nada. */
            targets: 0,
            className: 'col-sel',
            orderable: false
        },
        {
            targets: settings.linkColumnIndex,
            render: function (data, type, row) {

                /* Solo el render de pantalla lleva el enlace: para exportar a
                   Excel/CSV o para ordenar queremos el valor crudo, no el <a>. */
                if (type !== 'display') {
                    return data;
                }

                /* El controlador devuelve aaData como arrays POSICIONALES
                   (el foreach hace $sub_array[] = $valor), por lo tanto
                   row['codigo_compra'] es undefined y quedaba data-id="undefined".
                   Si la fila viniera asociativa se usa la clave; si no, se toma
                   el valor de la propia columna del enlace. */
                /* El codigo del registro, en orden de preferencia:

                   1. la clave por nombre, si la fila viniera asociativa;
                   2. la columna de identidad -idColumnIndex-, que es la que
                      sirve cuando el enlace NO esta sobre la columna del
                      codigo (Compras: el enlace va en NUMERO OC y el codigo
                      sale de CODIGO COMPRAS, que esta escondida);
                   3. el valor de la propia celda, que es el caso de siempre.

                   Sin el punto 2, esconder la columna del codigo dejaba el
                   enlace mandando al servidor el texto de la celda de al lado
                   -una fecha, un numero de OC- y el procedimiento contestaba
                   "Error al convertir el tipo de datos nvarchar a int". */
                var codigo;
                if (row && row[settings.linkDataAttr] !== undefined) {
                    codigo = row[settings.linkDataAttr];
                } else if (row && settings.idColumnIndex !== undefined
                           && settings.idColumnIndex !== settings.linkColumnIndex
                           && row[settings.idColumnIndex] !== undefined) {
                    codigo = row[settings.idColumnIndex];
                } else {
                    codigo = data;
                }

                if (codigo === undefined || codigo === null) {
                    codigo = '';
                }

                return '<a href="#" class="' + settings.linkClass + '" data-id="' +
                    String(codigo).replace(/"/g, '&quot;') + '">' + data + '</a>';
            }
        }
    ];

    var tabla = $(settings.tableId).DataTable({
        processing: true,
        serverSide: true,
        /* dom SIN la 'f': la caja "Buscar:" de DataTables no se dibuja.

           Cada letra es un bloque que DataTables pinta alrededor de la
           tabla: B botones, f el buscador, r el "Procesando", t la tabla,
           i la informacion, p el paginado.

           Aca la 'f' era directamente un engranaje suelto: estaba junto a
           searching: false, o sea que se dibujaba una caja de busqueda con
           la busqueda APAGADA. En las veinte pantallas que usan este
           archivo se podia escribir ahi y no pasaba absolutamente nada.

           Para buscar esta el boton Opciones de cada pantalla, que consulta
           contra la base y por campo. */
        dom: 'Brtip',
        ordering: false,
        searching: false,
        paging: false,
        info: false,
        scrollX: true,

        /* fixedHeader estaba en true y es INCOMPATIBLE con scrollY.

           Con scrollY, DataTables ya parte la tabla en dos: el encabezado
           queda en su propia <table> arriba y el cuerpo scrollea debajo, o
           sea que el encabezado YA queda fijo. FixedHeader encima de eso
           clona el <thead> una tercera vez y lo posiciona flotando con
           anchos calculados en otro momento: ese clon es el que salia
           corrido respecto de las filas. Con scrollY no hace falta. */
        fixedHeader: false,
        scrollY: "400px",
        scrollCollapse: true,
        responsive: false,
        autoWidth: false,
        order: settings.order,
        buttons: [
            {
                extend: 'excelHtml5',
                title: settings.exportTitle,
                className: 'd-none',
                attr: { id: 'btnExcelHidden' }
            },
            {
                extend: 'csvHtml5',
                title: settings.exportTitle,
                className: 'd-none',
                attr: { id: 'btnCsvHidden' }
            }
        ],
        columnDefs: (settings.columnDefs || defaultColumnDefs).concat(
            columnasOcultas.length
                ? [{ targets: columnasOcultas, visible: false, searchable: false }]
                : []
        ),
        ajax: {
            url: settings.ajaxUrl,
            type: "post"
        },
        destroy: true,
        language: {
            sProcessing: "Procesando...",
            sZeroRecords: "No se encontraron resultados",
            sEmptyTable: "Ningún dato disponible en esta tabla",
            sLoadingRecords: "Cargando..."
        },
        drawCallback: function(settings) {
            var total = this.api().rows().count();
            $(config.totalLabelId || '#totalRegistros').text("Total de registros: " + total);

            /* Los anchos del encabezado se calculan cuando se dibuja la
               tabla. La primera vez el cuerpo todavia esta vacio -las filas
               llegan por ajax-, asi que se calculan sobre la nada y despues
               no se vuelven a tocar: por eso los titulos no coincidian con
               las columnas. Recalcularlos en cada draw, que es cuando YA
               estan las filas, es lo que los alinea. */
            this.api().columns.adjust();
        }
    });

    /* ======= MENÚ PERSONALIZADO =======

       EL "EXPORTAR A" NO SE ABRIA EN NINGUN MODULO.

       Este menu usaba <li class="dropdown-submenu">, y Bootstrap 5 NO TRAE
       menus anidados: ninguna hoja de estilos de Bootstrap define esa clase,
       asi que el <ul> de adentro nunca recibia .show ni quedaba posicionado.
       El "Exportar a" estaba en el HTML, se veia, y al apretarlo no pasaba
       nada. Como este archivo lo usan casi todos los modulos, la exportacion
       estaba muerta en casi todo el sistema.

       Se resuelve con el mismo patron que ya funciona en Usuarios y Roles
       desde el 2026-09-28: clase propia .submenu-exportar, un estilo propio y
       el clic a mano. Ver claude/barra-de-la-grilla-y-cache.md.
       ======================================================================= */
    /* ===================================================================
       LA BARRA SE ARMA EN UNA FUNCION, Y SE LLAMA DESDE DOS LADOS.

       El filtro de cada modulo NO filtra sobre la tabla: la REARMA, con
       otro $('#tabla_datos').DataTable({...}). Al rearmarla, DataTables
       tira el contenedor .dt-buttons y lo rehace desde SU configuracion, y
       se lleva puesto este menu. El sintoma engana: la pantalla arranca
       bien y se rompe recien despues de tocar el filtro, asi que mirandola
       recien cargada parece estar arreglada.

       Por eso hacen falta los dos caminos:

       1. la llamada directa de abajo, que cubre el arranque;
       2. un enganche a init.dt, el evento que DataTables dispara CADA vez
          que una tabla se inicializa, venga de donde venga.

       Y solo init.dt no alcanza: con serverSide ese evento espera a que
       termine la primera carga por ajax, y si ese ajax falla -sesion
       vencida- no llega nunca. Justo cuando mas falta hace el menu.

       La funcion borra el menu anterior antes de poner el nuevo, asi que
       llamarla de mas no duplica nada.
       =================================================================== */
    function barraDeOpciones() {

    /* SOLO LA BARRA DEL LISTADO, NO LA DE LOS GRID DE DETALLE.

       Esto decia $('.dt-buttons') a secas. En las pantallas que tienen un
       segundo DataTable adentro del modal -Compras, Solicitud de Compra,
       Recepcion- ese grid dibuja su PROPIA .dt-buttons, con "Agregar fila"
       y "Eliminar filas". El selector sin acotar le colgaba el menu
       Opciones tambien ahi, asi que el detalle de una compra que se esta
       cargando ofrecia "Insertar Campos" y "Exportar a Excel": dos cosas
       que no tienen ningun sentido sobre un detalle en edicion.

       Peor todavia con el enganche a init.dt de mas abajo: el grid del
       detalle se inicializa al abrir el modal, eso dispara init.dt, y la
       funcion volvia a correr sobre TODAS las barras de la pagina.

       Acotado al wrapper de la tabla del listado, que es la unica que
       tiene que ofrecer insertar campos y exportar. */
    var $barra = $(settings.tableId + '_wrapper .dt-buttons').first();
    if (!$barra.length) { return; }

    $barra.find('.dropdown').remove();   /* sin esto, filtrar duplica el menu */

    $barra.append(`
      <div class="dropdown d-inline-block ms-2">
        <button class="dt-button btn btn-light btn-sm dropdown-toggle"
          type="button" id="btnOpciones" data-bs-toggle="dropdown" aria-expanded="false"
          data-bs-auto-close="outside"
          style="font-size: 14px; padding: 6px 12px; height: 40px;">
          Opciones
        </button>
        <ul class="dropdown-menu">
          <li><a class="dropdown-item" href="#" id="btn-insert">Insertar Campos</a></li>
          <li><hr class="dropdown-divider"></li>
          <li class="submenu-exportar">
            <a class="dropdown-item dropdown-toggle" href="#" id="abrirExportar"
               aria-expanded="false">Exportar a</a>
            <ul class="dropdown-menu">
              <li><a class="dropdown-item" href="#" id="exportExcel">Excel</a></li>
              <li><a class="dropdown-item" href="#" id="exportCsv">CSV</a></li>
            </ul>
          </li>
        </ul>
      </div>
    `);

    /* El estilo va una sola vez y con nombre propio, para no pisar nada de
       Bootstrap ni de la plantilla. En pantalla chica el submenu pasa a
       estatico e indentado, que es lo unico que entra. */
    if (!document.getElementById('estilo-submenu-exportar')) {
        $('head').append(
            '<style id="estilo-submenu-exportar">' +
            '.submenu-exportar { position: relative; }' +
            '.submenu-exportar > .dropdown-menu { top: 0; left: 100%; margin-top: -.5rem; }' +
            '@media (max-width: 575.98px) {' +
            '  .submenu-exportar > .dropdown-menu { position: static; left: auto;' +
            '    margin-top: 0; border: 0; padding-left: 1rem; }' +
            '}' +
            '</style>');
    }

    /* DOS COSAS MANTIENEN ABIERTO EL MENU DE ARRIBA, y hacen falta las dos:

       1. data-bs-auto-close="outside" en el boton Opciones, arriba. Por
          defecto Bootstrap cierra el menu con CUALQUIER clic adentro, asi que
          el submenu se abria y se cerraba en el mismo clic.

       2. El handler atado DIRECTO al elemento, no delegado en document.
          Delegado corre cuando el evento YA llego a document, que es donde
          escucha Bootstrap: el stopPropagation llega tarde. El sintoma es un
          submenu con .show puesto pero de tamano cero, porque su menu padre
          ya se cerro. */
    $('#abrirExportar').on('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        var sub = $(this).next('.dropdown-menu');
        sub.toggleClass('show');
        $(this).attr('aria-expanded', sub.hasClass('show') ? 'true' : 'false');
    });

    /* Con auto-close="outside" el menu no se cierra solo al elegir: quedaria
       abierto tapando la grilla. */
    function cerrarOpciones() {
        $('.submenu-exportar > .dropdown-menu').removeClass('show');
        $('#abrirExportar').attr('aria-expanded', 'false');
        var boton = document.getElementById('btnOpciones');
        if (boton && window.bootstrap && bootstrap.Dropdown) {
            bootstrap.Dropdown.getOrCreateInstance(boton).hide();
        }
    }

    /* Al cerrarse el menu principal el submenu tiene que quedar cerrado: si
       no, la proxima vez que se abra Opciones aparece ya desplegado.

       VA UNA SOLA VEZ: este handler cuelga de document, que no se rearma
       nunca. Sin la guarda se acumularia uno por cada vez que se rehace la
       tabla, o sea uno por cada filtrada. */
    if (!window.__submenuExportarEnganchado) {
        window.__submenuExportarEnganchado = true;
        $(document).on('hidden.bs.dropdown', function () {
            $('.submenu-exportar > .dropdown-menu').removeClass('show');
            $('#abrirExportar').attr('aria-expanded', 'false');
        });
    }

    $('#exportExcel').on('click', function(e){
        e.preventDefault();
        cerrarOpciones();
        $('#btnExcelHidden').click();
    });
    $('#exportCsv').on('click', function(e){
        e.preventDefault();
        cerrarOpciones();
        $('#btnCsvHidden').click();
    });

    }   /* fin de barraDeOpciones */

    /* 1. el arranque */
    barraDeOpciones();

    /* 2. cada vez que CUALQUIER tabla se vuelva a inicializar.

       La guarda es imprescindible: sin ella se engancharia un handler mas
       por cada vez que se arma la tabla, o sea uno por cada filtrada, y
       todos correrian en la siguiente. */
    if (!window.__barraOpcionesEnganchada) {
        window.__barraOpcionesEnganchada = true;
        $(document).on('init.dt', function () { barraDeOpciones(); });
    }

    /* ======= SCROLL FIJO =======

       Aca habia un
           $(settings.tableId).width($(settings.tableId).parent().width());
       Le pisaba el ancho a la <table> DESPUES de que DataTables calculara el
       suyo. Con scrollX el encabezado y el cuerpo son dos <table> distintas y
       DataTables las mantiene del MISMO ancho; cambiarle el ancho a una sola
       las desacopla, y los titulos quedan corridos respecto de las celdas.
       El ancho lo maneja DataTables. */

    /* Al cambiar el tamano de la ventana hay que recalcular: si no, el
       encabezado se queda con los anchos del tamano anterior. El timeout
       junta la rafaga de eventos del arrastre en una sola pasada. */
    var _timerAncho = null;
    $(window).off('resize.tablaDatos').on('resize.tablaDatos', function () {
        clearTimeout(_timerAncho);
        _timerAncho = setTimeout(function () { tabla.columns.adjust(); }, 150);
    });

    const tableContainer = $('.dataTables_scrollBody')[0] || $(settings.tableId).parent()[0];
    document.addEventListener('keydown', (e) => {
        if (e.key === 'ArrowRight') tableContainer.scrollLeft += 50;
        if (e.key === 'ArrowLeft')  tableContainer.scrollLeft -= 50;
        if (e.key === 'ArrowDown')  tableContainer.scrollTop += 50;
        if (e.key === 'ArrowUp')    tableContainer.scrollTop -= 50;
    });

    return tabla; // devolvemos la instancia por si se necesita manipular después
}

// Uso:




/* Todos los checkboxes de fila que hay DE VERDAD.

   Con scrollX/scrollY, DataTables parte la tabla en dos y CLONA el <table>
   para el encabezado: quedan DOS elementos con id="tabla_datos" en la pagina.
   jQuery resuelve $('#tabla_datos ...') con getElementById, que devuelve el
   PRIMERO -el clon del encabezado, cuyo tbody tiene una fila de medicion y
   nada mas-. Por eso "marcar todas" marcaba una sola fila de seis.

   Se busca dentro de .dataTables_scrollBody, que es el contenedor de las
   filas reales; si la tabla no esta partida -sin scroll- se cae al selector
   de siempre. */
function filasCheck() {
    var $b = $('.dataTables_scrollBody .fila-check');
    return $b.length ? $b : $('#tabla_datos tbody .fila-check');
}


/* OJO CON LOS SELECTORES DE ABAJO: van por CLASE, sin #tabla_datos.

   Con scrollX/scrollY, DataTables parte la tabla en dos y clona el <table>
   para el encabezado. El clon NO conserva el id: queda un <table> sin id
   dentro de .dataTables_scrollHeadInner, y otro sin id dentro de
   .dataTables_scrollBody. O sea que '#tabla_datos .check-todas' no encuentra
   NADA, y el handler no se dispara nunca.

   Es el mismo motivo por el que Filtro.js escucha el clic de las cabeceras en
   '#tabla_datos_wrapper thead th' y no solo en '#tabla_datos thead th'.
   ========================================================================= */

/* =========================================================================
   COLUMNA DE SELECCION - los handlers, una sola vez para todos los modulos

   La celda con el checkbox la arma el controlador, igual que el resto de las
   celdas: DataTables mapea aaData por POSICION, asi que una columna que el
   servidor no manda queda como "Requested unknown parameter".

   Los tres handlers cuelgan de document y no de la tabla: #tabla_datos se
   destruye y se vuelve a crear en cada recarga.
   ========================================================================= */
$(document).on('change', '.fila-check', function () {
    $(this).closest('tr').toggleClass('fila-seleccionada', this.checked);
    var total = filasCheck().length;
    var marcadas = filasCheck().filter(':checked').length;
    var $todas = $('.check-todas');   // hay uno por cada copia del encabezado
    $todas.prop('checked', total > 0 && marcadas === total);
    /* El estado intermedio: hay algunas marcadas pero no todas. Sin esto el
       checkbox del encabezado miente. */
    $todas.prop('indeterminate', marcadas > 0 && marcadas < total);
});

$(document).on('change', '.check-todas', function () {
    var marcar = this.checked;
    $(this).prop('indeterminate', false);
    filasCheck().each(function () {
        this.checked = marcar;
        $(this).closest('tr').toggleClass('fila-seleccionada', marcar);
    });
});

/* Al hacer clic en cualquier lado de la celda, no solo en el cuadradito:
   el checkbox es chico y errarle es molesto. */
$(document).on('click', 'td.col-sel', function (e) {
    if (e.target.tagName === 'INPUT') { return; }
    var $c = $(this).find('.fila-check');
    $c.prop('checked', !$c.prop('checked')).trigger('change');
});

/* Cada recarga trae filas nuevas y sin marcar: el checkbox del encabezado
   tiene que volver a cero, si no queda marcado sobre una lista que no lo
   esta. */
$(document).on('draw.dt', '#tabla_datos', function () {
    $('.check-todas').prop({ checked: false, indeterminate: false });
});
