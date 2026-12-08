/* =========================================================================
   MARCAS

   Reescrito con el mismo criterio que vistas/Compras/funciones_compras.js.

   Lo que habia antes tenia un problema grave que conviene dejar anotado,
   porque los otros modulos son copias del mismo archivo y probablemente lo
   arrastren: editar() llenaba #codigo_impuesto, #nombre_impuesto y
   #porcentaje_impuesto -campos del modulo IMPUESTOS, que no existen en el
   formulario de Marcas-. Nunca tocaba #codigo_marca ni #nombre_marca.

   Consecuencia: apretar Editar abria el modal VACIO, y como #codigo_marca
   quedaba sin valor, al guardar el procedimiento entendia "alta nueva" y
   creaba una marca duplicada en vez de actualizar la que se queria editar.
   ========================================================================= */


/* =========================================================================
   CONTROL DE DEPENDENCIAS

   Este archivo necesita, EN ESTE ORDEN: jQuery + Bootstrap + DataTables +
   SweetAlert2 (vistas/html/js.php), despues Listar.js y Filtro.js, despues
   el HTML del modal, y recien despues esto.

   Ese orden vive solo en las etiquetas <script> del final de index.php. Si
   alguien las reordena, esto falla en silencio con un "undefined" treinta
   lineas mas abajo. Esto no arregla el orden: lo DENUNCIA con nombre y
   apellido.
   ========================================================================= */
(function () {
    if (typeof window.jQuery === 'undefined') {
        console.error('[Marcas] Falta jQuery. vistas/html/js.php tiene que cargarse ANTES que funciones_marcas.js.');
        return;
    }
    var faltan = [];
    if (typeof window.bootstrap       === 'undefined') { faltan.push('Bootstrap (vistas/html/js.php)'); }
    if (typeof jQuery.fn.DataTable    === 'undefined') { faltan.push('DataTables (vistas/html/js.php)'); }
    if (typeof window.Swal            === 'undefined') { faltan.push('SweetAlert2 (vistas/html/js.php)'); }
    if (typeof window.initTablaDatos  !== 'function')  { faltan.push('initTablaDatos (vistas/Clases/Listar.js)'); }
    if (typeof window.initFiltroTabla !== 'function')  { faltan.push('initFiltroTabla (vistas/Clases/Filtro.js)'); }

    if (faltan.length) {
        console.error('[Marcas] Falta cargar esto ANTES de funciones_marcas.js:\n  - '
                    + faltan.join('\n  - ')
                    + '\nRevisa el orden de los <script> al final de vistas/marcas/index.php.');
    }
})();


/* Configuracion unica del listado, para no repetirla en cada llamada.

   SIN columnDefs: se deja el render por defecto de Clases/Listar.js, que
   convierte la primera columna en un enlace. Es como se abre un registro en
   Compras.

   Antes iba columnDefs: [] -o sea, "no pongas ningun enlace"- porque Marcas
   editaba y borraba con dos botones en la ultima columna. Esas dos columnas
   se sacaron: ahora se abre desde el codigo y se borra desde el boton
   Eliminar del pie del formulario, al lado de Guardar.

   linkClass 'marca-link' y no el 'compra-link' que trae por defecto: el
   handler de Compras escucha en document, asi que dos modulos con la misma
   clase se pisarian si algun dia comparten pagina. */
var CONFIG_LISTADO_MARCAS = {
    tableId:      '#tabla_datos',
    ajaxUrl:      '../../controladores/marcas.php?op=listar',
    exportTitle:  'Marcas',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass:    'marca-link',
    linkDataAttr: 'codigo_marca'
};


/* Verdadero cuando ya hay una recarga dura de la pagina programada. */
var _recargaDuraProgramada = false;


/* Fecha y hora de los sellos de auditoria, o una raya si no hay dato.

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


$(document).ready(function () {

    /* =====================================================================
       ERRORES DE DATATABLES

       Estaba en 'none'. Se habia puesto asi para que DataTables no tirara su
       alert() bloqueante, y eso estaba bien; el problema es que 'none' no es
       "manejar el error", es "callarlo". Si el endpoint devuelve un fatal de
       PHP en vez de JSON, la tabla se queda con las filas viejas y el
       usuario cree que eso es el resultado.
       ===================================================================== */
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {
        console.error('[DataTables] ' + message);
        if (_recargaDuraProgramada || typeof Swal === 'undefined') { return; }
        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvio una respuesta que no se pudo interpretar, '
                + 'asi que lo que ves en pantalla puede no estar actualizado.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO_MARCAS);
});


