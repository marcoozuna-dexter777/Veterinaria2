/* =========================================================================
   CONFIGURACION DE GRILLAS - JS

   Que columnas muestra cada grilla, en que orden y con que titulo.

   EL ORDEN NO SE ESCRIBE, SE ARRASTRA. La posicion en la que queda cada
   fila es lo que termina en la columna `orden` de dbo.campos. Pedirle a
   alguien que escriba numeros a mano es justamente como se llega a tener
   dos filas con orden=1, o huecos.

   El arrastre es HTML5 nativo (draggable + dragover + drop): no hace falta
   jQuery UI ni ninguna libreria extra. Ademas de arrastrar hay flechas
   arriba/abajo, que sirven para ajustar de a una y para quien no puede usar
   el mouse.

   Necesita jQuery, Bootstrap y SweetAlert2. NO usa DataTables.
   ========================================================================= */

var URL_CAM = '../../controladores/campos.php';

var GRILLAS   = [];     // el diagnostico de todas
var TABLA     = null;   // la que se esta editando
var CAMPOS    = [];     // sus campos, EN EL ORDEN en que se ven

function txtCam(v) {
    return $('<div>').text(v === null || v === undefined ? '' : String(v)).html();
}
function attrCam(v) {
    if (v === undefined || v === null) { return ''; }
    return String(v).replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;');
}
function csrfCam() { return $('#csrf_campos').val(); }


/* =========================================================================
   ARRANQUE
   ========================================================================= */
$(document).ready(function () {
    cargarDiagnostico();
});

$(document).on('click', '#btn_recargar', function () { cargarDiagnostico(); });

function cargarDiagnostico() {
    $.getJSON(URL_CAM + '?op=diagnostico')
    .done(function (d) {
        if (!d || !d.success) {
            Swal.fire({ title: 'Configuración de grillas',
                        text: (d && d.error) || 'No se pudo leer el diagnóstico.', icon: 'error' });
            return;
        }
        GRILLAS = d.grillas || [];
        pintarListaTablas();
        pintarSinRegistrar(d.sin_registrar || []);

        /* Si habia una abierta, se vuelve a abrir para que se vea el efecto
           de lo que se acaba de hacer. */
        if (TABLA) { abrirTabla(TABLA); }
    })
    .fail(function (xhr) {
        console.error('[Campos] diagnostico:', xhr.status, xhr.responseText);
        $('#lista_tablas').html('<div class="list-group-item text-danger small">No se pudo leer el diagnóstico.</div>');
    });
}

function pintarListaTablas() {
    var busca = $.trim($('#buscar_tabla').val()).toLowerCase();
    var $l = $('#lista_tablas').empty();
    var rotas = 0;

    GRILLAS.forEach(function (g) {
        if (g.estado_grilla === 'ROTA') { rotas++; }
        if (busca && String(g.nomtab).toLowerCase().indexOf(busca) === -1) { return; }

        $l.append(
            '<button type="button" class="list-group-item list-group-item-action item-tabla py-2' +
            (TABLA === g.nomtab ? ' activa' : '') + '" data-tabla="' + attrCam(g.nomtab) + '">' +
            '<div class="d-flex align-items-center">' +
            '<span>' + txtCam(g.nomtab) + '</span>' +
            '<span class="badge ms-auto gr-' + attrCam(g.estado_grilla) + '">' + txtCam(g.estado_grilla) + '</span>' +
            '</div>' +
            '<div class="pista">' + txtCam(g.en_grilla) + ' de ' + txtCam(g.campos) + ' columnas en la grilla</div>' +
            '</button>');
    });

    if (!$l.children().length) {
        $l.append('<div class="list-group-item text-muted small">Ninguna grilla coincide.</div>');
    }

    $('#badge_rotas').toggle(rotas > 0).text(rotas + ' rota' + (rotas === 1 ? '' : 's'));
    $('#caja_reparar').toggle(rotas > 0);
}

function pintarSinRegistrar(lista) {
    var $s = $('#tabla_nueva').empty()
        .append('<option value="">Tablas todavía sin configurar…</option>');
    lista.forEach(function (t) {
        $s.append('<option value="' + attrCam(t.nomtab) + '">' + txtCam(t.nomtab) +
                  (t.type_desc === 'VIEW' ? ' (vista)' : '') + '</option>');
    });
}

$(document).on('input', '#buscar_tabla', pintarListaTablas);


