/* =========================================================================
   PROVEEDORES  -  listado, alta, edicion, guardado, borrado y auditoria

   Reescrito para que funcione igual que Compras y Marcas. Lo que estaba mal,
   antes de entrar en el codigo:

   1. DOS handlers distintos para #btnnuevo, uno arriba y otro al final del
      archivo, peleandose por el mismo boton. El de arriba ponia
      $('#codprov').val('0') y llamaba a reset(); el de abajo lo ponia en ''
      y arreglaba el titulo. Funcionaba de casualidad, porque el segundo corre
      despues. Ahora hay uno solo.

   2. editar() usaba $.post(...) + JSON.parse(data) a mano. Ese es el patron
      viejo, y es el que hace que el modal se abra VACIO -codigo incluido- en
      cuanto el servidor manda el encabezado Content-Type: application/json,
      porque entonces jQuery ya parseo y JSON.parse() de un objeto lanza. Y
      con el codigo vacio, el guardado siguiente crea un DUPLICADO en vez de
      actualizar. Ahora usa $.ajax con dataType:'json', como Marcas.

   3. La auditoria se llenaba desde un $(document).ajaxSuccess global que
      espiaba TODAS las peticiones y se fijaba si la url decia "op=mostrar".
      Aparte de fragil, corria tambien para el op=mostrar de otro modulo si
      alguna vez comparten pagina. Ahora se llena adentro del .done(), que es
      donde estan los datos.

   4. guardar() imprimia cada campo del formulario en la consola en cada
      guardado, y el cartel decia "Registro Confirmado". Ahora dice "Guardada
      correctamente", como el resto.

   5. No bloqueaba el boton Guardar: dos clics rapidos daban de alta DOS
      proveedores.
   ========================================================================= */


/* =========================================================================
   EL LISTADO

   Aca habia ~90 lineas que inicializaban #tabla_datos a mano: la misma
   configuracion de DataTables copiada en los once modulos, cada copia con sus
   propias diferencias. Ahora lo hace initTablaDatos(), en ../Clases/Listar.js,
   que es la misma funcion que usa Compras.
   ========================================================================= */
var CONFIG_LISTADO_PROVEEDOR = {
    tableId:      '#tabla_datos',
    ajaxUrl:      '../../controladores/proveedor.php?op=listar',
    exportTitle:  'Proveedores',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass:    'proveedor-link',
    linkDataAttr: 'codprov'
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

    initTablaDatos(CONFIG_LISTADO_PROVEEDOR);
});


/* =========================================================================
   LOS COMBOS, CUANDO EL CATALOGO CAMBIO MIENTRAS LA PANTALLA ESTABA ABIERTA

   Los <select> de Ciudad y Estado se llenan UNA vez, cuando PHP arma la
   pagina. Si alguien da de alta una ciudad mientras tenes Proveedores
   abierto, esa ciudad no aparece por mas que abras y cierres el modal: el
   HTML ya esta en la pagina. La unica salida era F5, y nada lo explicaba.

   Al abrir el modal se piden las firmas -UNA consulta que devuelve, por
   catalogo, cuantas filas tiene y una suma de control- y solo se rearma el
   combo cuya firma cambio. En el uso normal, que es que no cambio nada, no se
   rearma nada.

   Es el mismo mecanismo que en Compras y Marcas.
   ========================================================================= */
var firmasCatalogosProv = (function () {
    var el = document.getElementById('modalprov');
    if (!el) { return {}; }
    try {
        return JSON.parse(el.getAttribute('data-firmas-catalogos') || '{}');
    } catch (e) {
        console.error('[Proveedores] No se pudieron leer las firmas de catalogos:', e);
        return {};
    }
})();

/* Que combo corresponde a cada catalogo. Un catalogo que no este aca
   simplemente no se toca: el modal de Proveedores solo tiene estos dos. */
var COMBOS_PROV = {
    'ciudades': { selector: '#codciu',  vacio: 'Seleccione una ciudad' },
    'estados':  { selector: '#codesta', vacio: 'Seleccione un estado' }
};

