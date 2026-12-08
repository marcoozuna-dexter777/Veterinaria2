/* =========================================================================
   Filtro.js  —  clase reutilizable del filtro por columna
   -------------------------------------------------------------------------
   Hermano de Listar.js: igual que initTablaDatos() centraliza el LISTADO,
   initFiltroTabla() centraliza el FILTRO, para no volver a copiar y pegar
   filtro_almacen.js / filtro_ciudad.js / filtro_marcas.js... en cada modulo.

   Lee los mismos campos del modal que miFuncion1/miFuncion2 de
   filtro_almacen.js. Lo unico que cambia de un modulo a otro son las urls
   (filtrar13/borrar13, filtrar7/borrar7...), asi que eso es lo que se pasa
   por parametro:

       initFiltroTabla({
           urlListado: '../../controladores/compras.php?op=listar',
           urlFiltrar: '../../compartidos/funciones2.php?op=filtrar13',
           urlBorrar:  '../../compartidos/funciones2.php?op=borrar13'
       });

   NO se destruye ni se vuelve a crear el DataTable: se le cambia la url del
   ajax a la instancia que ya existe y se recarga, igual que hace
   recargarListadoCompras() al cerrar el modal. Por eso el listado filtrado
   conserva el menu "Opciones", el scroll y el enlace de la primera columna,
   y no aparecen botones nuevos.

   Los ids del modal (#filtro, #inputId, #inputId2, mema, #campos) NO son
   parametros: son los mismos para todos los modulos porque el modal es uno
   solo, el de vistas/html/filtro_tabla.php.
   ========================================================================= */

