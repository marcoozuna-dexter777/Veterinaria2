/* =========================================================================
   NIVELES DE APROBACION - JS del modulo

   Es el mismo patron que Compras y Solicitud de Compra pero sin grilla de
   detalle: un nivel son tres campos y nada mas.

   Necesita, EN ESTE ORDEN: jQuery + Bootstrap + DataTables + SweetAlert2
   (html/js.php), Listar.js y Filtro.js (vistas/Clases/), el HTML del modal
   (formulario_niveles.php) y recien despues este archivo.
   ========================================================================= */
(function () {

    if (typeof window.jQuery === 'undefined') {
        console.error('[Niveles] Falta jQuery. Revisa el orden de los <script> en index.php.');
        return;
    }

    var faltan = [];
    if (typeof window.bootstrap       === 'undefined') { faltan.push('Bootstrap (vistas/html/js.php)'); }
    if (typeof jQuery.fn.DataTable    === 'undefined') { faltan.push('DataTables (vistas/html/js.php)'); }
    if (typeof window.Swal            === 'undefined') { faltan.push('SweetAlert2 (vistas/html/js.php)'); }
    if (typeof window.initTablaDatos  !== 'function')  { faltan.push('initTablaDatos (vistas/Clases/Listar.js)'); }
    if (typeof window.initFiltroTabla !== 'function')  { faltan.push('initFiltroTabla (vistas/Clases/Filtro.js)'); }

    if (faltan.length) {
        console.error('[Niveles] Falta cargar esto ANTES de funciones_niveles.js:\n  - ' + faltan.join('\n  - '));
    }

    jQuery(function () {
        if (!document.getElementById('modalniv')) {
            console.error('[Niveles] No esta el modal #modalniv. Revisa que index.php incluya ./formulario_niveles.php.');
        }
    });

})();


var CONFIG_LISTADO_NIVELES = {
    tableId: '#tabla_datos',
    ajaxUrl: '../../controladores/niveles.php?op=listar',
    exportTitle: 'Niveles de aprobacion',
    linkColumnIndex: 1,          // la 0 es la columna de seleccion
    linkClass: 'nivel-link',
    linkDataAttr: 'nivel'
};

function limpiarFormularioNiveles() {
    var form = document.getElementById('niv_form');
    if (form) { form.reset(); }
    $('#codigo_nivel').val('');
    $('#niv_form').removeClass('validado');
    actualizarBotonEliminarNivel();
}

function actualizarBotonEliminarNivel() {
    var hay = $.trim(String($('#codigo_nivel').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}

$(document).on('click', '#btnnuevo', function () {
    limpiarFormularioNiveles();
    $('#lbltitulo').html('Nuevo Nivel');

    /* El numero que sigue, para no tener que pensarlo: se mira el ultimo de
       la grilla y se propone el siguiente. Se puede cambiar. */
    var ultimo = 0;
    if ($.fn.DataTable.isDataTable('#tabla_datos')) {
        $('#tabla_datos').DataTable().rows().every(function () {
            var n = parseInt($('<div>').html(this.data()[1]).text(), 10);
            if (!isNaN(n) && n > ultimo) { ultimo = n; }
        });
    }
    $('#nivel').val(ultimo + 1);

    $('#modalniv').modal('show');
});

/* Abrir un nivel desde la grilla. El enlace lleva el NIVEL, que es la
   primera columna visible; el codigo interno no viaja al navegador. */
$(document).on('click', '#tabla_datos .nivel-link', function (e) {
    e.preventDefault();

    var $link  = $(this);
    var nivel  = $link.data('id');

    if (nivel === undefined || nivel === null || nivel === '' || nivel === 'undefined') {
        nivel = $link.text();
    }
    nivel = $.trim(String(nivel));

    if (nivel === '' || nivel === 'undefined') {
        console.error('[Niveles] No se pudo determinar el nivel del enlace', $link[0]);
        return;
    }

    limpiarFormularioNiveles();
    $('#lbltitulo').html('Editar Nivel');
    $('#modalniv').modal('show');

    $.post('../../controladores/niveles.php?op=buscar_2', { nivel: nivel })
        .done(function (data) {
            if (typeof data === 'string') {
                try { data = JSON.parse(data); } catch (err) {
                    console.error('[Niveles] buscar_2 no devolvio JSON:', data);
                    Swal.fire({ title: 'Niveles', text: 'No se pudo abrir el nivel.', icon: 'error' });
                    return;
                }
            }

            if (!data || data.error) {
                console.error('[Niveles] buscar_2:', data && data.error, data && data.detalle);
                Swal.fire({ title: 'Niveles',
                    text: (data && data.error) ? data.error : 'No se pudo abrir el nivel.', icon: 'error' });
                return;
            }

            $('#codigo_nivel').val(data.codigo_nivel);
            $('#nivel').val(data.nivel);
            $('#nomnivel').val(data.nomnivel);
            $('#codrol').val(data.codrol);
            /* NULL en la base llega como null y .val(null) deja el combo
               como estaba, mostrando el suplente del nivel anterior que se
               abrio. El '' explicito lo manda a "Sin suplente". */
            $('#codusu_suplente').val(data.codusu_suplente || '');
            actualizarBotonEliminarNivel();
        })
        .fail(function (xhr) {
            console.error('[Niveles] buscar_2 fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Niveles',
                text: xhr.status === 401 ? 'Tu sesion expiro. Volve a iniciar sesion.'
                                         : 'Se perdio la conexion con el servidor.',
                icon: 'error' });
        });
});

function guardarNivel(e) {
    e.preventDefault();

    var formData = new FormData(document.getElementById('niv_form'));

    /* Bloquear el boton mientras el guardado esta en vuelo: dos clicks
       seguidos en un alta crearian dos niveles. */
    var $btn = $('#btnguardar');
    var texto = $btn.text();
    $btn.prop('disabled', true).text('Guardando...');

    $.ajax({
        url: '../../controladores/niveles.php?op=guardar',
        type: 'POST',
        data: formData,
        contentType: false,
        processData: false,
        dataType: 'json',
        complete: function () { $btn.prop('disabled', false).text(texto); },
        success: function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'No se guardo',
                    text: (data && data.error) ? data.error : 'El servidor no confirmo el guardado.',
                    icon: 'error' });
                return;
            }

            $('#modalniv').modal('hide');
            recargarListadoNiveles();
            Swal.fire({ title: 'Niveles de aprobación', text: 'Guardado correctamente', icon: 'success' });
        },
        error: function (xhr, status) {
            console.error('[Niveles] guardar:', status, xhr.responseText);

            var mensaje = 'No se pudo guardar el nivel.';
            if (xhr.status === 401) { mensaje = 'Tu sesion expiro. Volve a iniciar sesion.'; }
            else if (xhr.responseJSON && xhr.responseJSON.error) { mensaje = xhr.responseJSON.error; }
            else if (status === 'parsererror') { mensaje = 'El servidor respondio algo que no es JSON. Mira la consola.'; }

            Swal.fire({ title: 'Error', text: mensaje, icon: 'error' });
        }
    });
}