function rearmarCombo(nombre, opciones) {
    var def = COMBOS_PROV[nombre];
    if (!def) { return; }

    var $sel = $(def.selector);
    if (!$sel.length) { return; }

    /* Se guarda lo elegido y se repone despues: si el usuario ya habia
       elegido algo, rearmar el combo se lo borraria sin aviso. */
    var elegido = $sel.val();

    var html = '<option disabled value="">' + def.vacio + '</option>';
    for (var i = 0; i < opciones.length; i++) {
        var o = opciones[i];
        html += '<option value="' + String(o.id).replace(/"/g, '&quot;') + '">'
              + $('<div>').text(o.texto).html() + '</option>';
    }
    $sel.html(html);
    $sel.val(elegido);
    if (!$sel.val()) { $sel.val(''); }
}

$(document).on('show.bs.modal', '#modalprov', function () {
    $.ajax({
        url: '../../controladores/catalogos.php?op=firmas',
        type: 'get',
        dataType: 'json'
    })
    .done(function (resp) {
        if (!resp || !resp.firmas) { return; }

        for (var nombre in resp.firmas) {
            if (!resp.firmas.hasOwnProperty(nombre)) { continue; }
            if (!COMBOS_PROV[nombre]) { continue; }          // no esta en este modal
            if (firmasCatalogosProv[nombre] === resp.firmas[nombre]) { continue; }

            (function (n) {
                $.ajax({
                    url: '../../controladores/catalogos.php?op=opciones&catalogo=' + encodeURIComponent(n),
                    type: 'get',
                    dataType: 'json'
                })
                .done(function (r) {
                    if (!r || !r.opciones) { return; }
                    rearmarCombo(n, r.opciones);
                    firmasCatalogosProv[n] = resp.firmas[n];
                });
            })(nombre);
        }
    })
    .fail(function () {
        /* Que no se pueda comprobar si un catalogo cambio no es motivo para
           molestar a nadie: los combos ya estan cargados con lo que habia al
           abrir la pagina, que es lo que pasaba siempre antes de esto. */
        console.warn('[Proveedores] No se pudieron leer las firmas de catalogos.');
    });
});


/* =========================================================================
   PESTANAS
   ========================================================================= */
$(document).on('click', '#nav_proveedor .tab-compras', function () {
    var $b = $(this);
    $('#nav_proveedor .tab-compras').removeClass('activa').each(function () {
        $('#' + $(this).data('panel')).hide();
    });
    $b.addClass('activa');
    $('#' + $b.data('panel')).show();
});

/* Al abrir el modal se vuelve siempre a la primera pestana: quien dejo
   abierta Auditoria y abre otro registro veria el formulario "vacio" porque
   los campos estan en la solapa de al lado. */
$(document).on('show.bs.modal', '#modalprov', function () {
    $('#nav_proveedor .tab-compras').first().trigger('click');
});


/* El boton Eliminar y la pestana Auditoria, solo cuando hay un registro
   abierto. En un alta no hay nada que borrar y no hay nada que auditar:
   los cinco campos saldrian vacios y una solapa que solo tiene rayas invita
   a entrar a buscar algo que no existe.

   Se oculta la PESTANA, no los campos: si se ocultaran solo los campos
   quedaria una solapa vacia, que es peor. */
function hayProveedorAbierto() {
    return $.trim(String($('#codprov').val() || '')) !== '';
}

function actualizarBotonEliminarProv() {
    $('#btneliminar').toggle(hayProveedorAbierto());
}

function actualizarPestanaAuditoriaProv() {
    var hay  = hayProveedorAbierto();
    var $tab = $('#nav_proveedor [data-panel="proveedor-auditoria"]');
    $tab.toggle(hay);
    if (!hay && $tab.hasClass('activa')) {
        $('#nav_proveedor .tab-compras').first().trigger('click');
    }
}

function limpiarAuditoriaProv() {
    $('#aud_fecha_alta, #aud_creada_por, #aud_fecha_modificacion, ' +
      '#aud_modificada_por, #aud_fecha_baja').val('');
}

/* Fecha y hora de los sellos, o una raya si no hay dato.

   La raya y no un espacio en blanco: un campo vacio se lee como "todavia no
   cargue esto", y una raya como "no aplica". Los registros viejos no tienen
   sello de alta porque nadie sabe cuando se crearon, y eso hay que poder
   distinguirlo de un error. */
function fechaHora(valor) {
    if (!valor) { return '—'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + ' ' + m[4] + ':' + m[5];
}


/* =========================================================================
   ALTA
   ========================================================================= */
$(document).on('click', '#btnnuevo', function () {

    $('#prov_form')[0].reset();
    $('#codprov').val('');
    $('#codciu').val('');
    estadoPorDefecto('#codesta');   /* antes: .val('') — dejaba el combo sin elegir */

    limpiarAuditoriaProv();

    /* La clase 'validado' controla que los avisos rojos aparezcan recien
       despues del primer intento de guardado, no al abrir el modal. */
    $('#prov_form').removeClass('validado');

    $('#lbltitulo').html('Nuevo Registro');

    actualizarBotonEliminarProv();
    actualizarPestanaAuditoriaProv();

    $('#modalprov').modal('show');
});


/* =========================================================================
   EDICION

   Delegacion en document: #tabla_datos se destruye y se vuelve a crear en
   cada recarga, asi que el handler no puede colgar del elemento.

   El codigo sale de data-id, que es lo que escribe initTablaDatos. Si viniera
   vacio se usa el texto de la celda, que en esta grilla ES el codigo.
   ========================================================================= */
$(document).on('click', '#tabla_datos .proveedor-link', function (e) {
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
function editar(codprov) {

    $.ajax({
        url: '../../controladores/proveedor.php?op=mostrar',
        type: 'post',
        data: { codprov: codprov },

        /* dataType json no es decorativo: sin el, un fatal de PHP llega con
           codigo 200 y cuerpo HTML, jQuery lo da por bueno y el modal se abre
           con los campos en "undefined". Con esto, una respuesta que no sea
           JSON se va por fail() y el usuario se entera.

           Y sobre todo: reemplaza al JSON.parse(data) escrito a mano, que
           reventaba en cuanto el servidor mandaba el encabezado JSON. */
        dataType: 'json'
    })
    .done(function (data) {

        if (!data || data.success === false) {
            errorProveedor(codprov, (data && data.error) ? data.error : 'respuesta sin datos',
                           (data && data.error) ? data.error : null);
            return;
        }

        $('#prov_form').removeClass('validado');

        $('#codprov').val(data.codprov);
        $('#nomprov').val(data.nomprov);
        $('#contacto').val(data.contacto);
        $('#telefono').val(data.telefono);
        $('#email').val(data.email);
        $('#direccion').val(data.direccion);
        $('#codciu').val(data.codciu);
        $('#CodigoPostal').val(data.CodigoPostal);
        $('#pais').val(data.pais);
        $('#ruc').val(data.ruc);

        /* El servidor manda la clave con mayuscula (SitioWeb) por como estaba
           armado el controlador, y la columna se llama sitioWeb. Se aceptan
           las dos para no depender de cual llegue. */
        $('#sitioWeb').val(data.sitioWeb !== undefined ? data.sitioWeb : data.SitioWeb);

        $('#codesta').val(data.codesta);

        /* Auditoria. Se aceptan las dos grafias -creado_por y creada_por-
           porque los procedimientos no las escriben todos igual. */
        $('#aud_fecha_alta').val(fechaHora(data.fecha_alta));
        $('#aud_creada_por').val(data.creado_por || data.creada_por || '—');
        $('#aud_fecha_modificacion').val(fechaHora(data.fecha_modificacion));
        $('#aud_modificada_por').val(data.modificado_por || data.modificada_por || '—');
        $('#aud_fecha_baja').val(fechaHora(data.fecha_baja));

        $('#lbltitulo').html('Editar Registro');

        actualizarBotonEliminarProv();
        actualizarPestanaAuditoriaProv();

        $('#modalprov').modal('show');
    })
    .fail(function (xhr) {
        var msg = null;
        try { msg = JSON.parse(xhr.responseText).error; } catch (e) { /* no era JSON */ }
        errorProveedor(codprov, 'HTTP ' + xhr.status, msg);
    });
}


/* Fallo al leer un proveedor: se avisa por los DOS canales, siempre.

   El detalle tecnico NUNCA va a la pantalla: no le dice nada a quien lo lee y
   de paso expone como esta hecho el sistema. */
function errorProveedor(codigo, tecnico, usuario) {
    console.error('[Proveedores ' + codigo + '] ' + tecnico);
    Swal.fire({
        title: 'Proveedor N° ' + codigo,
        text: usuario || 'No se pudo abrir el proveedor. Volve a intentar en unos segundos.',
        icon: 'error'
    });
}


/* =========================================================================
   GUARDADO
   ========================================================================= */
$(document).on('submit', '#prov_form', function (e) {
    e.preventDefault();

    /* Desde el primer intento fallido se muestran los avisos rojos. Antes de
       eso quedan ocultos: un <input required> vacio esta :invalid desde que
       se abre el modal, y sin esto el formulario aparecia en rojo de entrada,
       como si estuviera roto. */
    $(this).addClass('validado');

    if (!this.checkValidity()) {
        /* Si el campo invalido esta en la otra pestana, el navegador no puede
           mostrarlo y el formulario parece no responder al boton. Se vuelve a
           General, que es donde estan todos los campos que se cargan. */
        $('#nav_proveedor .tab-compras').first().trigger('click');
        return;
    }

    var $btn  = $('#btnguardar');
    var texto = $btn.text();

    /* El boton se bloquea mientras viaja el pedido: dos clics rapidos
       mandaban dos altas y creaban DOS proveedores. Se restaura en always(). */
    $btn.prop('disabled', true).text('Guardando...');

    $.ajax({
        url: '../../controladores/proveedor.php?op=guardar',
        type: 'POST',
        data: new FormData(this),
        contentType: false,
        processData: false,
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({
                title: 'Proveedores',
                text: (data && data.error) ? data.error : 'No se pudo guardar el proveedor.',
                icon: 'error'
            });
            return;
        }

        $('#modalprov').modal('hide');
        $('#tabla_datos').DataTable().ajax.reload(null, false);

        Swal.fire({ title: 'Proveedores', text: 'Guardada correctamente', icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar el proveedor.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { /* no era JSON */ }
        console.error('[Proveedores] guardar fallo: HTTP ' + xhr.status);
        Swal.fire({ title: 'Proveedores', text: msg, icon: 'error' });
    })
    .always(function () {
        $btn.prop('disabled', false).text(texto);
    });
});


/* =========================================================================
   LOS AVISOS ROJOS, RECIEN DESPUES DEL PRIMER INTENTO

   El CSS pinta en rojo con .validado .tw-peer:invalid. Sin la clase, un
   campo required vacio ya esta :invalid desde que se abre el modal y el
   formulario aparecia todo en rojo de entrada, como si estuviera roto.

   'invalid' se dispara sobre el CAMPO, no sobre el formulario, y no burbujea:
   por eso se escucha en fase de captura con addEventListener y no con
   $(document).on(). Es el mismo mecanismo que en Compras y Marcas.
   ========================================================================= */
document.addEventListener('invalid', function (e) {
    var f = e.target && e.target.form;
    if (f && f.id === 'prov_form') { $(f).addClass('validado'); }
}, true);


/* =========================================================================
   ELIMINAR

   Como estaba:

       function eliminar(UsuarioID, codigo) {
           swal.fire(...).then((result) => {
               if (result.value) {
                   $.post(".../?op=eliminar", {UsuarioID: UsuarioID, ...}, ...);
                   $('#tabla_datos').DataTable().ajax.reload();
                   swal.fire({text: 'Registro Eliminado', icon: 'success'});
               }
           });
       }

   Tres cosas mal:

   1. El UsuarioID viajaba desde el HTML. Un valor puesto en la pagina se
      edita desde el navegador, asi que se podia borrar a nombre de otra
      persona -y el procedimiento comprueba los permisos DE ESE usuario-.
      Ahora el servidor lo toma de la sesion y aca no se manda.
   2. El reload y el cartel de exito corrian SIN ESPERAR la respuesta. Como
      el reload solia ganar la carrera, la fila borrada seguia apareciendo, y
      "Registro Eliminado" salia igual aunque el borrado hubiera fallado.
   3. El boton vivia en una columna de la grilla. Ahora esta en el pie del
      formulario, al lado de Guardar: se borra el registro que se esta
      mirando, despues de haberlo abierto y visto.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codprov').val() || ''));
    if (codigo === '') {
        console.error('[Proveedores] Eliminar sin codigo cargado.');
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

        $.ajax({
            url: '../../controladores/proveedor.php?op=eliminar',
            type: 'post',
            /* El token tambien en el borrado: es una escritura, y el servidor
               la rechaza sin el. */
            data: { codprov: codigo, csrf: $('#prov_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({
                    title: 'Proveedores',
                    text: (data && data.error) ? data.error : 'No se pudo eliminar.',
                    icon: 'error'
                });
                return;
            }
            $('#modalprov').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Proveedores', text: 'Registro eliminado', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo eliminar.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Proveedores] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Proveedores', text: msg, icon: 'error' });
        });
    });
});
