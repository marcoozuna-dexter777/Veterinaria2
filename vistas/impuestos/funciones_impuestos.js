/* =========================================================================
   IMPUESTOS  -  listado, alta, edicion, guardado, borrado y auditoria

   Reescrito para que funcione igual que Compras y Marcas. Lo que estaba mal:

   1. HABIA UNA SEGUNDA INICIALIZACION DE LA TABLA suelta en el medio del
      archivo:

          $('#tabla_datos').DataTable({ scrollX: true, responsive: false });

      Eso corre DESPUES de initTablaDatos() sobre la misma tabla. DataTables
      no la vuelve a crear -sin destroy:true devuelve la que ya existe- pero
      la linea igual arrastra la configuracion POR DEFECTO en todo lo que
      initTablaDatos no alcanzo a fijar: por eso aparecian las flechitas de
      ordenar en los encabezados, los botones Copy / Excel / CSV sueltos y los
      textos en ingles. Es la misma linea que te hacia ruido en Almacenes.

   2. DOS handlers distintos para #btnnuevo, uno arriba y otro al final,
      peleandose por el mismo boton. Funcionaba de casualidad, porque el
      segundo corre despues. Ahora hay uno solo.

   3. editar() usaba $.post(...) + JSON.parse(data) a mano. Ese patron
      revienta en cuanto el servidor manda Content-Type: application/json,
      porque entonces jQuery ya parseo y JSON.parse() de un objeto lanza: el
      modal se abre VACIO, codigo incluido, y como el codigo queda vacio el
      guardado siguiente crea un DUPLICADO en vez de actualizar. Ahora usa
      $.ajax con dataType:'json', como Marcas.

   4. La auditoria se llenaba desde un $(document).ajaxSuccess global que
      espiaba TODAS las peticiones y miraba si la url decia "op=mostrar".
      Ahora se llena adentro del .done(), que es donde estan los datos.

   5. El cartel decia "Registro Confirmado". Ahora dice "Guardada
      correctamente", como el resto.

   6. No bloqueaba el boton Guardar: dos clics rapidos daban de alta DOS
      registros.
   ========================================================================= */


/* =========================================================================
   EL LISTADO

   Lo arma initTablaDatos(), en ../Clases/Listar.js, que es la misma funcion
   que usa Compras: alto fijo con scroll, menu Opciones con exportacion,
   idioma en castellano, total de registros, la columna de seleccion y el
   enlace en la primera columna para abrir un registro.
   ========================================================================= */
var CONFIG_LISTADO_IMPUESTOS = {
    tableId:      '#tabla_datos',
    ajaxUrl:      '../../controladores/impuestos.php?op=listar',
    exportTitle:  'Impuestos',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass:    'impuesto-link',
    linkDataAttr: 'codigo_impuesto'
};

$(document).ready(function () {

    /* errMode estaba en 'none'. Se habia puesto asi para que DataTables no
       tirara su alert() bloqueante, y eso estaba bien; el problema es que
       'none' no es "manejar el error", es "callarlo": si el endpoint devuelve
       un fatal de PHP en vez de JSON, la tabla se queda con las filas viejas
       y el usuario cree que eso es el resultado. */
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

    initTablaDatos(CONFIG_LISTADO_IMPUESTOS);
});


/* =========================================================================
   EL COMBO DE ESTADOS, CUANDO EL CATALOGO CAMBIO CON LA PANTALLA ABIERTA

   El <select> se llena UNA vez, cuando PHP arma la pagina. Si alguien agrega
   un estado mientras tenes esta pantalla abierta, no aparece por mas que
   abras y cierres el modal: el HTML ya esta en la pagina. La unica salida era
   F5, y nada lo explicaba.

   Al abrir el modal se piden las firmas -UNA consulta que devuelve, por
   catalogo, cuantas filas tiene y una suma de control- y solo se rearma el
   combo cuya firma cambio. En el uso normal, que es que no cambio nada, no se
   rearma nada. Mismo mecanismo que en Compras, Marcas y Proveedores.
   ========================================================================= */
var firmasCatalogosImpuestos = (function () {
    var el = document.getElementById('modalimp');
    if (!el) { return {}; }
    try {
        return JSON.parse(el.getAttribute('data-firmas-catalogos') || '{}');
    } catch (e) {
        console.error('[Impuestos] No se pudieron leer las firmas de catalogos:', e);
        return {};
    }
})();

