/* =========================================================================
   CENTROS DE COSTO - comportamiento de la pantalla

   Mismo esqueleto que funciones_unidades.js, con los errores que alla se
   fueron arreglando ya corregidos de entrada:

     - el usuario NO viaja desde el HTML (lo toma el servidor de la sesion)
     - el cartel de exito y el reload esperan la respuesta, no corren antes
     - una sola inicializacion de DataTables, via initTablaDatos
     - el titulo y el boton Eliminar se limpian al apretar Nuevo
   ========================================================================= */

var CONFIG_LISTADO = {
    tableId:         '#tabla_datos',
    ajaxUrl:         '../../controladores/centro_costo.php?op=listar',
    exportTitle:     'Centros de Costo',
    linkColumnIndex: 1,   /* la 0 es la columna de seleccion */
    linkClass:       'cc-link',
    linkDataAttr:    'codigo_centro_costo'
};

$(document).ready(function () {

    /* errMode 'none' seria "callar el error", no manejarlo: si el endpoint
       devuelve un fatal de PHP en vez de JSON, la tabla se queda con las
       filas viejas y el usuario cree que eso es el resultado. */
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {
        console.error('[DataTables] ' + message);
        if (typeof Swal === 'undefined') { return; }
        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvio una respuesta que no se pudo interpretar, '
                + 'asi que lo que ves en pantalla puede no estar actualizado.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO);
});


/* Abrir un registro desde el enlace del codigo.

   Delegado en document: #tabla_datos se destruye y se vuelve a crear en cada
   recarga, asi que el handler no puede colgar del elemento. */
$(document).on('click', '#tabla_datos .cc-link', function (e) {
    e.preventDefault();
    var codigo = $(this).data('id');
    if (codigo === undefined || codigo === null || codigo === '' || codigo === 'undefined') {
        codigo = $.trim($(this).text());
    }
    if (codigo === '') { return; }
    $('#lbltitulo').html('Editar Registro');
    editar(codigo);
});


/* =========================================================================
   NUEVO REGISTRO
   ========================================================================= */
$(document).on('click', '#btnnuevo', function () {
    $('#cc_form')[0].reset();
    $('#codigo_centro_costo').val('');
    $('#lbltitulo').html('Nuevo Registro');
    $('#btneliminar').hide();
    $('#aud_fecha_alta, #aud_creada_por, #aud_fecha_modificacion, #aud_modificada_por, #aud_fecha_baja').val('');

    /* El estado arranca en Activo y no en "Seleccione estado": un centro de
       costo que se acaba de crear esta activo, y obligar a elegirlo es pedir
       un dato que ya se sabe. El usuario lo puede cambiar igual. */
    marcarEstadoActivo();

    setTimeout(actualizarPestanaAuditoria, 0);
    $('#modalcc').modal('show');
});

/* El combo de estados es el catalogo generico de 40 filas con repetidos, asi
   que se busca por TEXTO y no por un codigo escrito a mano: el 6 es Activo
   hoy, pero el codigo depende de como quedo sembrada la tabla. */
function marcarEstadoActivo() {
    var $sel = $('#codesta');
    var $act = $sel.find('option').filter(function () {
        return $.trim($(this).text()).toLowerCase() === 'activo';
    }).first();
    if ($act.length) { $sel.val($act.val()); }
}


/* =========================================================================
   EL BOTON ELIMINAR, solo cuando hay un registro abierto.

   Se engancha a 'shown' Y a ajaxComplete: editar() llena el campo dentro de
   un $.post, que termina DESPUES de que el modal se muestra. Sin el segundo,
   el boton quedaria oculto al abrir para editar.
   ========================================================================= */
function actualizarBotonEliminar() {
    var hay = $.trim(String($('#codigo_centro_costo').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}
$(document).on('shown.bs.modal', '#modalcc', actualizarBotonEliminar);
$(document).ajaxComplete(actualizarBotonEliminar);


/* =========================================================================
   ELIMINAR

   Es baja logica: las compras ya cargadas guardan el centro de costo, y
   borrarlo de verdad dejaria esas compras apuntando a algo que no existe. El
   texto del cartel lo dice, para que nadie espere que desaparezca.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_centro_costo').val() || ''));
    if (codigo === '') {
        console.error('[CentrosCosto] Eliminar sin codigo cargado.');
        return;
    }

    Swal.fire({
        title: 'Dar de baja',
        text: '¿Dar de baja el centro de costo N° ' + codigo + '? '
            + 'Deja de ofrecerse en las compras nuevas; las ya cargadas lo conservan.',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, dar de baja',
        cancelButtonText: 'No'
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: '../../controladores/centro_costo.php?op=eliminar',
            type: 'post',
            /* El token tambien en el borrado: es una escritura, y el servidor
               la rechaza sin el. */
            data: { codigo_centro_costo: codigo, csrf: $('#cc_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Centros de Costo',
                            text: (data && data.error) ? data.error : 'No se pudo dar de baja.',
                            icon: 'error' });
                return;
            }
            $('#modalcc').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Centros de Costo', text: 'Centro dado de baja', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo dar de baja.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[CentrosCosto] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Centros de Costo', text: msg, icon: 'error' });
        });
    });
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
function guardar(e){
    e.preventDefault();

    $.ajax({
        url: '../../controladores/centro_costo.php?op=guardar',
        type: 'POST',
        data: new FormData($('#cc_form')[0]),
        contentType: false,
        processData: false,
        /* dataType json: sin esto, un fatal de PHP llega con codigo 200 y
           cuerpo HTML, jQuery lo da por bueno, y el cartel de exito sale
           igual sobre algo que no se guardo. */
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({ title: 'Centros de Costo',
                        text: (data && data.error) ? data.error : 'No se pudo guardar.',
                        icon: 'error' });
            return;
        }
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        $('#modalcc').modal('hide');
        Swal.fire({ title: 'Centros de Costo', text: 'Registro confirmado', icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
        console.error('[CentrosCosto] guardar fallo: HTTP ' + xhr.status);
        Swal.fire({ title: 'Centros de Costo', text: msg, icon: 'error' });
    });
}

$('#cc_form').on('submit', function (e) { guardar(e); });


/* =========================================================================
   ABRIR UN REGISTRO
   ========================================================================= */
function editar(codigo_centro_costo){
    $.post('../../controladores/centro_costo.php?op=mostrar',
           { codigo_centro_costo: codigo_centro_costo },
           function (data) {
        try { data = JSON.parse(data); } catch (err) {
            console.error('[CentrosCosto] mostrar devolvio algo que no es JSON.');
            return;
        }
        if (!data || data.error) {
            Swal.fire({ title: 'Centros de Costo',
                        text: (data && data.error) ? data.error : 'No se pudo abrir.',
                        icon: 'error' });
            return;
        }
        $('#codigo_centro_costo').val(data.codigo_centro_costo);
        $('#nombre_centro_costo').val(data.nombre_centro_costo);
        $('#descripcion').val(data.descripcion || '');
        /* #codesta y no #nomesta: el combo del formulario es
           <select id="codesta">. Con el id equivocado el Estado quedaba en
           "Seleccione estado" aunque el registro tuviera uno, y al guardar el
           navegador frenaba por el required. */
        $('#codesta').val(data.codesta);
    });

    $('#modalcc').modal('show');
}


/* =========================================================================
   PESTANAS Y AUDITORIA
   ========================================================================= */

/* Fecha y hora de los sellos, o una raya si no hay dato. La raya y no un
   espacio en blanco: un campo vacio se lee como "todavia no cargue esto", y
   una raya como "no aplica". */
function fechaHora(valor) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + ' ' + m[4] + ':' + m[5];
}