/* =========================================================================
   ABRIR UNA GRILLA
   ========================================================================= */
$(document).on('click', '.item-tabla', function () {
    abrirTabla($(this).data('tabla'));
});

function abrirTabla(nomtab) {
    $.getJSON(URL_CAM + '?op=campos', { nomtab: nomtab })
    .done(function (d) {
        if (!d || !d.success) {
            Swal.fire({ title: 'Grilla', text: (d && d.error) || 'No se pudieron leer los campos.', icon: 'error' });
            return;
        }
        TABLA  = d.nomtab;
        CAMPOS = d.campos || [];

        $('#sin_seleccion').hide();
        $('#panel_campos').show();
        $('#titulo_tabla').text(TABLA);
        $('#caja_join').val(d.camposjoin || '');
        $('#resultado_prueba').hide().empty();

        pintarDiagnostico(d.diagnostico);
        pintarCampos();
        pintarListaTablas();
    })
    .fail(function (xhr) {
        console.error('[Campos] campos:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Grilla', text: 'No se pudieron leer los campos.', icon: 'error' });
    });
}

function pintarDiagnostico(g) {
    if (!g) { $('#badge_estado').hide(); $('#detalle_diag').hide(); return; }

    $('#badge_estado').show()
        .attr('class', 'badge ms-2 gr-' + g.estado_grilla)
        .text(g.estado_grilla);

    $('#detalle_diag').show()
        .attr('class', 'alert small py-2 ' +
            (g.estado_grilla === 'OK' ? 'alert-success'
             : (g.estado_grilla === 'RIESGO' ? 'alert-warning' : 'alert-danger')))
        .text(g.detalle);
}


/* =========================================================================
   LA LISTA DE CAMPOS
   ========================================================================= */
function pintarCampos() {
    var $tb = $('#tabla_campos tbody').empty();

    CAMPOS.forEach(function (c, i) {
        var apagada = c.estado !== 'SI';
        var $tr = $('<tr>', {
            'data-cod': c.codcamp,
            'class': (apagada ? 'apagada ' : '') + (i === 0 ? 'primera' : ''),
            draggable: true
        });

        $tr.append('<td class="agarre" title="Arrastrá para mover">&#x283F;</td>');
        $tr.append('<td class="pos">' + (i + 1) + '</td>');

        $tr.append('<td><input type="text" class="form-control form-control-sm titulo" maxlength="100" value="' +
                   attrCam(c.nomcampver) + '"></td>');

        $tr.append('<td class="expr">' + txtCam(c.nomcamp) +
                   (Number(c.tiene_join) === 1 ? ' <span class="badge bg-secondary">FROM</span>' : '') + '</td>');

        $tr.append('<td class="expr">' + txtCam(c.nomcamp1 || '—') + '</td>');

        $tr.append('<td class="text-center"><input type="checkbox" class="form-check-input ch-estado"' +
                   (c.estado  === 'SI' ? ' checked' : '') + '></td>');
        $tr.append('<td class="text-center"><input type="checkbox" class="form-check-input ch-visible"' +
                   (c.visible === 'SI' ? ' checked' : '') + '></td>');
        $tr.append('<td class="text-center"><input type="checkbox" class="form-check-input ch-filtro"' +
                   (c.filtro  === 'SI' ? ' checked' : '') + '></td>');

        $tr.append('<td class="text-nowrap">' +
            '<button type="button" class="btn btn-sm btn-link p-0 subir"  title="Subir">&#9650;</button> ' +
            '<button type="button" class="btn btn-sm btn-link p-0 bajar" title="Bajar">&#9660;</button>' +
            '</td>');

        $tb.append($tr);
    });

    avisarPrimera();
}

/* La primera fila es la del ORDER BY: si queda apagada, la grilla no carga.
   Se avisa EN EL MOMENTO, no recien al guardar. */
function avisarPrimera() {
    var mal = CAMPOS.length && CAMPOS[0].estado !== 'SI';
    $('#btn_guardar').toggleClass('btn-danger', !!mal).toggleClass('btn-primary', !mal);

    if (mal) {
        $('#detalle_diag').show().attr('class', 'alert small py-2 alert-danger').html(
            '<b>' + txtCam(CAMPOS[0].nomcampver) + '</b> quedó primera pero está apagada. ' +
            'La primera columna es la que ordena la grilla, así que tiene que estar en la grilla. ' +
            'Prendéla, o subí otra columna arriba de todo.');
    }
}