/* =========================================================================
   CATALOGOS QUE CAMBIARON MIENTRAS LA PAGINA ESTABA ABIERTA

   El modal se arma UNA sola vez: cuando PHP genera el index. El combo de
   estados es HTML fijo desde ese momento.

   Eso significa que si alguien agrega un estado mientras vos tenes Marcas
   abierto, ese estado NO aparece por mas que abras y cierres el modal. La
   unica salida era recargar con F5, y nada lo explicaba: parecia que el alta
   del estado no se habia guardado.

   Lo que hace esto: al abrir el modal le pregunta al servidor las firmas de
   los catalogos -UNA consulta- y las compara con las que trajo la pagina en
   data-firmas-catalogos. Si ninguna cambio, no hace nada mas.

   Si la consulta falla no se avisa por pantalla, a proposito: no se pudo
   comprobar, pero el combo que ya estaba sigue sirviendo. Interrumpir a
   alguien que estaba por cargar una marca, para contarle que no se pudo
   verificar si habia un estado nuevo, es peor que no decir nada. Queda en la
   consola.

   Es el mismo mecanismo que Compras, con un solo combo en vez de cinco.
   ========================================================================= */

var COMBOS_CATALOGO_MARCAS = {
    'estados': '#codesta'
};

var firmasCatalogosMarcas = (function () {
    var el = document.getElementById('modalmarcas');
    if (!el) { return {}; }
    try {
        return JSON.parse(el.getAttribute('data-firmas-catalogos') || '{}');
    } catch (e) {
        console.error('[Marcas] No se pudieron leer las firmas de catalogos:', e);
        return {};
    }
})();

/* Vuelve a armar un <select> CONSERVANDO lo que el usuario tenia elegido.

   Lo del valor elegido no es un detalle: esto puede correr con el modal
   abierto en una edicion. Si el valor sigue existiendo se repone; si lo
   dieron de baja, el combo queda en el placeholder y el required obliga a
   elegir de nuevo, que es lo correcto: no se puede guardar apuntando a algo
   que ya no esta. */
