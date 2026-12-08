/* =========================================================================
   ASISTENCIA - comportamiento de la pantalla

   Mismo esqueleto que funciones_horarios.js. Lo propio de este modulo:

     - al abrir una marcacion se muestra EL HORARIO QUE LE TOCABA ese dia, y
       si entro tarde, cuantos minutos. Eso lo calcula el servidor cruzando
       la fecha con Horarios_Empleado; aca solo se escribe;
     - la fecha arranca en hoy y no deja elegir un dia futuro.

   Necesita, en este orden: jQuery, Bootstrap, DataTables, Listar.js y
   SweetAlert2.
   ========================================================================= */

var URL_ASISTENCIA = '../../controladores/asistencia.php';

var CONFIG_LISTADO = {
    tableId:         '#tabla_datos',
    ajaxUrl:         URL_ASISTENCIA + '?op=listar',
    exportTitle:     'Asistencia',
    linkColumnIndex: 1,   /* la 0 es la columna de seleccion */
    linkClass:       'as-link',
    linkDataAttr:    'codigo_asistencia'
};

var CACHE_EMPLEADOS = null;

/* Hoy en AAAA-MM-DD, armado con las partes locales.

   NO se usa toISOString(): eso pasa a UTC, y en Paraguay -UTC-3- a partir de
   las 21:00 devuelve el dia siguiente. Es el mismo error que ya se habia
   arreglado en la agenda de turnos. */
function hoyISO() {
    var d = new Date();
    var mm = String(d.getMonth() + 1).padStart(2, '0');
    var dd = String(d.getDate()).padStart(2, '0');
    return d.getFullYear() + '-' + mm + '-' + dd;
}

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

    /* El tope lo pone el navegador; el procedimiento lo rechaza igual por si
       alguien manda el pedido a mano. */
    $('#fecha').attr('max', hoyISO());
});


/* =========================================================================
   EL COMBO DE EMPLEADOS

   Devuelve una promesa para que al abrir una marcacion se pueda esperar: sin
   eso, el .val() cae sobre un <select> que todavia tiene una sola opcion y
   el campo queda en "Seleccione un empleado" aunque el registro tenga uno.
   ========================================================================= */