/* Lo tildado se guarda en memoria al instante: asi reordenar no pierde lo
   que se venia cambiando. Al servidor recien va con Guardar. */
function indiceDeFila($tr) {
    return $('#tabla_campos tbody tr').index($tr);
}

$(document).on('change', '#tabla_campos .ch-estado, #tabla_campos .ch-visible, #tabla_campos .ch-filtro', function () {
    var $tr = $(this).closest('tr');
    var i   = indiceDeFila($tr);
    if (i < 0) { return; }

    CAMPOS[i].estado  = $tr.find('.ch-estado').is(':checked')  ? 'SI' : 'NO';
    CAMPOS[i].visible = $tr.find('.ch-visible').is(':checked') ? 'SI' : 'NO';
    CAMPOS[i].filtro  = $tr.find('.ch-filtro').is(':checked')  ? 'SI' : 'NO';

    $tr.toggleClass('apagada', CAMPOS[i].estado !== 'SI');
    avisarPrimera();
});

$(document).on('input', '#tabla_campos .titulo', function () {
    var i = indiceDeFila($(this).closest('tr'));
    if (i >= 0) { CAMPOS[i].nomcampver = $(this).val(); }
});


/* =========================================================================
   MOVER FILAS

   Una sola funcion mueve de verdad -sobre el arreglo CAMPOS- y repinta.
   Arrastrar y las flechas terminan las dos aca, asi no hay dos caminos que
   se puedan desincronizar.
   ========================================================================= */
function moverCampo(desde, hasta) {
    if (desde === hasta || desde < 0 || hasta < 0 || hasta >= CAMPOS.length) { return; }
    var x = CAMPOS.splice(desde, 1)[0];
    CAMPOS.splice(hasta, 0, x);
    pintarCampos();
}

$(document).on('click', '#tabla_campos .subir', function () {
    var i = indiceDeFila($(this).closest('tr'));
    moverCampo(i, i - 1);
});
$(document).on('click', '#tabla_campos .bajar', function () {
    var i = indiceDeFila($(this).closest('tr'));
    moverCampo(i, i + 1);
});

/* --- arrastre nativo --- */
var ARRASTRANDO = -1;

$(document).on('dragstart', '#tabla_campos tbody tr', function (e) {
    ARRASTRANDO = indiceDeFila($(this));
    $(this).addClass('arrastrando');
    /* Firefox no dispara drop si no se setea algo en dataTransfer. */
    try { e.originalEvent.dataTransfer.setData('text/plain', String(ARRASTRANDO)); } catch (x) {}
    try { e.originalEvent.dataTransfer.effectAllowed = 'move'; } catch (x) {}
});

$(document).on('dragover', '#tabla_campos tbody tr', function (e) {
    e.preventDefault();
    try { e.originalEvent.dataTransfer.dropEffect = 'move'; } catch (x) {}
    $('#tabla_campos tbody tr').removeClass('encima');
    $(this).addClass('encima');
});

$(document).on('dragleave', '#tabla_campos tbody tr', function () {
    $(this).removeClass('encima');
});

$(document).on('drop', '#tabla_campos tbody tr', function (e) {
    e.preventDefault();
    var hasta = indiceDeFila($(this));
    $('#tabla_campos tbody tr').removeClass('encima arrastrando');
    if (ARRASTRANDO >= 0) { moverCampo(ARRASTRANDO, hasta); }
    ARRASTRANDO = -1;
});

$(document).on('dragend', '#tabla_campos tbody tr', function () {
    $('#tabla_campos tbody tr').removeClass('encima arrastrando');
    ARRASTRANDO = -1;
});


/* =========================================================================
   GUARDAR
   ========================================================================= */
