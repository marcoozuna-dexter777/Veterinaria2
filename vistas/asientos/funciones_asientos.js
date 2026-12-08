/* ===========================================================================
   LIBRO DIARIO

   UN ASIENTO NO SE EDITA NI SE BORRA (Ley 1034/83, art. 77). Por eso aca no
   hay "editar": hay "anular", que crea el asiento contrario. Los dos quedan
   a la vista.

   LOS IMPORTES SE SUMAN EN ENTEROS DE DIEZMILESIMAS, NO EN DECIMALES DE
   JAVASCRIPT. 0.1 + 0.2 en coma flotante da 0.30000000000000004, asi que un
   asiento perfectamente cuadrado podria mostrarse como descuadrado por una
   diferencia que no existe. Se multiplica por 10000, se suma en enteros y se
   divide al mostrar. El servidor vuelve a comprobarlo en DECIMAL igual: esto
   es para que el cartel de la pantalla no mienta.

   EL GUARANI NO TIENE DECIMALES, pero las cuentas se guardan con cuatro por
   si alguna vez se opera en otra moneda. Al mostrar se formatea sin
   decimales cuando el importe es entero.
   =========================================================================== */
(function ($) {
    "use strict";

    var URL     = "../../controladores/asientos.php";
    var CUENTAS = [];
    var ASIENTOS = [];

    var ESCALA = 10000;   // cuatro decimales, como DECIMAL(18,4)

    function aEntero(valor) {
        var n = parseFloat(String(valor === null || valor === undefined ? 0 : valor)
                           .replace(',', '.'));
        if (!isFinite(n)) { return 0; }
        return Math.round(n * ESCALA);
    }

    function formato(entero) {
        var n = entero / ESCALA;
        var decimales = (entero % ESCALA === 0) ? 0 : 4;
        return n.toLocaleString('es-PY', { minimumFractionDigits: decimales,
                                           maximumFractionDigits: decimales });
    }

    function formatoNum(valor) { return formato(aEntero(valor)); }

    function esc(s) {
        return $('<div>').text(s === null || s === undefined ? '' : s).html();
    }

    function aviso(texto, clase, donde) {
        $(donde || '#ld_aviso')
            .removeClass('d-none alert-danger alert-success alert-warning')
            .addClass('alert-' + (clase || 'danger')).text(texto);
    }
    function limpiarAviso(donde) { $(donde || '#ld_aviso').addClass('d-none').text(''); }

    function errorDe(xhr, porDefecto) {
        var r = xhr.responseText;
        if (typeof r === 'string') { try { r = JSON.parse(r); } catch (e) { r = null; } }
        if (r && r.error) { return r.error; }
        if (xhr.status === 401) { return "Tu sesión venció. Volvé a entrar."; }
        return porDefecto;
    }

    /* Nunca new Date() sobre un texto de fecha: lo interpreta como UTC y en
       Paraguay (UTC-3) el dia se corre uno para atras. */
    function hoyTexto() {
        var d = new Date();
        return d.getFullYear() + '-'
             + String(d.getMonth() + 1).padStart(2, '0') + '-'
             + String(d.getDate()).padStart(2, '0');
    }
    function fechaLinda(aaaammdd) {
        if (!aaaammdd) { return ''; }
        var p = String(aaaammdd).substring(0, 10).split('-');
        return p.length === 3 ? p[2] + '/' + p[1] + '/' + p[0] : aaaammdd;
    }

    /* ---------------------------------------------------------------------
       LEER
       --------------------------------------------------------------------- */
    function cargar() {
        var q = $.param({
            desde: $('#ld_desde').val() || '',
            hasta: $('#ld_hasta').val() || '',
            tipo:  $('#ld_tipo').val()  || '',
            texto: $.trim($('#ld_texto').val() || ''),
            ver_anulados: $('#ld_ver_anulados').is(':checked') ? 'SI' : 'NO'
        });

        $.ajax({ url: URL + "?op=listar&" + q, type: "GET", dataType: "json" })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo leer.'); return; }
             ASIENTOS = r.asientos || [];
             CUENTAS  = r.cuentas  || [];
             dibujar();
             pintarResumen(r.resumen || {}, r.problemas || []);
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo leer el libro diario.')); });
    }

    function pintarResumen(r, problemas) {
        var dif = aEntero(r.suma_debe) - aEntero(r.suma_haber);
        $('#ld_resumen').html(
            (r.asientos || 0) + ' asiento(s) · '
          + (r.anulados || 0) + ' anulado(s) · '
          + 'debe ' + formatoNum(r.suma_debe) + ' · haber ' + formatoNum(r.suma_haber) + ' · '
          + '<span class="' + (dif === 0 ? 'ld-cuadra' : 'ld-nocuadra') + '">'
          + (dif === 0 ? 'cuadra' : 'NO CUADRA: ' + formato(dif)) + '</span>');

        if (problemas.length) {
            $('#ld_problemas').removeClass('d-none').html(
                '<strong>El control del libro encontró ' + problemas.length + ' problema(s):</strong><ul class="mb-0 mt-1">'
              + problemas.map(function (p) {
                    return '<li>' + esc(p.problema) + ' — ' + esc(p.detalle) + '</li>';
                }).join('') + '</ul>');
        } else {
            $('#ld_problemas').addClass('d-none').empty();
        }
    }

    function dibujar() {
        if (!ASIENTOS.length) {
            $('#ld_cuerpo').html('<tr><td colspan="6" class="text-muted">'
                + 'No hay asientos para ese filtro.</td></tr>');
            return;
        }

        var filas = ASIENTOS.map(function (a) {
            var anulado = a.anulado === 'SI';
            var marca = '';
            if (anulado && a.anulado_por) {
                marca = ' <span class="badge bg-secondary">anulado por el N° ' + esc(a.anulado_por) + '</span>';
            } else if (anulado) {
                marca = ' <span class="badge bg-secondary">anulado</span>';
            }
            if (a.revierte_a) {
                marca += ' <span class="badge bg-warning-subtle text-warning">revierte el N° ' + esc(a.revierte_a) + '</span>';
            }
            if (a.origen_modulo) {
                marca += ' <span class="badge bg-light text-muted">' + esc(a.origen_modulo) + '</span>';
            }

            return '<tr class="' + (anulado ? 'ld-anulado' : '') + '">'
                 + '<td class="ld-imp">' + esc(a.numero) + '</td>'
                 + '<td>' + fechaLinda(a.fecha) + '</td>'
                 + '<td><span class="small text-muted">' + esc(a.tipo) + '</span></td>'
                 + '<td class="ld-concepto">' + esc(a.concepto) + marca + '</td>'
                 + '<td class="ld-imp">' + formatoNum(a.total_debe) + '</td>'
                 + '<td class="text-nowrap">'
                 +   '<a href="#" class="ld-ver link-primary small me-2" data-id="' + a.codigo_asiento + '">Ver</a>'
                 +   (anulado || a.tipo === 'REVERSO' ? ''
                      : '<a href="#" class="ld-anular link-danger small" data-id="' + a.codigo_asiento + '">Anular</a>')
                 + '</td>'
                 + '</tr>';
        });

        $('#ld_cuerpo').html(filas.join(''));
    }

    /* ---------------------------------------------------------------------
       NUEVO ASIENTO
       --------------------------------------------------------------------- */
    function comboCuentas(seleccion) {
        var h = ['<select class="form-select form-select-sm ld-cuenta">',
                 '<option value="">— elegí una cuenta —</option>'];
        CUENTAS.forEach(function (c) {
            h.push('<option value="' + c.codigo_cuenta + '"'
                 + (String(c.codigo_cuenta) === String(seleccion) ? ' selected' : '')
                 + '>' + esc(c.codigo) + '  ' + esc(c.nombre) + '</option>');
        });
        h.push('</select>');
        return h.join('');
    }

    function nuevaLinea() {
        return '<tr class="ld-linea">'
             + '<td>' + comboCuentas('') + '</td>'
             + '<td><input type="text" class="form-control form-control-sm ld-det" maxlength="255"></td>'
             + '<td><input type="text" inputmode="decimal" class="form-control form-control-sm ld-imp ld-debe" value=""></td>'
             + '<td><input type="text" inputmode="decimal" class="form-control form-control-sm ld-imp ld-haber" value=""></td>'
             + '<td class="text-center">'
             +   '<a href="#" class="ld-quitar link-danger" title="Quitar la línea">&times;</a></td>'
             + '</tr>';
    }

    function recalcular() {
        var debe = 0, haber = 0;
        $('#ld_lineas tr').each(function () {
            debe  += aEntero($(this).find('.ld-debe').val());
            haber += aEntero($(this).find('.ld-haber').val());
        });
        $('#ld_tot_debe').text(formato(debe));
        $('#ld_tot_haber').text(formato(haber));

        var dif = debe - haber;
        $('#ld_diferencia').text(dif === 0 ? 'cuadra' : formato(dif))
                           .removeClass('ld-cuadra ld-nocuadra')
                           .addClass(dif === 0 ? 'ld-cuadra' : 'ld-nocuadra');
    }

    $(document).on('click', '#ld_nuevo', function () {
        limpiarAviso('#ld_modal_aviso');
        $('#ld_f_fecha').val(hoyTexto());
        $('#ld_f_concepto').val('');
        $('#ld_lineas').html(nuevaLinea() + nuevaLinea());
        recalcular();
        $('#ld_modal').modal('show');
    });

    $(document).on('click', '#ld_agregar_linea', function () {
        $('#ld_lineas').append(nuevaLinea());
    });

    $(document).on('click', '.ld-quitar', function (e) {
        e.preventDefault();
        /* Nunca menos de dos lineas: un asiento de una no puede cuadrar. */
        if ($('#ld_lineas tr').length <= 2) {
            aviso('Un asiento necesita por lo menos dos líneas.', 'warning', '#ld_modal_aviso');
            return;
        }
        $(this).closest('tr').remove();
        recalcular();
    });

    /* Escribir en un lado vacia el otro: una linea es del debe O del haber. */
    $(document).on('input', '.ld-debe', function () {
        if ($.trim($(this).val()) !== '') { $(this).closest('tr').find('.ld-haber').val(''); }
        recalcular();
    });
    $(document).on('input', '.ld-haber', function () {
        if ($.trim($(this).val()) !== '') { $(this).closest('tr').find('.ld-debe').val(''); }
        recalcular();
    });

    $(document).on('click', '#ld_grabar', function () {
        limpiarAviso('#ld_modal_aviso');

        var fecha    = $('#ld_f_fecha').val();
        var concepto = $.trim($('#ld_f_concepto').val());

        if (!fecha)         { aviso('Falta la fecha.', 'danger', '#ld_modal_aviso'); return; }
        if (concepto === '') { aviso('Falta el concepto.', 'danger', '#ld_modal_aviso'); return; }

        var lineas = [], debe = 0, haber = 0, sinCuenta = false;

        $('#ld_lineas tr').each(function () {
            var cuenta = $(this).find('.ld-cuenta').val();
            var d = aEntero($(this).find('.ld-debe').val());
            var h = aEntero($(this).find('.ld-haber').val());

            if (!cuenta && d === 0 && h === 0) { return; }   // fila en blanco: se ignora
            if (!cuenta) { sinCuenta = true; return; }
            if (d === 0 && h === 0) { return; }

            debe += d; haber += h;
            lineas.push({ cuenta: parseInt(cuenta, 10),
                          debe:  d / ESCALA,
                          haber: h / ESCALA,
                          concepto: $.trim($(this).find('.ld-det').val()) });
        });

        if (sinCuenta) { aviso('Hay una línea con importe y sin cuenta elegida.', 'danger', '#ld_modal_aviso'); return; }
        if (lineas.length < 2) { aviso('Un asiento necesita por lo menos dos líneas con importe.', 'danger', '#ld_modal_aviso'); return; }
        if (debe !== haber) {
            aviso('El asiento no cuadra: la diferencia es ' + formato(debe - haber) + '.',
                  'danger', '#ld_modal_aviso');
            return;
        }
        if (debe === 0) { aviso('El asiento suma cero.', 'danger', '#ld_modal_aviso'); return; }

        var boton = $(this).prop('disabled', true).text('Grabando…');

        $.ajax({ url: URL + "?op=guardar", type: "POST", dataType: "json",
                 data: { fecha: fecha, concepto: concepto,
                         detalle: JSON.stringify(lineas), csrf: $('#ld_csrf').val() } })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo grabar.', 'danger', '#ld_modal_aviso'); return; }
             $('#ld_modal').modal('hide');
             aviso('Asiento N° ' + r.numero + ' grabado.', 'success');
             cargar();
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo grabar el asiento.'), 'danger', '#ld_modal_aviso'); })
         .always(function () { boton.prop('disabled', false).text('Grabar asiento'); });
    });

    /* ---------------------------------------------------------------------
       VER
       --------------------------------------------------------------------- */
    $(document).on('click', '.ld-ver', function (e) {
        e.preventDefault();
        var id = $(this).data('id');

        $.ajax({ url: URL + "?op=ver&codigo_asiento=" + encodeURIComponent(id),
                 type: "GET", dataType: "json" })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo leer el asiento.'); return; }
             var c = r.cabecera;

             var filas = r.detalle.map(function (d) {
                 return '<tr>'
                      + '<td class="small text-muted">' + esc(d.cuenta_codigo) + '</td>'
                      + '<td>' + esc(d.cuenta_nombre)
                      +   (d.concepto ? '<div class="small text-muted">' + esc(d.concepto) + '</div>' : '')
                      + '</td>'
                      + '<td class="ld-imp">' + (aEntero(d.debe)  ? formatoNum(d.debe)  : '') + '</td>'
                      + '<td class="ld-imp">' + (aEntero(d.haber) ? formatoNum(d.haber) : '') + '</td>'
                      + '</tr>';
             }).join('');

             $('#ld_ver_titulo').text('Asiento N° ' + c.numero + ' — ' + fechaLinda(c.fecha));
             $('#ld_ver_cuerpo').html(
                 '<p class="mb-2"><strong>' + esc(c.concepto) + '</strong></p>'
               + '<p class="small text-muted">' + esc(c.ejercicio) + ' · ' + esc(c.tipo)
               +   (c.origen_modulo ? ' · generado por ' + esc(c.origen_modulo)
                                      + ' #' + esc(c.origen_codigo) : '')
               +   (c.anulado === 'SI' ? ' · <span class="text-danger">ANULADO'
                      + (c.anulado_por ? ' por el asiento N° ' + esc(c.anulado_por) : '') + '</span>' : '')
               +   (c.revierte_a ? ' · revierte el asiento N° ' + esc(c.revierte_a) : '')
               + '</p>'
               + '<table class="table table-sm mb-0" id="ld_detalle"><thead><tr>'
               + '<th style="width:110px">Código</th><th>Cuenta</th>'
               + '<th style="width:130px" class="text-end">Debe</th>'
               + '<th style="width:130px" class="text-end">Haber</th></tr></thead>'
               + '<tbody>' + filas + '</tbody>'
               + '<tfoot><tr><th colspan="2" class="text-end">Totales</th>'
               + '<th class="ld-imp">' + formatoNum(c.total_debe) + '</th>'
               + '<th class="ld-imp">' + formatoNum(c.total_haber) + '</th></tr></tfoot></table>');

             $('#ld_modal_ver').modal('show');
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo leer el asiento.')); });
    });

    /* ---------------------------------------------------------------------
       ANULAR = ASIENTO CONTRARIO
       --------------------------------------------------------------------- */
    $(document).on('click', '.ld-anular', function (e) {
        e.preventDefault();
        var id = $(this).data('id');
        var a = ASIENTOS.filter(function (x) { return String(x.codigo_asiento) === String(id); })[0];
        limpiarAviso();

        swal.fire({
            title: 'Anular el asiento N° ' + (a ? a.numero : ''),
            html: '<p class="mb-2">No se borra nada: se crea el <strong>asiento contrario</strong> '
                + 'y los dos quedan a la vista.</p>'
                + '<p class="text-muted small mb-3">Es lo que exige el artículo 77 de la Ley 1034/83. '
                + 'El reverso lleva la fecha de hoy, así cae en un período abierto aunque el '
                + 'original sea de un mes ya declarado.</p>'
                + '<input id="swal_motivo" class="swal2-input" maxlength="200" placeholder="Motivo (opcional)">',
            icon: 'warning',
            showCancelButton: true,
            confirmButtonText: 'Hacer el asiento contrario',
            cancelButtonText: 'Cancelar',
            preConfirm: function () { return $('#swal_motivo').val() || ''; }
        }).then(function (res) {
            if (!res.isConfirmed) { return; }
            $.ajax({ url: URL + "?op=anular", type: "POST", dataType: "json",
                     data: { codigo_asiento: id, fecha: hoyTexto(),
                             motivo: res.value, csrf: $('#ld_csrf').val() } })
             .done(function (r) {
                 if (!r || !r.success) { aviso((r && r.error) || 'No se pudo anular.'); return; }
                 aviso('Se creó el asiento contrario N° ' + r.numero + '.', 'success');
                 cargar();
             })
             .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo anular el asiento.')); });
        });
    });

    /* ---------------------------------------------------------------------
       PUNTO 4: LOS ASIENTOS QUE SE CARGAN SOLOS

       SIEMPRE SE SIMULA PRIMERO. El boton de generar de verdad arranca
       deshabilitado y recien se habilita cuando una simulacion dijo que hay
       algo para generar. Generar asientos por un clic de mas no se deshace
       con un ctrl+Z: hay que revertir uno por uno.
       --------------------------------------------------------------------- */
    function contarPendientes() {
        $.ajax({ url: URL + "?op=pendientes", type: "GET", dataType: "json" })
         .done(function (r) {
             if (!r || !r.success) { return; }
             /* Solo se cuentan los que de verdad se pueden asentar: un
                documento anulado o con un impedimento no es trabajo
                pendiente, y un numero inflado deja de significar nada. */
             var n = (r.pendientes || []).filter(function (p) {
                 return p.anulado === 'NO' && !p.impedimento;
             }).length;
             $('#ld_pend').text(n).toggleClass('d-none', n === 0);
         });
    }

    function badgeResultado(res) {
        var m = { 'GENERADO':      'bg-success',
                  'SE GENERARIA':  'bg-primary-subtle text-primary',
                  'REVERTIDO':     'bg-warning',
                  'SE REVERTIRIA': 'bg-warning-subtle text-warning',
                  'NO SE PUEDE':   'bg-danger-subtle text-danger',
                  'ERROR':         'bg-danger',
                  'SE SALTEA':     'bg-light text-muted' };
        return '<span class="badge ' + (m[res] || 'bg-light text-muted') + '">' + esc(res) + '</span>';
    }

    function correrGeneracion(simular) {
        $('#ld_gen_cuerpo').html('<tr><td colspan="3" class="text-muted">'
            + (simular ? 'Simulando…' : 'Generando…') + '</td></tr>');
        $('#ld_gen_aviso').addClass('d-none').text('');
        $('#ld_gen_hacer').prop('disabled', true);

        $.ajax({ url: URL + "?op=generar", type: "POST", dataType: "json",
                 data: { simular: simular ? '1' : '0',
                         desde: $('#ld_desde').val() || '',
                         hasta: $('#ld_hasta').val() || '',
                         csrf: $('#ld_csrf').val() } })
         .done(function (r) {
             if (!r || !r.success) {
                 aviso((r && r.error) || 'No se pudo.', 'danger', '#ld_gen_aviso');
                 $('#ld_gen_cuerpo').html('<tr><td colspan="3"></td></tr>');
                 return;
             }

             var s = r.resumen || {};
             var hay = parseInt(s.se_generarian, 10) || 0;
             var rev = parseInt(s.revertidos, 10) || 0;
             var mal = parseInt(s.no_se_pueden, 10) || 0;
             var err = parseInt(s.errores, 10) || 0;

             $('#ld_gen_resumen').removeClass('d-none').html(
                 (simular
                   ? '<strong>Simulación.</strong> No se grabó nada. '
                   : '<strong>Hecho.</strong> ')
               + 'Se ' + (simular ? 'generarían' : 'generaron') + ' <strong>'
               + (simular ? hay : (parseInt(s.generados, 10) || 0)) + '</strong> asiento(s)'
               + (rev ? ', se ' + (simular ? 'revertirían' : 'revirtieron') + ' ' + rev : '')
               + (mal ? ' · <span class="text-danger">' + mal + ' no se pueden</span>' : '')
               + (err ? ' · <span class="text-danger">' + err + ' con error</span>' : '')
               + ' · ' + (parseInt(s.salteados, 10) || 0) + ' salteado(s) por estar anulados.');

             var filas = (r.lineas || []).map(function (l) {
                 return '<tr>'
                      + '<td>' + badgeResultado(l.resultado) + '</td>'
                      + '<td class="small">' + esc(l.modulo) + ' #' + esc(l.codigo)
                      +   (l.numero ? '<div class="text-muted">' + esc(l.numero) + '</div>' : '')
                      + '</td>'
                      + '<td class="small">' + esc(l.detalle) + '</td>'
                      + '</tr>';
             });

             $('#ld_gen_cuerpo').html(filas.length ? filas.join('')
                 : '<tr><td colspan="3" class="text-muted">No hay nada pendiente.</td></tr>');

             /* Solo se habilita el boton si la simulacion encontro algo. */
             $('#ld_gen_hacer').prop('disabled', !(simular && (hay > 0 || rev > 0)));

             if (!simular) { cargar(); contarPendientes(); }
         })
         .fail(function (xhr) {
             aviso(errorDe(xhr, 'No se pudo generar.'), 'danger', '#ld_gen_aviso');
             $('#ld_gen_cuerpo').html('<tr><td colspan="3"></td></tr>');
         });
    }

    $(document).on('click', '#ld_generar', function () {
        $('#ld_gen_resumen').addClass('d-none').empty();
        $('#ld_modal_gen').modal('show');
        correrGeneracion(true);
    });

    $(document).on('click', '#ld_gen_simular', function () { correrGeneracion(true); });

    $(document).on('click', '#ld_gen_hacer', function () {
        swal.fire({
            title: '¿Generar de verdad?',
            html: 'Se van a grabar los asientos de la lista.<br>'
                + '<span class="text-muted small">Un asiento no se borra: si alguno sale mal '
                + 'hay que revertirlo uno por uno.</span>',
            icon: 'question',
            showCancelButton: true,
            confirmButtonText: 'Sí, generar',
            cancelButtonText: 'Cancelar'
        }).then(function (res) { if (res.isConfirmed) { correrGeneracion(false); } });
    });

    /* ---------------------------------------------------------------------
       FILTROS
       --------------------------------------------------------------------- */
    var tecleando = null;
    $(document).on('input', '#ld_texto', function () {
        clearTimeout(tecleando);
        tecleando = setTimeout(cargar, 300);
    });
    $(document).on('change', '#ld_desde, #ld_hasta, #ld_tipo, #ld_ver_anulados', cargar);

    $(function () { cargar(); contarPendientes(); });

})(jQuery);
