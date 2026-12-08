/* =========================================================================
   CARGOS - comportamiento de la pantalla

   Mismo esqueleto que funciones_centro_costo.js:

     - el usuario NO viaja desde el HTML (lo toma el servidor de la sesion)
     - el cartel de exito y el reload esperan la respuesta, no corren antes
     - una sola inicializacion de DataTables, via initTablaDatos
     - el titulo y el boton de baja se limpian al apretar Nuevo

   Necesita, en este orden: jQuery, Bootstrap, DataTables, Listar.js y
   SweetAlert2.
   ========================================================================= */

var CONFIG_LISTADO = {
    tableId:         '#tabla_datos',
    ajaxUrl:         '../../controladores/cargos.php?op=listar',
    exportTitle:     'Cargos',
    linkColumnIndex: 1,   /* la 0 es la columna de seleccion */
    linkClass:       'ca-link',
    linkDataAttr:    'codcar'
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
$(document).on('click', '#tabla_datos .ca-link', function (e) {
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
    $('#ca_form')[0].reset();
    $('#codcar').val('');
    $('#lbltitulo').html('Nuevo Registro');
    $('#btneliminar').hide();
    $('#ca_ocupado').hide().text('');
    $('#modalcargo').modal('show');
});


/* =========================================================================
   EL BOTON DE BAJA, solo cuando hay un registro abierto.

   Se engancha a 'shown' Y a ajaxComplete: editar() llena el campo dentro de
   un $.post, que termina DESPUES de que el modal se muestra. Sin el segundo,
   el boton quedaria oculto al abrir para editar.
   ========================================================================= */
function actualizarBotonEliminar() {
    var hay = $.trim(String($('#codcar').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}
$(document).on('shown.bs.modal', '#modalcargo', actualizarBotonEliminar);
$(document).ajaxComplete(actualizarBotonEliminar);


/* =========================================================================
   DAR DE BAJA

   Es baja logica: los empleados ya cargados guardan su cargo, y borrarlo de
   verdad dejaria sus fichas apuntando a algo que no existe.

   El procedimiento ADEMAS rechaza la baja si alguien lo esta ocupando. El
   cartel lo dice de antemano cuando ya sabemos cuanta gente lo tiene, asi la
   persona no se entera recien cuando falla.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codcar').val() || ''));
    if (codigo === '') {
        console.error('[Cargos] Baja sin codigo cargado.');
        return;
    }

    var ocupado = parseInt($('#ca_ocupado').data('empleados') || 0, 10);
    if (ocupado > 0) {
        Swal.fire({
            title: 'No se puede dar de baja',
            text: 'Hay ' + ocupado + ' empleado(s) con este cargo. Cambiales el cargo primero.',
            icon: 'warning',
            target: document.getElementById('modalcargo')
        });
        return;
    }

    Swal.fire({
        title: 'Dar de baja',
        text: '¿Dar de baja el cargo "' + $.trim($('#nomcar').val()) + '"? '
            + 'Deja de ofrecerse al cargar empleados; las fichas ya cargadas lo conservan.',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, dar de baja',
        cancelButtonText: 'No',
        target: document.getElementById('modalcargo')
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: '../../controladores/cargos.php?op=eliminar',
            type: 'post',
            /* El token tambien en el borrado: es una escritura, y el servidor
               la rechaza sin el. */
            data: { codcar: codigo, csrf: $('#ca_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Cargos',
                            text: (data && data.error) ? data.error : 'No se pudo dar de baja.',
                            icon: 'error' });
                return;
            }
            $('#modalcargo').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Cargos', text: 'Cargo dado de baja', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo dar de baja.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Cargos] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Cargos', text: msg, icon: 'error' });
        });
    });
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
function guardar(e){
    e.preventDefault();

    $.ajax({
        url: '../../controladores/cargos.php?op=guardar',
        type: 'POST',
        data: new FormData($('#ca_form')[0]),
        contentType: false,
        processData: false,
        /* dataType json: sin esto, un fatal de PHP llega con codigo 200 y
           cuerpo HTML, jQuery lo da por bueno, y el cartel de exito sale
           igual sobre algo que no se guardo. */
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({ title: 'Cargos',
                        text: (data && data.error) ? data.error : 'No se pudo guardar.',
                        icon: 'error' });
            return;
        }
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        $('#modalcargo').modal('hide');
        Swal.fire({ title: 'Cargos', text: 'Registro confirmado', icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
        console.error('[Cargos] guardar fallo: HTTP ' + xhr.status);
        Swal.fire({ title: 'Cargos', text: msg, icon: 'error' });
    });
}

$('#ca_form').on('submit', function (e) { guardar(e); });


/* =========================================================================
   ABRIR UN REGISTRO
   ========================================================================= */
function editar(codcar){
    $.post('../../controladores/cargos.php?op=mostrar', { codcar: codcar }, function (data) {
        try { data = JSON.parse(data); } catch (err) {
            console.error('[Cargos] mostrar devolvio algo que no es JSON.');
            return;
        }
        if (!data || data.error) {
            Swal.fire({ title: 'Cargos',
                        text: (data && data.error) ? data.error : 'No se pudo abrir.',
                        icon: 'error' });
            return;
        }
        $('#codcar').val(data.codcar);
        $('#nomcar').val(data.nomcar);

        /* Cuanta gente lo ocupa. Se guarda en el elemento para que el boton
           de baja lo pueda mirar sin volver a preguntarle al servidor. */
        var n = parseInt(data.empleados || 0, 10);
        $('#ca_ocupado').data('empleados', n);
        if (n > 0) {
            $('#ca_ocupado')
                .text('Lo ocupan ' + n + ' empleado(s), así que no se puede dar de baja.')
                .show();
        } else {
            $('#ca_ocupado').text('').hide();
        }
    });

    $('#modalcargo').modal('show');
}