function repintarComboMarcas(selector, opciones) {
    var $sel = $(selector);
    if (!$sel.length) { return; }

    var elegido      = $sel.val();
    var $placeholder = $sel.find('option[disabled]').first().clone();

    $sel.empty();
    if ($placeholder.length) { $sel.append($placeholder); }

    if (!opciones || !opciones.length) {
        $sel.append($('<option>', { disabled: true, text: '(no hay opciones cargadas)' }));
        return;
    }

    opciones.forEach(function (o) {
        /* $('<option>', {text: ...}) escapa el texto solo. Con .append de una
           cadena armada a mano, un estado con < o > se interpretaria como
           HTML. */
        $sel.append($('<option>', { value: o.id, text: o.texto }));
    });

    if (elegido !== null && elegido !== '' &&
        $sel.find('option[value="' + String(elegido).replace(/"/g, '\\"') + '"]').length) {
        $sel.val(elegido);
    }
}

function refrescarCatalogosMarcas() {

    $.ajax({
        url: '../../controladores/catalogos.php?op=firmas',
        type: 'get',
        dataType: 'json'
    })
    .done(function (resp) {
        if (!resp || !resp.firmas) { return; }

        var cambiados = [];
        for (var nombre in resp.firmas) {
            /* Solo interesan los catalogos que este formulario PINTA. Compras
               tiene cinco combos; Marcas uno. Sin este filtro, un alta de
               proveedores dispararia una consulta al pedo cada vez que se
               abre este modal. */
            if (!COMBOS_CATALOGO_MARCAS[nombre]) { continue; }
            if (firmasCatalogosMarcas[nombre] !== resp.firmas[nombre]) {
                cambiados.push(nombre);
            }
        }

        if (!cambiados.length) { return; }

        console.log('[Marcas] Catalogos que cambiaron, se vuelven a pedir:', cambiados.join(', '));

        cambiados.forEach(function (nombre) {
            $.ajax({
                url: '../../controladores/catalogos.php?op=opciones&catalogo=' + encodeURIComponent(nombre),
                type: 'get',
                dataType: 'json'
            })
            .done(function (r) {
                if (!r || !r.opciones) { return; }
                repintarComboMarcas(COMBOS_CATALOGO_MARCAS[nombre], r.opciones);
                firmasCatalogosMarcas[nombre] = resp.firmas[nombre];
            })
            .fail(function (xhr) {
                console.error('[Marcas] No se pudo refrescar el catalogo ' + nombre + ':', xhr.status);
            });
        });
    })
    .fail(function (xhr) {
        console.error('[Marcas] No se pudieron comprobar los catalogos:', xhr.status);
    });
}

/* En 'show' y no en 'shown': arranca cuando el modal empieza a aparecer, asi
   la consulta viaja mientras corre la animacion y no se ve ningun salto. */
$(document).on('show.bs.modal', '#modalmarcas', refrescarCatalogosMarcas);


/* =========================================================================
   PESTANAS - mismo comportamiento que en Compras
   ========================================================================= */
$(document).on('click', '#nav_marcas .tab-compras', function () {
    var $boton = $(this);
    $('#nav_marcas .tab-compras').removeClass('activa');
    $boton.addClass('activa');

    $('#nav_marcas .tab-compras').each(function () {
        $('#' + $(this).data('panel')).hide();
    });
    $('#' + $boton.data('panel')).show();
});

/* Al abrir el modal se vuelve siempre a la primera pestana: quien dejo
   abierta Auditoria y abre otro registro veria el formulario "vacio" porque
   los campos estan en la pestana de al lado. */
$(document).on('show.bs.modal', '#modalmarcas', function () {
    $('#nav_marcas .tab-compras').first().trigger('click');
});


/* Muestra el boton Eliminar del formulario solo cuando hay una marca
   abierta. En un alta no hay nada que borrar, y un boton rojo visible sobre
   un formulario vacio invita a apretarlo. */
function actualizarBotonEliminarMarca() {
    var hay = $.trim(String($('#codigo_marca').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}


/* =========================================================================
   ALTA
   ========================================================================= */
$(document).on('click', '#btnnuevo', function () {

    /* Antes esto limpiaba #codigo_impuesto, #nombre_impuesto y
       #porcentaje_impuesto: campos de otro modulo que no existen aca. */
    $('#marcas_form')[0].reset();
    $('#codigo_marca').val('');
    estadoPorDefecto('#codesta');   /* antes: .val('') — dejaba el combo sin elegir */
    actualizarBotonEliminarMarca();

    /* La clase 'validado' controla que los avisos rojos aparezcan recien
       despues del primer intento de guardado, no al abrir el modal. */
    $('#marcas_form').removeClass('validado');

    limpiarAuditoria();

    $('#lbltitulo').html('Nuevo Registro');
    $('#modalmarcas').modal('show');
});


function limpiarAuditoria() {
    $('#aud_fecha_alta, #aud_creada_por, #aud_fecha_modificacion, ' +
      '#aud_modificada_por, #aud_fecha_baja').val('');
}


/* =========================================================================
   EDICION
   ========================================================================= */
/* Delegacion en document: #tabla_datos se destruye y se vuelve a crear en
   cada recarga, asi que el handler no puede colgar del elemento.

   El codigo sale de data-id, que es lo que escribe initTablaDatos. Si viniera
   vacio se usa el texto de la celda, que en esta grilla ES el codigo. */
$(document).on('click', '#tabla_datos .marca-link', function (e) {
    e.preventDefault();
    var codigo = $(this).data('id');
    if (codigo === undefined || codigo === null || codigo === '' || codigo === 'undefined') {
        codigo = $.trim($(this).text());
    }
    if (codigo === undefined || codigo === null || codigo === '') { return; }

    $.ajax({
        url: '../../controladores/marcas.php?op=mostrar',
        type: 'post',
        data: { codigo_marca: codigo },

        /* dataType json no es decorativo: sin el, un fatal de PHP llega con
           codigo 200 y cuerpo HTML, jQuery lo da por bueno y el modal se abre
           con los campos en "undefined". Con esto, una respuesta que no sea
           JSON se va por error() y el usuario se entera. */
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success === false) {
            errorMarca(codigo, data && data.error ? data.error : 'respuesta sin success',
                       (data && data.error) ? data.error : null);
            return;
        }

        $('#marcas_form').removeClass('validado');

        $('#codigo_marca').val(data.codigo_marca);
        actualizarBotonEliminarMarca();
        $('#nombre_marca').val(data.nombre_marca);
        $('#codesta').val(data.codesta);

        $('#aud_fecha_alta').val(fechaHora(data.fecha_alta));
        $('#aud_creada_por').val(data.creado_por || data.creada_por || '—');
        $('#aud_fecha_modificacion').val(fechaHora(data.fecha_modificacion));
        $('#aud_modificada_por').val(data.modificado_por || data.modificada_por || '—');
        $('#aud_fecha_baja').val(fechaHora(data.fecha_baja));

        $('#lbltitulo').html('Editar Registro');
        $('#modalmarcas').modal('show');
    })
    .fail(function (xhr) {
        var msg = null;
        try { msg = JSON.parse(xhr.responseText).error; } catch (e) { /* no era JSON */ }
        errorMarca(codigo, 'HTTP ' + xhr.status, msg);
    });
});


/* Fallo al leer una marca: se avisa por los DOS canales, siempre.

   El detalle tecnico NUNCA va a la pantalla: no le dice nada a quien lo lee
   y de paso expone como esta hecho el sistema. */
function errorMarca(codigo, tecnico, usuario) {
    console.error('[Marcas ' + codigo + '] ' + tecnico);
    Swal.fire({
        title: 'Marca N° ' + codigo,
        text: usuario || 'No se pudo abrir la marca. Volve a intentar en unos segundos.',
        icon: 'error'
    });
}


/* =========================================================================
   GUARDADO
   ========================================================================= */
$(document).on('submit', '#marcas_form', function (e) {
    e.preventDefault();

    /* Desde el primer intento fallido se muestran los avisos rojos. Antes de
       eso quedan ocultos: un <input required> vacio esta :invalid desde que
       se abre el modal, y sin esto el formulario aparecia en rojo de entrada,
       como si estuviera roto. */
    $(this).addClass('validado');

    if (!this.checkValidity()) { return; }

    var $btn   = $('#btnguardar');
    var texto  = $btn.text();

    /* El boton se bloquea mientras viaja el pedido.

       Why: dos clics rapidos mandaban dos altas y creaban DOS marcas. Se
       restaura en complete(), que corre tanto si salio bien como si fallo:
       en always() de una version vieja de jQuery no siempre corre. */
    $btn.prop('disabled', true).text('Guardando...');

    $.ajax({
        url: '../../controladores/marcas.php?op=guardar',
        type: 'POST',
        data: new FormData(this),
        contentType: false,
        processData: false,
        dataType: 'json'
    })
    .done(function (data) {
        if (!data || data.success !== true) {
            Swal.fire({
                title: 'Marcas',
                text: (data && data.error) ? data.error : 'No se pudo guardar la marca.',
                icon: 'error'
            });
            return;
        }

        $('#modalmarcas').modal('hide');
        $('#tabla_datos').DataTable().ajax.reload(null, false);

        Swal.fire({ title: 'Marcas', text: 'Guardada correctamente', icon: 'success' });
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar la marca.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { /* no era JSON */ }
        console.error('[Marcas] guardar fallo: HTTP ' + xhr.status);
        Swal.fire({ title: 'Marcas', text: msg, icon: 'error' });
    })
    .always(function () {
        $btn.prop('disabled', false).text(texto);
    });
});


/* =========================================================================
   MARCAR EL FORMULARIO LA PRIMERA VEZ QUE EL NAVEGADOR RECHAZA UN CAMPO

   Sin esto los avisos rojos NO aparecen nunca. Vale la pena entender por que,
   porque es el mismo mecanismo que en Compras y los otros modulos lo van a
   necesitar igual.

   Los avisos cuelgan de :invalid, y un <input required> vacio esta :invalid
   desde que se abre el modal. Para que no salgan todos en rojo de entrada,
   assets/css/compras.css los tapa mientras el <form> no tenga la clase
   'validado':

       form:not(.validado) .peer-invalid\:tw-block { display: none !important; }

   La clase la agrega el handler de submit... que con un campo obligatorio
   vacio NUNCA CORRE: el navegador valida primero, bloquea el envio y el
   evento 'submit' no llega a dispararse. Resultado: el formulario se queda
   mudo, con la burbuja del navegador y ningun aviso propio.

   La salida es 'invalid', que si se dispara -uno por cada campo rechazado-
   justo cuando el navegador bloquea el envio.

   Con addEventListener y en fase de CAPTURA (el tercer argumento en true), no
   con jQuery: 'invalid' no burbujea, asi que un $(form).on('invalid') colgado
   del formulario no se entera de lo que pasa en los campos de adentro.
   ========================================================================= */
(function () {
    var form = document.getElementById('marcas_form');
    if (!form) { return; }
    form.addEventListener('invalid', function () {
        form.classList.add('validado');
    }, true);
})();


/* =========================================================================
   ENTER

   Un <form> con un solo campo de texto se envia con Enter aunque nadie toque
   el boton. En Compras eso guardaba la compra a medio cargar. Aca el riesgo
   es menor -son dos campos- pero el criterio es el mismo: se guarda cuando
   se aprieta Guardar.
   ========================================================================= */
$(document).on('keydown', '#marcas_form input', function (e) {
    if (e.key === 'Enter') { e.preventDefault(); }
});


/* =========================================================================
   BORRADO
   ========================================================================= */
/* El boton vive en el PIE DEL FORMULARIO, al lado de Guardar: se borra la
   marca que se esta mirando, despues de haberla abierto y visto. El codigo
   sale de #codigo_marca, el campo readonly que se llena al abrirla. */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();
    var codigo = $.trim(String($('#codigo_marca').val() || ''));
    if (codigo === undefined || codigo === null || codigo === '') { return; }

    Swal.fire({
        title: 'Eliminar',
        text: '¿Desea eliminar la marca N° ' + codigo + '?',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, eliminar',
        cancelButtonText: 'No'
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: '../../controladores/marcas.php?op=eliminar',
            type: 'post',

            /* El token viaja tambien en el borrado: es una escritura, y el
               servidor la rechaza sin el. */
            data: {
                codigo_marca: codigo,
                csrf: $('#marcas_form input[name=csrf]').val()
            },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({
                    title: 'Marcas',
                    text: (data && data.error) ? data.error : 'No se pudo eliminar.',
                    icon: 'error'
                });
                return;
            }

            /* El reload va DESPUES de confirmar, no antes.

               Why: la version anterior mandaba el borrado y recargaba la
               tabla en la linea siguiente, sin esperar respuesta. Como el
               reload solia ganar la carrera, la fila borrada seguia
               apareciendo, y el cartel "Registro Eliminado" salia igual
               aunque el borrado hubiera fallado. */
            $('#modalmarcas').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Marcas', text: 'Registro eliminado', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo eliminar la marca.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { /* no era JSON */ }
            console.error('[Marcas] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Marcas', text: msg, icon: 'error' });
        });
    });
});