$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_nivel').val() || ''));
    if (codigo === '') { return; }

    Swal.fire({
        title: 'Eliminar',
        text: '¿Sacar este nivel del circuito? Las solicitudes que ya pasaron por él lo siguen mostrando.',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, sacar',
        cancelButtonText: 'No'
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: '../../controladores/niveles.php?op=eliminar',
            type: 'post',
            data: { codigo_nivel: codigo, csrf: $('#niv_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Niveles',
                    text: (data && data.error) ? data.error : 'No se pudo eliminar.', icon: 'error' });
                return;
            }

            /* El refresco va DESPUES de la confirmacion: al reves, el
               listado gana la carrera y la fila sigue apareciendo. */
            $('#modalniv').modal('hide');
            recargarListadoNiveles();
            Swal.fire({ title: 'Niveles de aprobación', text: 'Nivel dado de baja', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo eliminar el nivel.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            Swal.fire({ title: 'Niveles', text: msg, icon: 'error' });
        });
    });
});

/* Enter no guarda: solo el boton. Sin esto, Enter en cualquier campo
   equivale a apretar Guardar. */
function bloquearEnterEnFormularioNiveles() {
    $('#niv_form').on('keydown', function (e) {
        if (e.key === 'Enter' && e.target.tagName !== 'TEXTAREA' && e.target.type !== 'submit') {
            e.preventDefault();
        }
    });
}

/* Los avisos rojos cuelgan de :invalid y un <select required> sin elegir esta
   :invalid desde que se abre el modal. Sin esta marca, un alta mostraria los
   mensajes en rojo de entrada. El evento 'invalid' no burbujea: se escucha en
   fase de captura. */
function marcarValidacionNiveles() {
    var form = document.getElementById('niv_form');
    if (!form) { return; }
    form.addEventListener('invalid', function () { form.classList.add('validado'); }, true);
}

$('#niv_form').on('submit', function (e) { guardarNivel(e); });
bloquearEnterEnFormularioNiveles();
marcarValidacionNiveles();

if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}

var _timerRecargaNiveles = null;

function recargarListadoNiveles() {
    clearTimeout(_timerRecargaNiveles);
    _timerRecargaNiveles = setTimeout(function () {
        if (!$.fn.DataTable.isDataTable('#tabla_datos')) {
            initTablaDatos(CONFIG_LISTADO_NIVELES);
            return;
        }
        try {
            $('#tabla_datos').DataTable().ajax.reload(null, false);
        } catch (err) {
            console.error('[Niveles] ajax.reload fallo:', err);
            location.reload();
        }
    }, 120);
}

$(document).ready(function () {

    /* errMode en 'none' no es manejar el error, es callarlo: si el endpoint
       devuelve un fatal de PHP en vez de JSON, la tabla se queda con lo que
       tenia y el usuario cree que ese es el resultado. */
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {
        console.error('[DataTables] ' + message);
        if (typeof Swal === 'undefined') { return; }
        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvió una respuesta que no se pudo interpretar. '
                + 'Volvé a intentar; si sigue igual, avisale al administrador.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO_NIVELES);

    $('#modalniv').on('hidden.bs.modal', function () {
        try { limpiarFormularioNiveles(); } catch (err) {
            console.error('[Niveles] limpiarFormularioNiveles fallo:', err);
        }
        recargarListadoNiveles();
    });
});
