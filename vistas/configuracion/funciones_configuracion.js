/* =========================================================================
   CONFIGURACION DEL SISTEMA

   La tabla dbo.Configuracion es clave y valor, y hasta ahora se editaba por
   SQL. Esta pantalla la muestra agrupada y con nombres en castellano,
   porque "stock_dias_aviso_vencimiento" no le dice nada a quien atiende.

   La pantalla NO inventa claves: muestra las que estan en la tabla. Si
   aparece una clave nueva que este archivo no conoce, cae en "Otros" con su
   nombre crudo y se puede editar igual. Al revés también: si una clave que
   esperamos no está en la tabla, se avisa arriba en vez de dibujar un campo
   que no guarda en ninguna parte.

   Necesita, en este orden: jQuery, Bootstrap y SweetAlert2.
   ========================================================================= */

var URL_CFG = "../../controladores/configuracion.php";

/* Lo que sabemos de cada clave: en qué grupo va, cómo se llama en
   castellano, qué explicar debajo y, cuando el valor es de una lista
   cerrada, cuáles son las opciones.

   Sin esto la pantalla seguiría funcionando -caerían todas en "Otros"-,
   pero una configuración que no explica qué hace cada número es una
   configuración que nadie toca. */
var CLAVES_CONOCIDAS = {
    clinica_nombre: {
        grupo: 'clinica', etiqueta: 'Nombre de la veterinaria',
        ayuda: 'Va en el encabezado de recetas, certificados y remisiones.'
    },
    clinica_ruc: {
        grupo: 'clinica', etiqueta: 'RUC',
        ayuda: 'Sale impreso en los documentos.'
    },
    clinica_direccion: {
        grupo: 'clinica', etiqueta: 'Dirección',
        ayuda: 'Sin nombre y dirección, el encabezado de los documentos sale vacío.'
    },
    clinica_telefono: { grupo: 'clinica', etiqueta: 'Teléfono' },
    clinica_ciudad:   { grupo: 'clinica', etiqueta: 'Ciudad' },
    clinica_pie: {
        grupo: 'clinica', etiqueta: 'Pie de los documentos',
        ayuda: 'La línea que se imprime al final de cada hoja.', largo: true
    },
    clinica_logo: {
        grupo: 'clinica', etiqueta: 'Logo de la veterinaria', imagen: true,
        ayuda: 'Reemplaza el logo de la plantilla en el menú de la izquierda. '
             + 'JPG, PNG o WEBP, hasta 4 MB. Un PNG con fondo transparente queda mejor.'
    },

    stock_dias_aviso_vencimiento: {
        grupo: 'stock', etiqueta: 'Días de aviso de vencimiento', numero: true,
        ayuda: 'Con cuántos días de anticipación un lote aparece en la lista de vencimientos. La usan la consulta de stock y la pantalla de Vencimientos: es la misma para las dos, a propósito.'
    },
    stock_politica_lote: {
        grupo: 'stock', etiqueta: 'De qué lote sale la mercadería',
        opciones: [['FEFO', 'FEFO — primero el que vence antes'],
                   ['MANUAL', 'MANUAL — lo elige quien carga']],
        ayuda: 'FEFO reparte la salida empezando por el lote que vence primero.'
    },
    stock_costeo_moneda: {
        grupo: 'stock', etiqueta: 'Cómo se costea en otra moneda',
        opciones: [['MONEDA_BASE', 'MONEDA_BASE — todo a moneda base (exige cotización)'],
                   ['POR_MONEDA', 'POR_MONEDA — un promedio por moneda']],
        ayuda: 'Con MONEDA_BASE, recibir una orden en otra moneda necesita la cotización cargada.'
    },
    moneda_base: {
        grupo: 'stock', etiqueta: 'Moneda base', numero: true,
        ayuda: 'El código de la moneda en la que se lleva el costo. Sale de Monedas.'
    },

    reposicion_dias_consumo: {
        grupo: 'reposicion', etiqueta: 'Días de consumo que se miran', numero: true,
        ayuda: 'Cuántos días hacia atrás se promedia la salida para estimar el consumo diario.'
    },
    reposicion_dias_cobertura: {
        grupo: 'reposicion', etiqueta: 'Días de cobertura', numero: true,
        ayuda: 'Para cuántos días se quiere tener mercadería. Con el lead time del producto define el objetivo cuando no hay stock máximo cargado.'
    }
};