$(document).on('click', '#btn_guardar', function () {
    if (!TABLA || !CAMPOS.length) { return; }

    if (CAMPOS[0].estado !== 'SI') {
        Swal.fire({
            title: 'La primera columna está apagada',
            html: 'La grilla se ordena por la primera columna, así que tiene que estar encendida.<br>' +
                  '<span class="pista">Prendé <b>' + txtCam(CAMPOS[0].nomcampver) + '</b>, ' +
                  'o subí otra columna arriba de todo.</span>',
            icon: 'warning'
        });
        return;
    }

    /* Las filas viajan EN ORDEN; la posicion la numera el servidor contando
       como llegan. Asi no hay forma de mandar huecos ni repetidas. */
    var lineas = CAMPOS.map(function (c) {
        return {
            codcamp:    c.codcamp,
            nomcampver: c.nomcampver,
            estado:     c.estado,
            visible:    c.visible,
            filtro:     c.filtro
        };
    });

    var $b = $(this).prop('disabled', true);

    $.ajax({
        url: URL_CAM + '?op=guardar', type: 'POST', dataType: 'json',
        data: { csrf: csrfCam(), nomtab: TABLA, lineas: lineas, camposjoin: $('#caja_join').val() }
    })
    .done(function (d) {
        if (!d || !d.success) {
            Swal.fire({ title: 'No se pudo guardar', text: (d && d.error) || 'No se pudo guardar.', icon: 'error' });
            return;
        }
        pintarDiagnostico(d.diagnostico);
        mostrarPrueba(d.prueba);

        Swal.fire({
            title: 'Guardado',
            html: d.prueba && d.prueba.ok
                ? 'La grilla carga: <b>' + d.prueba.filas + '</b> filas, ' + d.prueba.columnas + ' columnas.'
                : '<span class="text-danger">Se guardó, pero la grilla todavía no carga. Mirá el detalle abajo.</span>',
            icon: (d.prueba && d.prueba.ok) ? 'success' : 'warning',
            timer: (d.prueba && d.prueba.ok) ? 2000 : undefined,
            showConfirmButton: !(d.prueba && d.prueba.ok)
        }).then(function () { cargarDiagnostico(); });
    })
    .fail(function (xhr) {
        console.error('[Campos] guardar:', xhr.status, xhr.responseText);
        var m = 'No se pudo guardar.';
        try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
        Swal.fire({ title: 'No se pudo guardar', text: m, icon: 'error' });
    })
    .always(function () { $b.prop('disabled', false); });
});


/* =========================================================================
   PROBAR LA GRILLA

   Corre `listar` de verdad. El diagnostico mira la configuracion; esto
   ejecuta la consulta, que es lo unico que prueba que ande: puede cumplir
   todas las reglas y fallar igual porque el FROM nombra una tabla que no
   existe o una columna quedo ambigua.
   ========================================================================= */
$(document).on('click', '#btn_probar', function () {
    if (!TABLA) { return; }
    var $b = $(this).prop('disabled', true);

    $.getJSON(URL_CAM + '?op=probar', { nomtab: TABLA })
    .done(function (d) { mostrarPrueba(d && d.prueba); })
    .fail(function (xhr) {
        console.error('[Campos] probar:', xhr.status, xhr.responseText);
        mostrarPrueba({ ok: false, error: 'No se pudo probar la grilla.' });
    })
    .always(function () { $b.prop('disabled', false); });
});

function mostrarPrueba(p) {
    var $r = $('#resultado_prueba').show().empty();
    if (!p) { $r.hide(); return; }

    if (!p.ok) {
        $r.append('<div class="alert alert-danger small py-2 mb-0">' +
                  '<b>La grilla no carga.</b><div class="expr mt-1">' + txtCam(p.error) + '</div></div>');
        return;
    }

    var h = '<div class="alert alert-success small py-2 mb-2">' +
            '<b>La grilla carga.</b> ' + p.filas + ' fila(s), ' + p.columnas + ' columna(s).</div>';

    if (p.muestra && p.muestra.length) {
        h += '<div class="table-responsive"><table class="table table-sm table-bordered mb-0"><tbody>';
        p.muestra.forEach(function (f) {
            h += '<tr>' + f.map(function (v) {
                return '<td class="expr">' + txtCam(v === null ? '—' : String(v).substr(0, 40)) + '</td>';
            }).join('') + '</tr>';
        });
        h += '</tbody></table></div><div class="pista mt-1">Primeras filas tal como salen de la consulta.</div>';
    }
    $r.append(h);
}


/* =========================================================================
   REPARAR las grillas rotas
   ========================================================================= */