function cargarEmpleados() {
    if (CACHE_EMPLEADOS) { return $.Deferred().resolve(CACHE_EMPLEADOS).promise(); }

    return $.getJSON(URL_ASISTENCIA + '?op=combos').then(function (d) {
        if (!d || d.success !== true) {
            console.error('[Asistencia] no se pudieron leer los empleados.');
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
$(document).on('click', '#tabla_datos .as-link', function (e) {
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
   NUEVA MARCACION

   La fecha arranca en hoy: es lo que se va a cargar el 99% de las veces, y
   obligar a elegirla todos los dias es pedir un dato que ya se sabe.
   ========================================================================= */
$(document).on('click', '#btnnuevo', function () {
    $('#as_form')[0].reset();
    $('#codigo_asistencia').val('');
    $('#fecha').val(hoyISO());
    $('#lbltitulo').html('Nueva Marcación');
    $('#btneliminar').hide();
    $('#as_horario').hide().html('');
    $('#modalasis').modal('show');
});


/* =========================================================================
   EL BOTON DE BORRAR, solo cuando hay un registro abierto.

   Se engancha a 'shown' Y a ajaxComplete: editar() llena el campo dentro de
   una llamada que termina DESPUES de que el modal se muestra.
   ========================================================================= */
function actualizarBotonEliminar() {
    var hay = $.trim(String($('#codigo_asistencia').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}
$(document).on('shown.bs.modal', '#modalasis', actualizarBotonEliminar);
$(document).ajaxComplete(actualizarBotonEliminar);


/* =========================================================================
   BORRAR

   Es baja logica: la marcacion queda en la base con su fecha_baja. Una
   asistencia es un registro de lo que paso, y lo que paso no se borra: se
   anula, y se puede ver quien la anulo.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_asistencia').val() || ''));
    if (codigo === '') { console.error('[Asistencia] Borrar sin codigo cargado.'); return; }

    Swal.fire({
        title: 'Borrar la marcación',
        text: '¿Anular esta marcación? Queda registrada como anulada, no desaparece.',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, anular',
        cancelButtonText: 'No',
        target: document.getElementById('modalasis')
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: URL_ASISTENCIA + '?op=eliminar',
            type: 'post',
            /* El token tambien en el borrado: es una escritura, y el servidor
               la rechaza sin el. */
            data: { codigo_asistencia: codigo, csrf: $('#as_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Asistencia',
                            text: (data && data.error) ? data.error : 'No se pudo anular.',
                            icon: 'error' });
                return;
            }
            $('#modalasis').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Asistencia', text: 'Marcación anulada', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo anular.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Asistencia] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Asistencia', text: msg, icon: 'error' });
        });
    });
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
function guardar(e){
    e.preventDefault();

    $.ajax({
        url: URL_ASISTENCIA + '?op=guardar',
        type: 'POST',
        data: new FormData($('#as_form')[0]),
        contentType: false,
        processData: false,
        /* dataType json: sin esto, un fatal de PHP llega con codigo 200 y
           cuerpo HTML, jQuery lo da por bueno, y el cartel de exito sale
           igual sobre algo que no se guardo. */
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({ title: 'Asistencia',
                        text: (data && data.error) ? data.error : 'No se pudo guardar.',
                        icon: 'error' });
            return;
        }
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        $('#modalasis').modal('hide');
        Swal.fire({ title: 'Asistencia', text: 'Registro confirmado', icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
        console.error('[Asistencia] guardar fallo: HTTP ' + xhr.status);
        Swal.fire({ title: 'Asistencia', text: msg, icon: 'error' });
    });
}

$('#as_form').on('submit', function (e) { guardar(e); });


/* =========================================================================
   EL HORARIO QUE LE TOCABA

   Lo manda el servidor junto con la marcacion. Comparar a mano "entro 8:20 y
   entraba 8:00" es justo la cuenta que nadie hace, asi que se hace sola.

   Las horas se comparan COMO TEXTO: 'HH:MM' ordena igual que el reloj, y
   armar dos Date para restarlos trae zona horaria y cambios de hora a un
   problema que no los tiene.
   ========================================================================= */
function minutos(hhmm) {
    var m = /^(\d{2}):(\d{2})/.exec(String(hhmm || ''));
    return m ? (parseInt(m[1], 10) * 60 + parseInt(m[2], 10)) : null;
}

function mostrarHorario(d) {
    var $c = $('#as_horario');

    if (!d.horario_desde || !d.horario_hasta) {
        /* Sin horario cargado no hay con que comparar. Se dice, en vez de
           dejar el recuadro vacio: "no tiene horario" es informacion. */
        $c.html('Este empleado no tiene horario cargado para ese día. '
              + 'Se carga en <b>Recursos Humanos → Horarios</b>.').show();
        return;
    }

    var texto = 'Ese día le tocaba de <b>' + d.horario_desde + '</b> a <b>' + d.horario_hasta + '</b>.';

    var debia = minutos(d.horario_desde), entro = minutos(d.hora_entrada);
    if (debia !== null && entro !== null) {
        var diff = entro - debia;
        if (diff > 0) {
            texto += ' Entró <span class="as-tarde">' + diff + ' minuto(s) tarde</span>.';
        } else if (diff < 0) {
            texto += ' Entró ' + Math.abs(diff) + ' minuto(s) antes.';
        } else {
            texto += ' Entró en hora.';
        }
    }

    $c.html(texto).show();
}


/* =========================================================================
   ABRIR UN REGISTRO
   ========================================================================= */
function editar(codigo_asistencia){
    $('#modalasis').modal('show');

    $.when(cargarEmpleados(),
           $.getJSON(URL_ASISTENCIA + '?op=mostrar&codigo_asistencia=' + encodeURIComponent(codigo_asistencia)))
     .done(function (empleados, respuesta) {
        var data = respuesta[0];
        if (!data || data.error) {
            Swal.fire({ title: 'Asistencia',
                        text: (data && data.error) ? data.error : 'No se pudo abrir.',
                        icon: 'error' });
            return;
        }
        $('#codigo_asistencia').val(data.codigo_asistencia);
        $('#codemp').val(data.codemp);
        /* La fecha viene como 'AAAA-MM-DD hh:mm:ss' o 'AAAA-MM-DD'. El input
           type=date solo acepta los primeros diez caracteres; con el resto
           queda vacio y sin avisar. */
        $('#fecha').val(String(data.fecha || '').substring(0, 10));
        $('#hora_entrada').val(data.hora_entrada || '');
        $('#hora_salida').val(data.hora_salida || '');
        $('#observacion').val(data.observacion || '');

        mostrarHorario(data);
     })
     .fail(function () {
        console.error('[Asistencia] no se pudo abrir el registro.');
        Swal.fire({ title: 'Asistencia', text: 'No se pudo abrir la marcación.', icon: 'error' });
     });
}