var GRUPOS = [
    { id: 'clinica',    titulo: 'Datos de la veterinaria',
      detalle: 'Es lo que sale impreso en recetas, certificados y remisiones.' },
    { id: 'stock',      titulo: 'Stock y costos',
      detalle: 'Cambian cómo salen los lotes y cómo se calcula el costo. Tocarlos no recalcula lo ya registrado.' },
    { id: 'reposicion', titulo: 'Reposición',
      detalle: 'Con qué criterio se sugiere cuánto comprar.' },
    { id: 'otros',      titulo: 'Otras claves',
      detalle: 'Claves que esta pantalla todavía no conoce. Se editan igual.' }
];

/* Un valor puede traer < o &: sin escapar se interpreta como HTML. */
function escCfg(t) {
    return $('<div>').text(t === null || t === undefined ? '' : t).html();
}

function avisoCfg(texto) {
    var caja = $('#cfg_aviso');
    if (texto) { caja.removeClass('d-none').text(texto); }
    else { caja.addClass('d-none').text(''); }
}

function campoCfg(clave, valor, def) {
    def = def || {};
    var id = 'cfg_' + clave;
    var sinCargar = (valor === null || valor === '' || valor === 'PONER_AQUI');

    var control;

    /* UNA IMAGEN, no un texto.

       El valor guardado es el nombre del archivo, pero mostrarle ese nombre
       al usuario en una cajita de texto no sirve de nada: no lo puede
       escribir a mano -el archivo tiene que existir en el disco- y verlo no
       le dice si el logo quedo bien.

       Asi que esta clave se dibuja distinta: la imagen que hay hoy, un
       selector de archivo y un boton de quitar. Y NO entra en el "Guardar"
       del grupo, porque una imagen no viaja por el mismo camino que un
       texto: tiene su propio controlador, que la valida y la vuelve a
       generar.

       Queda afuera del "Guardar" del grupo sola, sin ninguna marca: ese
       guardado recorre los [data-clave] de la tarjeta, y ninguno de los
       controles de aca lleva ese atributo. */
    if (def.imagen) {
        var tieneImagen = !sinCargar;
        var previa = tieneImagen
            ? '<img src="../../archivos/logo/' + encodeURIComponent(valor) + '?v=' + Date.now() + '"'
              + ' alt="Logo" class="border rounded bg-light p-2"'
              + ' style="max-height:70px;max-width:220px;object-fit:contain">'
            : '<span class="text-muted small">Todavía no hay logo cargado. '
              + 'Se está usando el de la plantilla.</span>';

        return '<div class="col-12">'
             + '<label class="form-label">' + escCfg(def.etiqueta || clave) + '</label>'
             + '<div class="d-flex align-items-center gap-3 flex-wrap mb-2" id="cfg_logo_previa">'
             +   previa
             + '</div>'
             + '<div class="d-flex align-items-center gap-2 flex-wrap">'
             +   '<input type="file" class="form-control" id="cfg_logo_archivo"'
             +     ' accept="image/jpeg,image/png,image/webp" style="max-width:340px">'
             +   '<button type="button" class="btn btn-primary" id="cfg_logo_subir">Subir</button>'
             +   '<button type="button" class="btn btn-outline-danger'
             +     (tieneImagen ? '' : ' d-none') + '" id="cfg_logo_quitar">Quitar el logo</button>'
             + '</div>'
             + (def.ayuda ? '<div class="form-text">' + escCfg(def.ayuda) + '</div>' : '')
             + '<div class="cfg-clave">' + escCfg(clave) + '</div>'
             + '</div>';
    }

    if (def.opciones) {
        control = '<select class="form-select" id="' + id + '" data-clave="' + escCfg(clave) + '">';
        def.opciones.forEach(function (o) {
            control += '<option value="' + escCfg(o[0]) + '"'
                     + (String(valor) === String(o[0]) ? ' selected' : '') + '>'
                     + escCfg(o[1]) + '</option>';
        });
        control += '</select>';
    } else if (def.largo) {
        control = '<textarea class="form-control' + (sinCargar ? ' cfg-sin-cargar' : '')
                + '" id="' + id + '" data-clave="' + escCfg(clave)
                + '" rows="2">' + escCfg(valor) + '</textarea>';
    } else {
        control = '<input type="' + (def.numero ? 'number' : 'text') + '"'
                + ' class="form-control' + (sinCargar ? ' cfg-sin-cargar' : '') + '"'
                + ' id="' + id + '" data-clave="' + escCfg(clave) + '"'
                + ' value="' + escCfg(valor) + '">';
    }

    return '<div class="col-md-6">'
         + '<label class="form-label" for="' + id + '">'
         + escCfg(def.etiqueta || clave) + '</label>'
         + control
         + (def.ayuda ? '<div class="form-text">' + escCfg(def.ayuda) + '</div>' : '')
         + '<div class="cfg-clave">' + escCfg(clave) + '</div>'
         + '</div>';
}