/* =========================================================================
   LA PESTANA AUDITORIA, SOLO CUANDO HAY ALGO QUE AUDITAR

   En un alta los cinco campos salen vacios: son los sellos de lo que paso, y
   todavia no paso nada. Mostrar una solapa que solo tiene rayas invita a
   entrar a buscar algo que no existe.

   Se oculta la PESTANA, no los campos: si se ocultaran solo los campos
   quedaria una solapa vacia, que es peor.

   Se engancha a los mismos dos eventos que el boton Eliminar, y por el mismo
   motivo: al abrir para editar, los datos llegan despues por ajax.
   ========================================================================= */
function actualizarPestanaAuditoria() {
    var hay = $.trim(String($('#codigo_marca').val() || '')) !== '';
    var $tab = $('#nav_marcas [data-panel="marca-auditoria"]');
    $tab.toggle(hay);
    /* Si estabas parado en Auditoria y abris un alta, la pestana desaparece:
       hay que volver a la primera o el formulario se ve vacio. */
    if (!hay && $tab.hasClass('activa')) {
        $('#nav_marcas .tab-compras').first().trigger('click');
    }
}
$(document).on('shown.bs.modal', '#modalmarcas', actualizarPestanaAuditoria);
$(document).ajaxComplete(actualizarPestanaAuditoria);
$(document).on('click', '#btnnuevo', function () {
    setTimeout(actualizarPestanaAuditoria, 0);
});
