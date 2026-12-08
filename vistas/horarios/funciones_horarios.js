/* =========================================================================
   HORARIOS - comportamiento de la pantalla

   Mismo esqueleto que funciones_cargos.js. Lo propio de este modulo:

     - el combo de empleados se pide UNA VEZ y se guarda, no una vez por
       apertura del formulario;
     - se avisa cuando el turno cruza la medianoche, para que nadie crea que
       cargo mal una guardia nocturna.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, Listar.js y
   SweetAlert2.
   ========================================================================= */

var URL_HORARIOS = '../../controladores/horarios.php';

var CONFIG_LISTADO = {
    tableId:         '#tabla_datos',
    ajaxUrl:         URL_HORARIOS + '?op=listar',
    exportTitle:     'Horarios',
    linkColumnIndex: 1,   /* la 0 es la columna de seleccion */
    linkClass:       'ho-link',
    linkDataAttr:    'codigo_horario'
};

/* Los empleados no cambian entre una apertura y la siguiente. */
var CACHE_EMPLEADOS = null;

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
    cargarEmpleados();
});


/* =========================================================================
   EL COMBO DE EMPLEADOS

   Devuelve una promesa para que quien lo necesite pueda esperarlo: al abrir
   un horario hay que elegir una opcion que todavia podria no estar en el
   combo, y sin esperar el <select> se queda en "Seleccione un empleado"
   aunque el registro tenga uno.
   ========================================================================= */
function cargarEmpleados() {
    if (CACHE_EMPLEADOS) { return $.Deferred().resolve(CACHE_EMPLEADOS).promise(); }

    return $.getJSON(URL_HORARIOS + '?op=combos').then(function (d) {
        if (!d || d.success !== true) {
            console.error('[Horarios] no se pudieron leer los empleados.');
            return [];
        }
        CACHE_EMPLEADOS = d.empleados || [];
        var $s = $('#codemp');
        $s.find('option:not(:first)').remove();
        $.each(CACHE_EMPLEADOS, function (i, e) {
            $s.append($('<option>').val(e.codemp).text(e.nombre));
        });
        return CACHE_EMPLEADOS;
    });
}


/* Abrir un registro desde el enlace del codigo.

   Delegado en document: #tabla_datos se destruye y se vuelve a crear en cada
   recarga, asi que el handler no puede colgar del elemento. */
$(document).on('click', '#tabla_datos .ho-link', function (e) {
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
    $('#ho_form')[0].reset();
    $('#codigo_horario').val('');
    $('#lbltitulo').html('Nuevo Registro');
    $('#btneliminar').hide();
    $('#ho_cruza').hide();
    $('#modalhorario').modal('show');
});


/* El aviso de la medianoche. Se recalcula al cambiar cualquiera de las dos
   horas, no al guardar: sirve mientras se carga, no despues. */
$(document).on('change', '#hora_desde, #hora_hasta', function () {
    var d = $('#hora_desde').val(), h = $('#hora_hasta').val();
    $('#ho_cruza').toggle(!!d && !!h && h <= d);
});


/* =========================================================================
   EL BOTON DE BORRAR, solo cuando hay un registro abierto.

   Se engancha a 'shown' Y a ajaxComplete: editar() llena el campo dentro de
   un $.post, que termina DESPUES de que el modal se muestra.
   ========================================================================= */
function actualizarBotonEliminar() {
    var hay = $.trim(String($('#codigo_horario').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}
$(document).on('shown.bs.modal', '#modalhorario', actualizarBotonEliminar);
$(document).ajaxComplete(actualizarBotonEliminar);


/* =========================================================================
   BORRAR

   Es baja logica, como todo en el sistema: la asistencia ya cargada se
   compara contra el horario que regia ese dia, asi que borrarlo de verdad
   dejaria sin referencia a lo que ya paso.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_horario').val() || ''));
    if (codigo === '') { console.error('[Horarios] Borrar sin codigo cargado.'); return; }

    Swal.fire({
        title: 'Borrar el horario',
        text: '¿Sacar este día del horario del empleado?',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, borrar',
        cancelButtonText: 'No',
        target: document.getElementById('modalhorario')
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: URL_HORARIOS + '?op=eliminar',
            type: 'post',
            /* El token tambien en el borrado: es una escritura, y el servidor
               la rechaza sin el. */
            data: { codigo_horario: codigo, csrf: $('#ho_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Horarios',
                            text: (data && data.error) ? data.error : 'No se pudo borrar.',
                            icon: 'error' });
                return;
            }
            $('#modalhorario').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Horarios', text: 'Horario borrado', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo borrar.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Horarios] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Horarios', text: msg, icon: 'error' });
        });
    });
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
function guardar(e){
    e.preventDefault();

    $.ajax({
        url: URL_HORARIOS + '?op=guardar',
        type: 'POST',
        data: new FormData($('#ho_form')[0]),
        contentType: false,
        processData: false,
        /* dataType json: sin esto, un fatal de PHP llega con codigo 200 y
           cuerpo HTML, jQuery lo da por bueno, y el cartel de exito sale
           igual sobre algo que no se guardo. */
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({ title: 'Horarios',
                        text: (data && data.error) ? data.error : 'No se pudo guardar.',
                        icon: 'error' });
            return;
        }
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        $('#modalhorario').modal('hide');
        Swal.fire({ title: 'Horarios', text: 'Registro confirmado', icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
        console.error('[Horarios] guardar fallo: HTTP ' + xhr.status);
        Swal.fire({ title: 'Horarios', text: msg, icon: 'error' });
    });
}

$('#ho_form').on('submit', function (e) { guardar(e); });


/* =========================================================================
   ABRIR UN REGISTRO

   Se espera a que el combo este lleno antes de elegir el empleado: si no, el
   .val() cae sobre un <select> que todavia tiene una sola opcion y el campo
   queda en "Seleccione un empleado" aunque el registro tenga uno. Pasaba en
   Centros de Costo con el combo de estados.
   ========================================================================= */
function editar(codigo_horario){
    $('#modalhorario').modal('show');

    $.when(cargarEmpleados(),
           $.getJSON(URL_HORARIOS + '?op=mostrar&codigo_horario=' + encodeURIComponent(codigo_horario)))
     .done(function (empleados, respuesta) {
        var data = respuesta[0];
        if (!data || data.error) {
            Swal.fire({ title: 'Horarios',
                        text: (data && data.error) ? data.error : 'No se pudo abrir.',
                        icon: 'error' });
            return;
        }
        $('#codigo_horario').val(data.codigo_horario);
        $('#codemp').val(data.codemp);
        $('#dia_semana').val(data.dia_semana);
        $('#hora_desde').val(data.hora_desde);
        $('#hora_hasta').val(data.hora_hasta);
        $('#hora_hasta').trigger('change');   /* por si cruza la medianoche */
     })
     .fail(function () {
        console.error('[Horarios] no se pudo abrir el registro.');
        Swal.fire({ title: 'Horarios', text: 'No se pudo abrir el horario.', icon: 'error' });
     });
}