/* Que combo corresponde a cada catalogo. Un catalogo que no este aca
   simplemente no se toca: este modal solo tiene el de estados. */
var COMBOS_IMPUESTOS = {
    'estados': { selector: '#codesta', vacio: 'Seleccione un estado' }
};

function rearmarComboImpuestos(nombre, opciones) {
    var def = COMBOS_IMPUESTOS[nombre];
    if (!def) { return; }

    var $sel = $(def.selector);
    if (!$sel.length) { return; }

    /* Se guarda lo elegido y se repone despues: si el usuario ya habia
       elegido algo, rearmar el combo se lo borraria sin aviso. */
    var elegido = $sel.val();

    var html = '<option disabled value="">' + def.vacio + '</option>';
    for (var i = 0; i < opciones.length; i++) {
        html += '<option value="' + String(opciones[i].id).replace(/"/g, '&quot;') + '">'
              + $('<div>').text(opciones[i].texto).html() + '</option>';
    }
    $sel.html(html);
    $sel.val(elegido);
    if (!$sel.val()) { $sel.val(''); }
}

$(document).on('show.bs.modal', '#modalimp', function () {
    $.ajax({
        url: '../../controladores/catalogos.php?op=firmas',
        type: 'get',
        dataType: 'json'
    })
    .done(function (resp) {
        if (!resp || !resp.firmas) { return; }

        for (var nombre in resp.firmas) {
            if (!resp.firmas.hasOwnProperty(nombre)) { continue; }
            if (!COMBOS_IMPUESTOS[nombre]) { continue; }
            if (firmasCatalogosImpuestos[nombre] === resp.firmas[nombre]) { continue; }

            (function (n) {
                $.ajax({
                    url: '../../controladores/catalogos.php?op=opciones&catalogo=' + encodeURIComponent(n),
                    type: 'get',
                    dataType: 'json'
                })
                .done(function (r) {
                    if (!r || !r.opciones) { return; }
                    rearmarComboImpuestos(n, r.opciones);
                    firmasCatalogosImpuestos[n] = resp.firmas[n];
                });
            })(nombre);
        }
    })
    .fail(function () {
        /* Que no se pueda comprobar si un catalogo cambio no es motivo para
           molestar a nadie: el combo ya esta cargado con lo que habia al abrir
           la pagina, que es lo que pasaba siempre antes de esto. */
        console.warn('[Impuestos] No se pudieron leer las firmas de catalogos.');
    });
});


/* =========================================================================
   PESTANAS
   ========================================================================= */
$(document).on('click', '#nav_impuestos .tab-compras', function () {
    var $b = $(this);
    $('#nav_impuestos .tab-compras').removeClass('activa').each(function () {
        $('#' + $(this).data('panel')).hide();
    });
    $b.addClass('activa');
    $('#' + $b.data('panel')).show();
});

/* Al abrir el modal se vuelve siempre a la primera pestana: quien dejo
   abierta Auditoria y abre otro registro veria el formulario "vacio" porque
   los campos estan en la solapa de al lado. */
$(document).on('show.bs.modal', '#modalimp', function () {
    $('#nav_impuestos .tab-compras').first().trigger('click');
});


/* El boton Eliminar y la pestana Auditoria, solo cuando hay un registro
   abierto. En un alta no hay nada que borrar y no hay nada que auditar: los
   cinco campos saldrian vacios, y una solapa que solo tiene rayas invita a
   entrar a buscar algo que no existe.

   Se oculta la PESTANA, no los campos: si se ocultaran solo los campos
   quedaria una solapa vacia, que es peor. */
function hayRegistroAbiertoImpuestos() {
    return $.trim(String($('#codigo_impuesto').val() || '')) !== '';
}

function actualizarBotonEliminarImpuestos() {
    $('#btneliminar').toggle(hayRegistroAbiertoImpuestos());
}

function actualizarPestanaAuditoriaImpuestos() {
    var hay  = hayRegistroAbiertoImpuestos();
    var $tab = $('#nav_impuestos [data-panel="impuestos-auditoria"]');
    $tab.toggle(hay);
    if (!hay && $tab.hasClass('activa')) {
        $('#nav_impuestos .tab-compras').first().trigger('click');
    }
}

function limpiarAuditoriaImpuestos() {
    $('#aud_fecha_alta, #aud_creada_por, #aud_fecha_modificacion, ' +
      '#aud_modificada_por, #aud_fecha_baja').val('');
}

/* Fecha y hora de los sellos, o una raya si no hay dato.

   La raya y no un espacio en blanco: un campo vacio se lee como "todavia no
   cargue esto", y una raya como "no aplica". Los registros viejos no tienen
   sello de alta porque nadie sabe cuando se crearon, y eso hay que poder
   distinguirlo de un error. */
function fechaHora(valor) {
    if (!valor) { return '\u2014'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + ' ' + m[4] + ':' + m[5];
}


/* =========================================================================
   ALTA
   ========================================================================= */
$(document).on('click', '#btnnuevo', function () {

    $('#imp_form')[0].reset();
    $('#codigo_impuesto').val('');
    estadoPorDefecto('#codesta');   /* antes: .val('') — dejaba el combo sin elegir */

    limpiarAuditoriaImpuestos();

    /* La clase 'validado' controla que los avisos rojos aparezcan recien
       despues del primer intento de guardado, no al abrir el modal. */
    $('#imp_form').removeClass('validado');

    $('#lbltitulo').html('Nuevo Registro');

    actualizarBotonEliminarImpuestos();
    actualizarPestanaAuditoriaImpuestos();

    $('#modalimp').modal('show');
});


/* =========================================================================
   EDICION

   Delegacion en document: #tabla_datos se destruye y se vuelve a crear en
   cada recarga, asi que el handler no puede colgar del elemento.

   El codigo sale de data-id, que es lo que escribe initTablaDatos. Si viniera
   vacio se usa el texto de la celda, que en esta grilla ES el codigo.
   ========================================================================= */
$(document).on('click', '#tabla_datos .impuesto-link', function (e) {
    e.preventDefault();

    var codigo = $(this).data('id');
    if (codigo === undefined || codigo === null || codigo === '' || codigo === 'undefined') {
        codigo = $.trim($(this).text());
    }
    if (codigo === undefined || codigo === null || codigo === '') { return; }

    editar(codigo);
});


/* editar() sigue existiendo con este nombre y recibiendo el codigo, porque
   asi la llamaban los botones viejos de la grilla y puede quedar algun
   llamado suelto. Lo que cambio es como pide los datos. */
function editar(codigo) {

    $.ajax({
        url: '../../controladores/impuestos.php?op=mostrar',
        type: 'post',
        data: { codigo_impuesto: codigo },

        /* dataType json no es decorativo: sin el, un fatal de PHP llega con
           codigo 200 y cuerpo HTML, jQuery lo da por bueno y el modal se abre
           con los campos en "undefined". Y sobre todo, reemplaza al
           JSON.parse(data) escrito a mano, que reventaba en cuanto el
           servidor mandaba el encabezado JSON. */
        dataType: 'json'
    })
    .done(function (data) {

        if (!data || data.success === false) {
            errorImpuestos(codigo, (data && data.error) ? data.error : 'respuesta sin datos',
                       (data && data.error) ? data.error : null);
            return;
        }

        $('#imp_form').removeClass('validado');

        $('#codigo_impuesto').val(data.codigo_impuesto);
        $('#nombre_impuesto').val(data.nombre_impuesto);
        $('#porcentaje_impuesto').val(data.porcentaje_impuesto);
        $('#codesta').val(data.codesta);

        /* Auditoria. Se aceptan las dos grafias -creado_por y creada_por-
           porque los procedimientos no las escriben todos igual. */
        $('#aud_fecha_alta').val(fechaHora(data.fecha_alta));
        $('#aud_creada_por').val(data.creado_por || data.creada_por || '\u2014');
        $('#aud_fecha_modificacion').val(fechaHora(data.fecha_modificacion));
        $('#aud_modificada_por').val(data.modificado_por || data.modificada_por || '\u2014');
        $('#aud_fecha_baja').val(fechaHora(data.fecha_baja));

        $('#lbltitulo').html('Editar Registro');

        actualizarBotonEliminarImpuestos();
        actualizarPestanaAuditoriaImpuestos();

        $('#modalimp').modal('show');
    })
    .fail(function (xhr) {
        var msg = null;
        try { msg = JSON.parse(xhr.responseText).error; } catch (e) { /* no era JSON */ }
        errorImpuestos(codigo, 'HTTP ' + xhr.status, msg);
    });
}


/* Fallo al leer un registro: se avisa por los DOS canales, siempre.

   El detalle tecnico NUNCA va a la pantalla: no le dice nada a quien lo lee y
   de paso expone como esta hecho el sistema. */
function errorImpuestos(codigo, tecnico, usuario) {
    console.error('[Impuestos ' + codigo + '] ' + tecnico);
    Swal.fire({
        title: 'Impuestos N° ' + codigo,
        text: usuario || 'No se pudo abrir el registro. Volve a intentar en unos segundos.',
        icon: 'error'
    });
}


/* =========================================================================
   GUARDADO
   ========================================================================= */
$(document).on('submit', '#imp_form', function (e) {
    e.preventDefault();

    /* Desde el primer intento fallido se muestran los avisos rojos. Antes de
       eso quedan ocultos: un <input required> vacio esta :invalid desde que
       se abre el modal, y sin esto el formulario aparecia en rojo de entrada,
       como si estuviera roto. */
    $(this).addClass('validado');

    if (!this.checkValidity()) {
        /* Si el campo invalido esta en la otra pestana, el navegador no puede
           mostrarlo y el formulario parece no responder al boton. */
        $('#nav_impuestos .tab-compras').first().trigger('click');
        return;
    }

    var $btn  = $('#btnguardar');
    var texto = $btn.text();

    /* El boton se bloquea mientras viaja el pedido: dos clics rapidos
       mandaban dos altas y creaban DOS registros. Se restaura en always(). */
    $btn.prop('disabled', true).text('Guardando...');

    $.ajax({
        url: '../../controladores/impuestos.php?op=guardar',
        type: 'POST',
        data: new FormData(this),
        contentType: false,
        processData: false,
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({
                title: 'Impuestos',
                text: (data && data.error) ? data.error : 'No se pudo guardar el registro.',
                icon: 'error'
            });
            return;
        }

        $('#modalimp').modal('hide');
        $('#tabla_datos').DataTable().ajax.reload(null, false);

        Swal.fire({ title: 'Impuestos', text: 'Guardada correctamente', icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar el registro.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { /* no era JSON */ }
        console.error('[Impuestos] guardar fallo: HTTP ' + xhr.status);
        Swal.fire({ title: 'Impuestos', text: msg, icon: 'error' });
    })
    .always(function () {
        $btn.prop('disabled', false).text(texto);
    });
});


/* =========================================================================
   LOS AVISOS ROJOS, RECIEN DESPUES DEL PRIMER INTENTO

   El CSS pinta en rojo con .validado .tw-peer:invalid. Sin la clase, un campo
   required vacio ya esta :invalid desde que se abre el modal y el formulario
   aparecia todo en rojo de entrada, como si estuviera roto.

   'invalid' se dispara sobre el CAMPO, no sobre el formulario, y no burbujea:
   por eso se escucha en fase de captura con addEventListener y no con
   $(document).on(). Es el mismo mecanismo que en Compras y Marcas.
   ========================================================================= */
document.addEventListener('invalid', function (e) {
    var f = e.target && e.target.form;
    if (f && f.id === 'imp_form') { $(f).addClass('validado'); }
}, true);


/* =========================================================================
   ELIMINAR

   Lo que habia antes hacia el reload y el cartel de exito SIN ESPERAR la
   respuesta: como el reload solia ganar la carrera, la fila borrada seguia
   apareciendo, y "Registro Eliminado" salia igual aunque el borrado hubiera
   fallado por falta de permisos o porque el registro estaba en uso. Ademas el
   UsuarioID viajaba desde el HTML, o sea que se podia borrar a nombre de otra
   persona; ahora lo toma el servidor de la sesion.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_impuesto').val() || ''));
    if (codigo === '') {
        console.error('[Impuestos] Eliminar sin codigo cargado.');
        return;
    }

    Swal.fire({
        title: 'Eliminar',
        text: '¿Desea eliminar el registro N° ' + codigo + '?',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, eliminar',
        cancelButtonText: 'No'
    }).then(function (result) {
        if (!result.value) { return; }

        var datos = { csrf: $('#imp_form input[name=csrf]').val() };
        datos['codigo_impuesto'] = codigo;

        $.ajax({
            url: '../../controladores/impuestos.php?op=eliminar',
            type: 'post',
            /* El token tambien en el borrado: es una escritura, y el servidor
               la rechaza sin el. */
            data: datos,
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({
                    title: 'Impuestos',
                    text: (data && data.error) ? data.error : 'No se pudo eliminar.',
                    icon: 'error'
                });
                return;
            }
            $('#modalimp').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Impuestos', text: 'Registro eliminado', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo eliminar.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Impuestos] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Impuestos', text: msg, icon: 'error' });
        });
    });
});