$(document).on('click', '#btn_reparar_todo', function () {

    $.ajax({ url: URL_CAM + '?op=reparar', type: 'POST', dataType: 'json',
             data: { csrf: csrfCam(), simular: '1' } })
    .done(function (d) {
        if (!d || !d.success) {
            Swal.fire({ title: 'Reparar', text: (d && d.error) || 'No se pudo simular.', icon: 'error' });
            return;
        }
        var lista = d.resultado || [];
        if (!lista.length || (lista[0] && lista[0].resultado)) {
            Swal.fire({ title: 'Nada que reparar', text: 'Todas las grillas están bien configuradas.', icon: 'info' });
            return;
        }

        var h = '<div class="text-start"><p>Se van a reparar estas grillas:</p><ul class="small">';
        lista.forEach(function (x) {
            h += '<li><b>' + txtCam(x.nomtab) + '</b> — ' + txtCam(x.problema) + '</li>';
        });
        h += '</ul><p class="small text-muted">Se numera el orden respetando las columnas y los títulos ' +
             'que ya tenés. No se regenera nada ni se pierde lo que hayas ajustado.</p></div>';

        Swal.fire({
            title: 'Reparar ' + lista.length + ' grilla(s)',
            html: h, icon: 'question',
            showCancelButton: true, confirmButtonText: 'Sí, reparar', cancelButtonText: 'No'
        }).then(function (r) {
            if (!r.isConfirmed) { return; }

            $.ajax({ url: URL_CAM + '?op=reparar', type: 'POST', dataType: 'json',
                     data: { csrf: csrfCam(), simular: '0' } })
            .done(function (x) {
                if (!x || !x.success) {
                    Swal.fire({ title: 'No se pudo reparar', text: (x && x.error) || '', icon: 'error' });
                    return;
                }
                Swal.fire({ title: 'Listo',
                            text: 'Se repararon ' + (x.resultado || []).length + ' grilla(s).',
                            icon: 'success' })
                    .then(function () { cargarDiagnostico(); });
            })
            .fail(function (xhr) {
                console.error('[Campos] reparar:', xhr.status, xhr.responseText);
                Swal.fire({ title: 'No se pudo reparar', text: 'No se pudo reparar.', icon: 'error' });
            });
        });
    })
    .fail(function (xhr) {
        console.error('[Campos] reparar simular:', xhr.status, xhr.responseText);
        Swal.fire({ title: 'Reparar', text: 'No se pudo simular la reparación.', icon: 'error' });
    });
});


/* =========================================================================
   GENERAR la configuracion de una tabla nueva
   ========================================================================= */
$(document).on('click', '#btn_registrar', function () {
    var t = $('#tabla_nueva').val();
    if (!t) {
        Swal.fire({ title: 'Elegí una tabla', text: 'Seleccioná qué tabla querés configurar.', icon: 'warning' });
        return;
    }

    Swal.fire({
        title: 'Generar la grilla de ' + t,
        html: '<div class="text-start small">Se leen las columnas y las claves foráneas de la tabla ' +
              'y se arma la configuración sola:<ul>' +
              '<li>las columnas de auditoría entran apagadas;</li>' +
              '<li>las claves foráneas muestran el <b>nombre</b>, no el código;</li>' +
              '<li>el JOIN es <code>LEFT</code> si la columna admite nulos, para no perder filas.</li>' +
              '</ul></div>',
        input: 'number',
        inputLabel: 'Cuántas columnas dejar encendidas',
        inputValue: 12,
        icon: 'question',
        showCancelButton: true, confirmButtonText: 'Generar', cancelButtonText: 'Cancelar'
    }).then(function (r) {
        if (!r.isConfirmed) { return; }

        $.ajax({ url: URL_CAM + '?op=registrar', type: 'POST', dataType: 'json',
                 data: { csrf: csrfCam(), nomtab: t, rehacer: '0', max: r.value } })
        .done(function (d) {
            if (!d || !d.success) {
                Swal.fire({ title: 'No se pudo generar', text: (d && d.error) || '', icon: 'error' });
                return;
            }
            Swal.fire({
                title: 'Grilla generada',
                html: (d.resultado ? d.resultado.en_grilla + ' de ' + d.resultado.campos + ' columnas encendidas.' : '') +
                      (d.prueba && d.prueba.ok
                        ? '<br>La grilla carga: <b>' + d.prueba.filas + '</b> filas.'
                        : '<br><span class="text-danger">Ojo: todavía no carga, revisá el FROM.</span>'),
                icon: (d.prueba && d.prueba.ok) ? 'success' : 'warning'
            }).then(function () {
                TABLA = t;
                cargarDiagnostico();
            });
        })
        .fail(function (xhr) {
            console.error('[Campos] registrar:', xhr.status, xhr.responseText);
            var m = 'No se pudo generar la grilla.';
            try { var j = JSON.parse(xhr.responseText); if (j && j.error) { m = j.error; } } catch (e) {}
            Swal.fire({ title: 'No se pudo generar', text: m, icon: 'error' });
        });
    });
});