function initFiltroTabla(config) {

    var cfg = $.extend({
        tableId:    '#tabla_datos',
        formId:     '#filtro_form1',
        modalId:    '#modalfiltro1',
        urlListado: null,          // endpoint normal, al que se vuelve al borrar
        urlFiltrar: null,          // OBLIGATORIO: ...?op=filtrar13
        urlBorrar:  null           // OBLIGATORIO: ...?op=borrar13
    }, config);

    if (!cfg.urlFiltrar || !cfg.urlBorrar) {
        console.error('[Filtro] Faltan urlFiltrar y/o urlBorrar en la config.');
        return;
    }

    /* Parametros del filtro vigente. En null la tabla se comporta como el
       listado normal. */
    var datosFiltro = null;

    /* Se inyectan en CADA peticion de la tabla, no en la config del ajax:
       asi el ajax.reload() que hace el modulo por su cuenta (en Compras, al
       cerrar el modal de la compra) vuelve a mandar el filtro vigente y el
       listado no se desfiltra solo. */
    $(cfg.tableId).on('preXhr.dt', function (e, s, data) {
        if (datosFiltro) { $.extend(data, datosFiltro); }
    });

    /* ---- Click en una cabecera: abrir el modal con esa columna ----
       Se escucha dentro del _wrapper y no solo en '#tabla_datos thead th'
       porque con scrollX/scrollY DataTables saca el <thead> visible a
       .dataTables_scrollHead, en una tabla SIN id: el selector clasico no lo
       alcanza y el filtro parece "no andar". */
    $(document).on('click', cfg.tableId + '_wrapper thead th, ' + cfg.tableId + ' thead th', function () {
        var encabezado = $.trim($(this).text());
        if (encabezado === '') { return; }
        $('#campos').text(encabezado);
        $(cfg.modalId).modal('show');
    });

    /* ---- Aplicar Filtro (submit del modal) = miFuncion1 ---- */
    $(document).on('submit', cfg.formId, function (e) {
        e.preventDefault();

        var operador = $('#filtro').val();

        /* "Es uno de" y "No es uno de": el valor no sale de un input sino de
           las etiquetas que cargo el usuario. Viajan en el mismo campo
           'valor', separadas por salto de linea, porque asi las parte el
           procedimiento con STRING_SPLIT y arma el IN / NOT IN escapando cada
           una por separado. No se inventa un campo nuevo: el resto del camino
           -PHP, procedimiento, tabla- queda igual para los ocho operadores. */
        var esLista = (typeof window.filtroEsOperadorLista === 'function')
            && window.filtroEsOperadorLista(operador);

        var valor = (esLista && typeof window.filtroValoresLista === 'function')
            ? window.filtroValoresLista().join('\n')
            : $('#inputId').val();

        /* Aplicar con la lista vacia no tiene sentido: la columna no filtraria
           nada y quien lo hizo se queda esperando un resultado distinto. Se
           avisa y no se manda, en vez de dejarlo pasar en silencio. */
        if (esLista && valor === '') {
            if (typeof Swal !== 'undefined') {
                Swal.fire({
                    title: 'Falta cargar valores',
                    text: 'Agrega al menos un valor a la lista, o elegi otro operador.',
                    icon: 'info'
                });
            }
            return;
        }

        datosFiltro = {
            tabla:        $(cfg.tableId).attr('name'),
            nombrecampos: $.trim($('#campos').text()),
            filtro:       operador,
            tipo:         $.trim($('#filtro option:selected').text()),
            valor:        valor,
            valor2:       $('#inputId2').val(),
            orden:        $("input[name='mema']:checked").val() || 'asc',

            /* El usuario NO viaja aca: lo pone el servidor desde la sesion.
               Si lo mandara el formulario, cualquiera podria escribirle el
               filtro a otra persona editando el POST. */
            fijado:       $('#fijarFiltro').is(':checked') ? '1' : '0'
        };

        console.log('[Filtro] aplicando', datosFiltro);

        /* Se pasa un callback en vez de null para poder mirar lo que contesto
           el servidor.

           Why: si el endpoint devuelve JSON pero sin aaData -por ejemplo un
           {"error": ...}- DataTables no lo considera un fallo: simplemente
           pinta cero filas, o deja las de antes. El usuario ve un listado que
           no corresponde al filtro que pidio y no tiene forma de saberlo.

           El otro caso, que el servidor conteste HTML (un fatal de PHP), ni
           siquiera llega aca: DataTables no puede parsearlo y va por
           $.fn.dataTable.ext.errMode, que en funciones_compras.js ahora si
           avisa. Entre los dos queda cubierto. */
        $(cfg.tableId).DataTable().ajax.url(cfg.urlFiltrar).load(function (json) {

            if (json && $.isArray(json.aaData)) { return; }

            console.error('[Filtro] respuesta inesperada del servidor:', json);

            if (typeof Swal !== 'undefined') {
                Swal.fire({
                    title: 'El filtro no se pudo aplicar',
                    text: 'El servidor no devolvio resultados validos, asi que la '
                        + 'lista que ves NO esta filtrada. Volve a intentar; si '
                        + 'sigue igual, avisale al administrador.',
                    icon: 'error'
                });
            }
        }, false);
    });

    /* ---- Borrar Filtro (reset del modal) = miFuncion2 ---- */
    $(document).on('reset', cfg.formId, function () {

        datosFiltro = {
            tabla1:        $(cfg.tableId).attr('name'),
            nombrecampos1: $.trim($('#campos').text())
        };

        /* Si la columna esta fijada el servidor no la borra, y el listado
           vuelve igual que antes. Sin decir nada eso se lee como que el boton
           no anda, asi que se avisa. */
        if ($('#fijarFiltro').is(':checked') && typeof Swal !== 'undefined') {
            Swal.fire({
                title: 'Este filtro esta fijado',
                text: 'Para poder borrarlo, destilda "Fijar este filtro", aplica, y recien despues borralo.',
                icon: 'info'
            });
        }

        console.log('[Filtro] borrando', datosFiltro);

        /* Dos pasos, y los dos hacen falta:

           1. urlBorrar (borrar10 / borrar13) es el UNICO que borra el filtro
              guardado del usuario. Si no se lo llama, la proxima vez que se
              abra esa columna el modal aparece con el filtro viejo cargado.

           2. Pero lo que borrarN devuelve NO es lo mismo que muestra el
              listado del modulo: arma la consulta por su cuenta y no oculta
              lo dado de baja. Por eso en Marcas se veian 5 registros, se
              filtraba, se apretaba Borrar Filtro y aparecian 7.

           Asi que se borra con el primero y se vuelve a pedir con el segundo.
           Son dos peticiones, si: es el precio de que el boton deje la
           pantalla EXACTAMENTE como estaba al entrar. */
        $(cfg.tableId).DataTable().ajax.url(cfg.urlBorrar).load(function () {

            datosFiltro = null;

            if (cfg.urlListado) {
                $(cfg.tableId).DataTable().ajax.url(cfg.urlListado).load(null, false);
            }
        }, false);
    });

    /* ---- APLICAR UN FILTRO YA GUARDADO, sin pasar por el modal ----

       Lo usa vistas_grilla.js para las vistas guardadas. Hasta ahora el
       unico camino para filtrar era que alguien apretara "Aplicar" en el
       modal, y cfg es local a esta funcion, asi que desde afuera no habia
       forma de pedirle a la tabla que se filtrara.

       Por que hace falta: la grilla arranca SIEMPRE por el listado normal,
       que no mira los filtros guardados del usuario -eso es lo que dice el
       comentario de datosFiltro, mas arriba-. Restaurar las filas de
       TablaTemporalFiltros no alcanza; hay que volver a llamar a filtrar.

       Un solo filtro alcanza para aplicar la vista entera: filtrar_todo
       arma el WHERE con TODAS las columnas guardadas del usuario para esa
       tabla, no solo con la que se le manda.

       Se guarda en datosFiltro -y no se manda suelto- para que el
       ajax.reload() que hace cada modulo por su cuenta siga mandando el
       filtro, igual que cuando se filtra desde el modal. Si no, cualquier
       recarga desfiltraria la tabla sola. */
    window.filtroAplicarGuardado = function (datos, cuandoTermine) {
        if (!datos || !datos.nombretabla) { return; }

        datosFiltro = {
            tabla:        $(cfg.tableId).attr('name'),
            nombrecampos: datos.nombretabla,
            filtro:       datos.filtro || '=',
            tipo:         datos.tipo   || '',
            valor:        datos.valor  === null || datos.valor === undefined ? '' : datos.valor,
            valor2:       datos.valor2 === null || datos.valor2 === undefined ? '' : datos.valor2,
            orden:        datos.orden  || 'asc',
            fijado:       '0'
        };

        $(cfg.tableId).DataTable().ajax.url(cfg.urlFiltrar).load(function (json) {
            if (!json || !$.isArray(json.aaData)) {
                console.error('[Filtro] la vista guardada no se pudo aplicar:', json);
            }
            if (typeof cuandoTermine === 'function') { cuandoTermine(json); }
        }, false);
    };
}