$(document).on('click', '#nav_cc .tab-compras', function () {
    var $b = $(this);
    $('#nav_cc .tab-compras').removeClass('activa').each(function () {
        $('#' + $(this).data('panel')).hide();
    });
    $b.addClass('activa');
    $('#' + $b.data('panel')).show();
});

/* Llena los cinco campos con lo que devolvio el servidor.

   Se engancha a ajaxSuccess y no se toca editar(): asi este bloque es
   identico en todos los modulos y no hay que acordarse de agregarlo adentro
   de cada editar(). */
$(document).ajaxSuccess(function (e, xhr, opts) {
    if (!opts || !/centro_costo\.php\?op=mostrar/.test(opts.url || '')) { return; }
    var d;
    try { d = (typeof xhr.responseJSON === 'object' && xhr.responseJSON) || JSON.parse(xhr.responseText); }
    catch (err) { return; }
    if (!d) { return; }
    $('#aud_fecha_alta').val(fechaHora(d.fecha_alta));
    $('#aud_creada_por').val(d.creado_por || '—');
    $('#aud_fecha_modificacion').val(fechaHora(d.fecha_modificacion));
    $('#aud_modificada_por').val(d.modificado_por || '—');
    $('#aud_fecha_baja').val(fechaHora(d.fecha_baja));
});

/* La pestana Auditoria, solo cuando hay algo que auditar. En un alta los
   cinco campos salen vacios: son los sellos de lo que paso, y todavia no
   paso nada. Se oculta la PESTANA y no los campos: una solapa vacia es peor
   que ninguna. */
function actualizarPestanaAuditoria() {
    var hay = $.trim(String($('#codigo_centro_costo').val() || '')) !== '';
    var $tab = $('#nav_cc [data-panel="cc-auditoria"]');
    $tab.toggle(hay);
    if (!hay && $tab.hasClass('activa')) {
        $('#nav_cc .tab-compras').first().trigger('click');
    }
}

/* Al abrir el modal se vuelve siempre a la primera pestana: quien dejo
   abierta Auditoria y abre otro registro veria el formulario "vacio" porque
   los campos estan en la solapa de al lado. */
$(document).on('show.bs.modal', '#modalcc', function () {
    $('#nav_cc .tab-compras').first().trigger('click');
});
$(document).on('shown.bs.modal', '#modalcc', actualizarPestanaAuditoria);
$(document).ajaxComplete(actualizarPestanaAuditoria);