function pintarCfg(claves) {
    var porGrupo = {};
    GRUPOS.forEach(function (g) { porGrupo[g.id] = []; });

    claves.forEach(function (fila) {
        var clave = fila.clave;
        var def   = CLAVES_CONOCIDAS[clave] || {};
        var grupo = def.grupo || 'otros';
        porGrupo[grupo].push(campoCfg(clave, fila.valor, def));
    });

    /* Una clave que esperamos y no está en la tabla: se avisa, no se dibuja.
       Un campo que guarda en ninguna parte es peor que no tenerlo. */
    var presentes = claves.map(function (f) { return f.clave; });
    var faltan = Object.keys(CLAVES_CONOCIDAS).filter(function (c) {
        return presentes.indexOf(c) === -1;
    });

    var html = '';
    GRUPOS.forEach(function (g) {
        if (porGrupo[g.id].length === 0) { return; }
        html += '<div class="card">'
              + '  <div class="card-header">'
              + '    <h5 class="card-title mb-1">' + escCfg(g.titulo) + '</h5>'
              + '    <p class="text-muted mb-0 small">' + escCfg(g.detalle) + '</p>'
              + '  </div>'
              + '  <div class="card-body"><div class="row gy-3">'
              + porGrupo[g.id].join('')
              + '  </div></div>'
              + '  <div class="card-footer cfg-grupo-pie">'
              + '    <button type="button" class="btn btn-primary btn-sm" data-guardar="' + g.id + '">Guardar</button>'
              + '    <span class="cfg-estado text-muted" data-estado="' + g.id + '"></span>'
              + '  </div>'
              + '</div>';
    });

    $('#cfg_grupos').html(html || '<div class="text-muted">La tabla de configuración está vacía.</div>');

    if (faltan.length) {
        avisoCfg('Estas claves no están en la configuración, así que no se muestran: '
               + faltan.join(', ') + '. Las crea el script que las usa.');
    } else {
        avisoCfg('');
    }
}

function cargarCfg() {
    $.getJSON(URL_CFG + "?op=listar")
        .done(function (r) {
            if (!r || !r.success) {
                $('#cfg_grupos').html('');
                avisoCfg((r && r.error) || 'No se pudo leer la configuración.');
                return;
            }
            pintarCfg(r.claves || []);
        })
        .fail(function (xhr) {
            $('#cfg_grupos').html('');
            avisoCfg(xhr.status === 401
                ? 'Tu sesión expiró. Volvé a entrar.'
                : 'No se pudo leer la configuración.');
        });
}

/* Guarda el grupo entero: así se completa, nadie carga el RUC y se va. */
$(document).on('click', '#cfg_grupos button[data-guardar]', function () {
    var grupo  = $(this).data('guardar');
    var $boton = $(this);
    var $tarjeta = $boton.closest('.card');
    var $estado = $tarjeta.find('[data-estado]');

    var datos = { csrf: $('#cfg_csrf').val() };
    var cuantas = 0;

    $tarjeta.find('[data-clave]').each(function () {
        datos['claves[' + $(this).data('clave') + ']'] = $(this).val();
        cuantas++;
    });

    if (cuantas === 0) { return; }

    $boton.prop('disabled', true);
    $estado.removeClass('text-danger text-success').addClass('text-muted').text('Guardando…');

    $.ajax({ url: URL_CFG + "?op=guardar", type: "POST", dataType: "json", data: datos })
        .done(function (r) {
            /* Se mira el "success" en vez de dar por hecho que salió bien. */
            if (!r || !r.success) {
                $estado.removeClass('text-muted').addClass('text-danger')
                       .text((r && r.error) || 'No se pudo guardar.');
                return;
            }
            $estado.removeClass('text-muted').addClass('text-success')
                   .text('Guardado.');
            /* El rojo del campo sin cargar se saca al guardar algo. */
            $tarjeta.find('.cfg-sin-cargar').each(function () {
                if ($.trim($(this).val()) !== '' && $.trim($(this).val()) !== 'PONER_AQUI') {
                    $(this).removeClass('cfg-sin-cargar');
                }
            });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo guardar.';
            try {
                var r = JSON.parse(xhr.responseText);
                if (r && r.error) { msg = r.error; }
            } catch (e) { /* llegó algo que no era JSON */ }
            if (xhr.status === 401) { msg = 'Tu sesión expiró. Volvé a entrar.'; }
            if (xhr.status === 403) { msg = 'Recargá la página y volvé a intentar.'; }
            $estado.removeClass('text-muted').addClass('text-danger').text(msg);
        })
        .always(function () { $boton.prop('disabled', false); });
});

/* =========================================================================
   EL LOGO

   Va por controladores/imagenes.php y no por el guardado comun de esta
   pantalla: una imagen necesita multipart, validarse por contenido y
   volver a generarse. Todo eso vive en ese controlador.

   Los dos botones recargan la pantalla al terminar. Es a proposito: el
   logo esta en el menu de la izquierda, que lo dibuja PHP, y recargar deja
   el menu y la vista previa al dia de una sola vez en vez de tener dos
   caminos que puedan quedar distintos.
   ========================================================================= */

$(document).on('click', '#cfg_logo_subir', function () {
    var entrada = document.getElementById('cfg_logo_archivo');

    if (!entrada || !entrada.files || !entrada.files[0]) {
        avisoCfg('Elegí una imagen primero.');
        return;
    }

    var archivo = entrada.files[0];

    /* Los mismos limites que el servidor, para avisar antes de subir 4 MB
       y que recien ahi los rechacen. El servidor igual los vuelve a
       comprobar: esto es comodidad, no seguridad. */
    if (['image/jpeg', 'image/png', 'image/webp'].indexOf(archivo.type) === -1) {
        avisoCfg('Solo se aceptan imágenes JPG, PNG o WEBP.');
        return;
    }
    if (archivo.size > 4 * 1024 * 1024) {
        avisoCfg('La imagen pesa ' + (archivo.size / 1024 / 1024).toFixed(1)
               + ' MB y el máximo son 4 MB.');
        return;
    }

    var $boton = $(this).prop('disabled', true).text('Subiendo…');

    var fd = new FormData();
    fd.append('imagen', archivo);
    fd.append('csrf', $('#cfg_csrf').val());

    $.ajax({
        url: '../../controladores/imagenes.php?op=subir_logo',
        type: 'POST', dataType: 'json',
        data: fd, contentType: false, processData: false
    })
    .done(function (r) {
        if (!r || r.success !== true) {
            avisoCfg((r && r.error) || 'No se pudo guardar el logo.');
            $boton.prop('disabled', false).text('Subir');
            return;
        }
        location.reload();
    })
    .fail(function (xhr) {
        var msg = 'No se pudo guardar el logo.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { }
        if (xhr.status === 401) { msg = 'Tu sesión expiró. Volvé a entrar.'; }
        avisoCfg(msg);
        $boton.prop('disabled', false).text('Subir');
    });
});

$(document).on('click', '#cfg_logo_quitar', function () {
    var $boton = $(this).prop('disabled', true);

    $.ajax({
        url: '../../controladores/imagenes.php?op=quitar_logo',
        type: 'POST', dataType: 'json',
        data: { csrf: $('#cfg_csrf').val() }
    })
    .done(function (r) {
        if (!r || r.success !== true) {
            avisoCfg((r && r.error) || 'No se pudo quitar el logo.');
            $boton.prop('disabled', false);
            return;
        }
        location.reload();
    })
    .fail(function (xhr) {
        var msg = 'No se pudo quitar el logo.';
        try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { }
        avisoCfg(msg);
        $boton.prop('disabled', false);
    });
});

$(document).ready(cargarCfg);
