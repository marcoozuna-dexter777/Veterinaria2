/* =========================================================================
   INTERNACION

   Tres cosas que conviene tener presentes al leer esto:

   1. La internacion se guarda PRIMERO y despues se le cargan controles y
      tratamientos. No es un formulario que se manda entero: un tratamiento
      descuenta stock, y el stock no se puede mover "a la espera" de que
      alguien apriete Guardar.

   2. Un TRATAMIENTO con producto descuenta del deposito en el acto; un
      CONTROL no toca nada. Son dos cosas distintas y la pantalla las
      mantiene separadas.

   3. Las fechas nunca se arman con new Date('2026-09-27'): ese formato se
      interpreta como UTC y en Paraguay devuelve el dia anterior.
   ========================================================================= */
var INT = (function () {
    'use strict';

    var API = '../../controladores/internacion.php';

    var estado = {
        internaciones: [],
        veterinarios: [],
        actual: null,       // la cabecera de la internacion abierta
        controles: [],
        tratamientos: [],
        mascota: null
    };

    /* ---------------------------------------------------------------------
       HERRAMIENTAS
       --------------------------------------------------------------------- */

    function esc(v) {
        if (v === null || v === undefined) { return ''; }
        return String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;')
                        .replace(/>/g, '&gt;').replace(/"/g, '&quot;');
    }

    function num(v) { var n = parseFloat(v); return isNaN(n) ? 0 : n; }

    function fmt(v, dec) {
        var n = num(v);
        dec = dec === undefined ? 2 : dec;
        var p = n.toFixed(dec).split('.');
        p[0] = p[0].replace(/\B(?=(\d{3})+(?!\d))/g, '.');
        return p.length > 1 ? p[0] + ',' + p[1] : p[0];
    }

    function cant(v) {
        var n = num(v);
        return n === Math.floor(n) ? fmt(n, 0) : fmt(n, 2);
    }

    /* Ver la nota 3: se parte el texto, no se construye un Date. */
    function fecha_corta(v) {
        if (!v) { return ''; }
        var p = String(v).substring(0, 10).split('-');
        if (p.length !== 3) { return String(v); }
        return p[2] + '/' + p[1] + '/' + p[0];
    }

    function fecha_hora(v) {
        if (!v) { return ''; }
        var s = String(v);
        var h = s.length >= 16 ? s.substring(11, 16) : '';
        return fecha_corta(s) + (h ? ' ' + h : '');
    }

    /* Para un <input type="datetime-local">: 'aaaa-mm-ddTHH:MM'. */
    function ahora_local() {
        var d = new Date();
        return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' +
               ('0' + d.getDate()).slice(-2) + 'T' +
               ('0' + d.getHours()).slice(-2) + ':' + ('0' + d.getMinutes()).slice(-2);
    }

    function edad_texto(meses) {
        if (meses === null || meses === undefined || meses === '') { return '—'; }
        meses = parseInt(meses, 10);
        if (isNaN(meses)) { return '—'; }
        if (meses < 12) { return meses + (meses === 1 ? ' mes' : ' meses'); }
        var a = Math.floor(meses / 12), m = meses % 12;
        return a + (a === 1 ? ' año' : ' años') + (m > 0 ? ' y ' + m + ' m' : '');
    }

    function sexo_texto(s) {
        if (s === 'M') { return 'macho'; }
        if (s === 'H' || s === 'F') { return 'hembra'; }
        return '—';
    }

    function aviso(texto, clase) {
        var $a = $('#int_aviso');
        if (!texto) { $a.hide(); return; }
        $a.removeClass('alert-danger alert-warning alert-info alert-success')
          .addClass('alert-' + (clase || 'info')).html(texto).show();
    }

    function error(texto) {
        if (window.Swal) { Swal.fire({ icon: 'error', title: 'No se pudo', text: texto }); }
        else { alert(texto); }
    }

    function csrf() { return $('#int_form input[name=csrf]').val(); }

    /* ---------------------------------------------------------------------
       EL TABLERO
       --------------------------------------------------------------------- */

    function listar() {
        $('#i_pie').text('Cargando…');

        $.getJSON(API + '?op=listar', {
            estado: $('#i_estado').val(),
            desde:  $('#i_desde').val(),
            hasta:  $('#i_hasta').val(),
            texto:  $('#i_texto').val()
        }).done(function (r) {
            if (!r || !r.success) { $('#i_pie').text('No se pudo leer el tablero.'); return; }
            estado.internaciones = r.internaciones || [];
            pintar_resumen(r.resumen);
            pintar_tablero();
        }).fail(function () {
            $('#i_pie').text('No se pudo leer el tablero.');
        });
    }

    function pintar_resumen(x) {
        if (!x) { return; }
        $('#k_internados').text(x.internados_ahora || 0);
        $('#k_sincontrol').text(x.sin_control_en_12_horas || 0);
        $('#k_egresos').text(x.egresos_de_hoy || 0);
    }

    /* Se compara contra el reloj del navegador: es un aviso de pantalla, no
       un dato que se guarde. */
    function atrasado(ultimo) {
        if (!ultimo) { return true; }
        var s = String(ultimo);
        var d = new Date(
            parseInt(s.substring(0, 4), 10),
            parseInt(s.substring(5, 7), 10) - 1,
            parseInt(s.substring(8, 10), 10),
            parseInt(s.substring(11, 13) || '0', 10),
            parseInt(s.substring(14, 16) || '0', 10)
        );
        return (new Date() - d) > 12 * 3600 * 1000;
    }

    function pintar_tablero() {
        var $b = $('#tabla_int tbody').empty();

        if (estado.internaciones.length === 0) {
            $b.append('<tr><td colspan="12" class="text-center text-muted py-4">' +
                      'No hay internaciones con ese filtro.</td></tr>');
            $('#i_pie').text('0 internaciones.');
            return;
        }

        estado.internaciones.forEach(function (i) {
            var internado = i.estado === 'INTERNADO';
            var atr = internado && atrasado(i.ultimo_control);

            var ult = i.ultimo_control
                ? fecha_hora(i.ultimo_control)
                : '<span class="text-muted">nunca</span>';

            /* La palabra, no solo el color. */
            if (atr) { ult += ' <span class="txt-atrasado">ATRASADO</span>'; }

            $b.append(
                '<tr class="' + (atr ? 'fila-atrasado' : '') + '">' +
                '<td><b>' + esc(i.numero_internacion) + '</b></td>' +
                '<td>' + esc(i.nommasc) +
                  (i.nombre_especie ? ' <span class="text-muted">(' + esc(i.nombre_especie) + ')</span>' : '') + '</td>' +
                '<td>' + esc(i.nomclie || '—') +
                  (i.telclie ? '<br><small class="text-muted">' + esc(i.telclie) + '</small>' : '') + '</td>' +
                '<td>' + esc(i.jaula || '—') + '</td>' +
                '<td>' + fecha_hora(i.fecha_ingreso) + '</td>' +
                '<td class="text-end">' + esc(i.dias) + '</td>' +
                '<td>' + esc(i.veterinario || '—') + '</td>' +
                '<td>' + esc(i.motivo || '—') + '</td>' +
                '<td class="text-end">' + esc(i.controles) + '</td>' +
                '<td>' + ult + '</td>' +
                '<td>' + esc(i.estado) +
                  (!internado && i.fecha_egreso
                     ? '<br><small class="text-muted">' + fecha_hora(i.fecha_egreso) + '</small>' : '') + '</td>' +
                '<td class="text-end">' +
                  '<button type="button" class="btn btn-sm btn-soft-primary int-abrir" ' +
                          'data-numero="' + esc(i.numero_internacion) + '" title="Abrir">' +
                    '<i class="ri-eye-line"></i></button>' +
                '</td></tr>'
            );
        });

        $('#i_pie').text(estado.internaciones.length +
            (estado.internaciones.length === 1 ? ' internación.' : ' internaciones.'));
    }

    /* ---------------------------------------------------------------------
       INTERNAR
       --------------------------------------------------------------------- */

    function nueva() {
        estado.actual = null;
        estado.controles = [];
        estado.tratamientos = [];
        estado.mascota = null;

        $('#int_titulo').text('Internar');
        $('#int_codigo').val('');
        $('#int_numero').val('');
        $('#int_estado_actual').val('');
        $('#int_codmasc').val('');
        $('#int_masc_buscar').val('').prop('disabled', false);
        $('#int_masc_resultados').empty();
        $('#int_ingreso').val(ahora_local());
        $('#int_jaula').val('');
        $('#int_peso').val('');
        $('#int_vet').val('');
        $('#int_motivo').val('');
        $('#int_diagnostico').val('');
        $('#int_observacion').val('');
        $('#int_ficha').hide().empty();

        $('#int_bloque_guardada').hide();
        $('#int_btn_guardar').show().text('Internar');
        $('#int_btn_alta').hide();
        $('#int_btn_anular').hide();
        aviso('');

        $('#modalint').modal('show');
    }

    function abrir(numero) {
        $.getJSON(API + '?op=ver', { numero: numero }).done(function (r) {
            if (!r || !r.success) { error((r && r.error) || 'No se pudo abrir.'); return; }

            estado.actual = r.cabecera;
            estado.controles = r.controles || [];
            estado.tratamientos = r.tratamientos || [];

            var c = r.cabecera;
            var internado = c.estado === 'INTERNADO';

            $('#int_titulo').text('Internación ' + c.numero_internacion + ' — ' + c.nommasc);
            $('#int_codigo').val(c.codigo_internacion);
            $('#int_numero').val(c.numero_internacion);
            $('#int_estado_actual').val(c.estado);

            $('#int_codmasc').val(c.codmasc);
            /* La mascota no se cambia en una internacion ya abierta: seria
               otra internacion. */
            $('#int_masc_buscar').val(c.nommasc + ' — ' + (c.nomclie || '')).prop('disabled', true);
            $('#int_ingreso').val(String(c.fecha_ingreso || '').substring(0, 16).replace(' ', 'T'));
            $('#int_jaula').val(c.jaula || '');
            $('#int_peso').val(c.peso_ingreso || '');
            $('#int_vet').val(c.codigo_veterinario || '');
            $('#int_motivo').val(c.motivo || '');
            $('#int_diagnostico').val(c.diagnostico || '');
            $('#int_observacion').val(c.observacion || '');

            estado.mascota = {
                nommasc: c.nommasc, nombre_especie: c.nombre_especie, nombre_raza: c.nombre_raza,
                sexo: c.sexo, color: c.color, microchip: c.microchip, edad_meses: null,
                nomclie: c.nomclie, documento: c.documento, telclie: c.telclie,
                peso_actual: c.peso_ingreso
            };
            pintar_ficha();

            $('#int_bloque_guardada').show();
            $('#int_bloque_alta').toggle(internado);
            $('#int_btn_guardar').toggle(internado).text('Guardar los cambios');
            $('#int_btn_alta').toggle(internado);
            $('#int_btn_anular').toggle(parseInt(c.anulada, 10) !== 1);

            $('#ev_fecha').val(ahora_local());
            $('#tr_fecha').val(ahora_local());
            $('#al_fecha').val(ahora_local());

            /* Con el alta dada, la internacion queda de lectura: agregar un
               tratamiento despues del egreso no significaria nada. */
            $('#int_bloque_guardada input, #int_bloque_guardada select, #int_bloque_guardada button')
                .prop('disabled', !internado);

            /* El habilitar en bloque de arriba tambien prendio el buscador de
               productos, que solo tiene sentido con un deposito elegido: se
               vuelve a aplicar su propia regla. */
            $('#tr_almacen').val('').trigger('change');

            if (!internado) {
                aviso('Esta internación ya egresó (' + esc(c.estado) + '): queda solo para consulta.', 'info');
            } else {
                aviso('');
            }

            pintar_controles();
            pintar_tratamientos();

            $('#modalint').modal('show');
        }).fail(function () { error('No se pudo abrir la internación.'); });
    }

    function pintar_ficha() {
        var m = estado.mascota;
        if (!m) { $('#int_ficha').hide(); return; }

        $('#int_ficha').html(
            '<div class="dato"><small>Mascota</small><b>' + esc(m.nommasc) + '</b></div>' +
            '<div class="dato"><small>Especie y raza</small>' + esc(m.nombre_especie || '—') +
              (m.nombre_raza ? ' · ' + esc(m.nombre_raza) : '') + '</div>' +
            '<div class="dato"><small>Sexo</small>' + sexo_texto(m.sexo) + '</div>' +
            (m.edad_meses !== null && m.edad_meses !== undefined
               ? '<div class="dato"><small>Edad</small>' + edad_texto(m.edad_meses) + '</div>' : '') +
            '<div class="dato"><small>Peso</small>' + (m.peso_actual ? m.peso_actual + ' kg' : '—') + '</div>' +
            '<div class="dato"><small>Microchip</small>' + esc(m.microchip || '—') + '</div>' +
            '<div class="dato"><small>Dueño</small>' + esc(m.nomclie || '—') + '</div>' +
            '<div class="dato"><small>Teléfono</small>' + esc(m.telclie || '—') + '</div>'
        ).show();
    }

    var timerMasc = null;

    function buscar_mascotas() {
        var q = $('#int_masc_buscar').val();
        if (!q || q.length < 2) { $('#int_masc_resultados').empty(); return; }

        $.getJSON(API + '?op=buscar_mascotas', { q: q }).done(function (r) {
            var $c = $('#int_masc_resultados').empty();
            if (!r || !r.success || !r.mascotas || r.mascotas.length === 0) {
                $c.append('<div class="list-group-item text-muted">Nada con ese texto.</div>');
                return;
            }
            r.mascotas.forEach(function (m) {
                $('<button type="button" class="list-group-item list-group-item-action"></button>')
                    .html('<b>' + esc(m.nommasc) + '</b> ' +
                          '<span class="text-muted">' + esc(m.nombre_especie || '') + '</span><br>' +
                          '<small>' + esc(m.nomclie || 'sin dueño cargado') +
                          (m.telclie ? ' · ' + esc(m.telclie) : '') + '</small>')
                    .on('click', function () {
                        estado.mascota = m;
                        $('#int_codmasc').val(m.codmasc);
                        $('#int_masc_buscar').val(m.nommasc + ' — ' + (m.nomclie || ''));
                        $('#int_masc_resultados').empty();
                        if (m.peso_actual && !$('#int_peso').val()) { $('#int_peso').val(m.peso_actual); }
                        pintar_ficha();
                    })
                    .appendTo($c);
            });
        });
    }

    function guardar() {
        var ci = $('#int_codigo').val();

        if (!ci && !$('#int_codmasc').val()) { aviso('Elegí la mascota.', 'danger'); return; }

        var $btn = $('#int_btn_guardar').prop('disabled', true).text('Guardando…');

        $.post(API + '?op=guardar', {
            csrf: csrf(),
            codigo_internacion: ci,
            codmasc: $('#int_codmasc').val(),
            fecha_ingreso: $('#int_ingreso').val(),
            codigo_veterinario: $('#int_vet').val(),
            jaula: $('#int_jaula').val(),
            motivo: $('#int_motivo').val(),
            diagnostico: $('#int_diagnostico').val(),
            peso_ingreso: $('#int_peso').val(),
            observacion: $('#int_observacion').val()
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) { aviso((r && r.error) || 'No se pudo guardar.', 'danger'); return; }
            listar();
            /* Se reabre por numero: asi la pantalla queda mostrando lo que
               de verdad quedo guardado, no lo que se habia escrito. */
            abrir(r.internacion.numero_internacion);
        })
        .fail(function (x) {
            var m = 'No se pudo guardar.';
            try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
            aviso(m, 'danger');
        })
        .always(function () {
            $btn.prop('disabled', false).text($('#int_codigo').val() ? 'Guardar los cambios' : 'Internar');
        });
    }

    /* ---------------------------------------------------------------------
       LOS CONTROLES
       --------------------------------------------------------------------- */

    function pintar_controles() {
        var $b = $('#tabla_int_ev tbody').empty();

        if (estado.controles.length === 0) {
            $b.append('<tr><td colspan="10" class="text-center text-muted py-3">Todavía no hay controles.</td></tr>');
            $('#int_pie_ev').text('Sin controles.');
            return;
        }

        estado.controles.forEach(function (e) {
            /* Un control anulado se muestra TACHADO, no se esconde: la linea
               quedo en la base y quien lee la internacion tiene que poder
               ver que se habia cargado y se dio de baja. */
            var anulado = parseInt(e.anulado, 10) === 1;

            $b.append('<tr class="' + (anulado ? 'fila-anulada' : '') + '">' +
                '<td>' + fecha_hora(e.fecha_hora) +
                  (anulado ? '<span class="nota-baja">ANULADO el ' + fecha_hora(e.fecha_baja) +
                             (e.anulo ? ' por ' + esc(e.anulo) : '') + '</span>' : '') + '</td>' +
                '<td class="text-end">' + (e.temperatura ? fmt(e.temperatura, 1) + ' °C' : '—') + '</td>' +
                '<td class="text-end">' + (e.peso ? fmt(e.peso, 3) + ' kg' : '—') + '</td>' +
                '<td class="text-end">' + esc(e.frecuencia_cardiaca || '—') + '</td>' +
                '<td class="text-end">' + esc(e.frecuencia_respiratoria || '—') + '</td>' +
                '<td>' + esc(e.come || '—') + '</td>' +
                '<td>' + esc(e.animo || '—') + '</td>' +
                '<td>' + esc(e.notas || '—') + '</td>' +
                '<td>' + esc(e.veterinario || e.cargo || '—') + '</td>' +
                '<td class="text-center">' + (anulado ? '' :
                    '<button type="button" class="btn btn-sm btn-soft-danger ev-quitar" ' +
                    'data-codigo="' + esc(e.codigo_evolucion) + '"><i class="ri-delete-bin-line"></i></button>') +
                '</td>' +
                '</tr>');
        });

        /* El pie cuenta los que valen, y aparte los anulados: si dijera solo
           el total, un control dado de baja inflaria la cuenta. */
        var evVivos = estado.controles.filter(function (e) { return parseInt(e.anulado, 10) !== 1; }).length;
        var evBajas = estado.controles.length - evVivos;
        $('#int_pie_ev').text(evVivos + (evVivos === 1 ? ' control' : ' controles') +
            (evBajas > 0 ? ', y ' + evBajas + ' anulado(s) a la vista.' : '.'));
    }

    function agregar_control() {
        var ci = $('#int_codigo').val();
        if (!ci) { return; }

        var $btn = $('#ev_agregar').prop('disabled', true).text('Guardando…');

        $.post(API + '?op=guardar_control', {
            csrf: csrf(),
            codigo_internacion: ci,
            fecha_hora: $('#ev_fecha').val(),
            temperatura: $('#ev_temp').val(),
            peso: $('#ev_peso').val(),
            frecuencia_cardiaca: $('#ev_fc').val(),
            frecuencia_respiratoria: $('#ev_fr').val(),
            come: $('#ev_come').val(),
            animo: $('#ev_animo').val(),
            notas: $('#ev_notas').val(),
            codigo_veterinario: $('#int_vet').val()
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) { error((r && r.error) || 'No se pudo guardar el control.'); return; }

            $('#ev_temp, #ev_peso, #ev_fc, #ev_fr, #ev_notas').val('');
            $('#ev_come, #ev_animo').val('');
            $('#ev_fecha').val(ahora_local());

            recargar();
        })
        .fail(function (x) {
            var m = 'No se pudo guardar el control.';
            try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
            error(m);
        })
        .always(function () { $btn.prop('disabled', false).text('Guardar el control'); });
    }

    function quitar_control(codigo) {
        $.post(API + '?op=anular_control', { csrf: csrf(), codigo_evolucion: codigo }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) { error((r && r.error) || 'No se pudo quitar.'); return; }
            recargar();
        })
        .fail(function () { error('No se pudo quitar el control.'); });
    }

    /* ---------------------------------------------------------------------
       LOS TRATAMIENTOS  -  descuentan stock
       --------------------------------------------------------------------- */

    function pintar_tratamientos() {
        var $b = $('#tabla_int_tr tbody').empty();

        if (estado.tratamientos.length === 0) {
            $b.append('<tr><td colspan="10" class="text-center text-muted py-3">Todavía no hay tratamientos.</td></tr>');
            $('#int_pie_tr').text('Sin tratamientos.');
            return;
        }

        estado.tratamientos.forEach(function (t) {
            /* Igual que los controles: un tratamiento anulado se muestra
               tachado. Aca importa todavia mas, porque pudo haber movido
               stock: el renglon es la explicacion de las dos lineas del
               kardex, la salida y la vuelta. */
            var anulado = parseInt(t.anulado, 10) === 1;

            $b.append('<tr class="' + (anulado ? 'fila-anulada' : '') + '">' +
                '<td>' + fecha_hora(t.fecha_hora) +
                  (anulado ? '<span class="nota-baja">ANULADO el ' + fecha_hora(t.fecha_baja) +
                             (t.anulo ? ' por ' + esc(t.anulo) : '') +
                             (t.codigo_producto ? '<br>la mercadería volvió al depósito' : '') +
                             '</span>' : '') + '</td>' +
                '<td><b>' + esc(t.descripcion) + '</b>' +
                  (t.observacion ? '<br><small class="text-muted">' + esc(t.observacion) + '</small>' : '') + '</td>' +
                '<td>' + esc(t.producto || '—') +
                  (t.deposito ? '<br><small class="text-muted">' + esc(t.deposito) + '</small>' : '') + '</td>' +
                '<td class="text-end">' + (t.cantidad ? cant(t.cantidad) : '—') + '</td>' +
                '<td>' + esc(t.dosis || '—') + '</td>' +
                '<td>' + esc(t.via || '—') + '</td>' +
                /* La palabra, no el color: dice si movio stock o no. */
                '<td><small>' + esc(t.afecto_stock) + '</small></td>' +
                '<td>' + (parseInt(t.facturable, 10) === 1 ? 'Sí' : 'No') + '</td>' +
                '<td>' + esc(t.veterinario || '—') + '</td>' +
                '<td class="text-center">' + (anulado ? '' :
                    '<button type="button" class="btn btn-sm btn-soft-danger tr-quitar" ' +
                    'data-codigo="' + esc(t.codigo_tratamiento) + '"><i class="ri-delete-bin-line"></i></button>') +
                '</td>' +
                '</tr>');
        });

        var vivos = estado.tratamientos.filter(function (t) { return parseInt(t.anulado, 10) !== 1; });
        var bajas = estado.tratamientos.length - vivos.length;
        var conStock = vivos.filter(function (t) { return t.codigo_producto; }).length;
        $('#int_pie_tr').text(vivos.length +
            (vivos.length === 1 ? ' tratamiento' : ' tratamientos') +
            (conStock > 0 ? ', ' + conStock + ' con salida de depósito' : '') +
            (bajas > 0 ? ', y ' + bajas + ' anulado(s) a la vista.' : '.'));
    }

    var timerProd = null;

    function buscar_productos() {
        var q = $('#tr_prod_buscar').val();
        if (!q || q.length < 2) { $('#int_prod_resultados').empty(); return; }

        $.getJSON(API + '?op=buscar_productos', {
            q: q, codigo_almacen: $('#tr_almacen').val()
        }).done(function (r) {
            var $c = $('#int_prod_resultados').empty();
            if (!r || !r.success || !r.productos || r.productos.length === 0) {
                $c.append('<div class="list-group-item text-muted">Nada con ese texto.</div>');
                return;
            }
            r.productos.forEach(function (p) {
                var hay = num(p.hay);
                $('<button type="button" class="list-group-item list-group-item-action"></button>')
                    .html('<b>' + esc(p.nombre) + '</b><br><small>' +
                          'hay ' + cant(hay) + ' ' + esc(p.nombre_unidad || '') +
                          (hay <= 0 ? ' — <b>SIN STOCK</b>' : '') + '</small>')
                    .on('click', function () {
                        $('#tr_codigo_producto').val(p.codigo_producto);
                        $('#tr_prod_buscar').val(p.nombre);
                        $('#int_prod_resultados').empty();
                        $('#tr_pista_stock').text('Hay ' + cant(hay) + ' ' + (p.nombre_unidad || '') +
                            ' en el depósito elegido.' + (hay <= 0 ? ' No va a poder salir.' : ''));
                        $('#tr_cantidad').focus();
                    })
                    .appendTo($c);
            });
        });
    }

    function agregar_tratamiento() {
        var ci = $('#int_codigo').val();
        if (!ci) { return; }

        var desc = $.trim($('#tr_descripcion').val() || '');
        if (desc === '') { error('Escribí qué se le hizo.'); return; }

        var cp = $('#tr_codigo_producto').val();
        var alm = $('#tr_almacen').val();

        /* Si eligio producto pero no cantidad, el SP lo rechaza. Avisarlo acá
           evita el viaje al servidor y el mensaje generico. */
        if (cp && !$.trim($('#tr_cantidad').val() || '')) {
            error('Poné la cantidad que se usó.');
            return;
        }
        if (cp && !alm) { error('Elegí el depósito de donde sale.'); return; }

        var $btn = $('#tr_agregar').prop('disabled', true).text('…');

        $.post(API + '?op=guardar_tratamiento', {
            csrf: csrf(),
            codigo_internacion: ci,
            descripcion: desc,
            fecha_hora: $('#tr_fecha').val(),
            codigo_producto: cp,
            codigo_almacen: alm,
            cantidad: $('#tr_cantidad').val(),
            dosis: $('#tr_dosis').val(),
            via: $('#tr_via').val(),
            facturable: $('#tr_facturable').is(':checked') ? '1' : '0',
            codigo_veterinario: $('#tr_vet').val()
        }, null, 'json')
        .done(function (r) {
            if (!r || !r.success) { error((r && r.error) || 'No se pudo guardar el tratamiento.'); return; }

            $('#tr_descripcion, #tr_dosis, #tr_cantidad, #tr_prod_buscar').val('');
            $('#tr_codigo_producto').val('');
            $('#tr_via').val('');
            $('#tr_pista_stock').text('');
            $('#tr_fecha').val(ahora_local());

            recargar();
        })
        .fail(function (x) {
            var m = 'No se pudo guardar el tratamiento.';
            try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
            error(m);
        })
        .always(function () { $btn.prop('disabled', false).text('Guardar'); });
    }

    function quitar_tratamiento(codigo) {
        function hacer() {
            $.post(API + '?op=anular_tratamiento', { csrf: csrf(), codigo_tratamiento: codigo },
                   null, 'json')
            .done(function (r) {
                if (!r || !r.success) { error((r && r.error) || 'No se pudo quitar.'); return; }
                recargar();
            })
            .fail(function () { error('No se pudo quitar el tratamiento.'); });
        }

        if (window.Swal) {
            Swal.fire({
                title: 'Quitar el tratamiento?',
                text: 'Si había descontado stock, la mercadería vuelve al depósito. La línea queda anulada, no se borra.',
                icon: 'warning',
                showCancelButton: true,
                confirmButtonText: 'Quitar',
                cancelButtonText: 'No'
            }).then(function (res) { if (res.isConfirmed) { hacer(); } });
        } else if (confirm('Quitar el tratamiento?')) {
            hacer();
        }
    }

    /* ---------------------------------------------------------------------
       EL ALTA Y LA ANULACION
       --------------------------------------------------------------------- */

    function dar_alta() {
        var ci = $('#int_codigo').val();
        if (!ci) { return; }

        var estadoSalida = $('#al_estado').val();

        function hacer() {
            var $btn = $('#int_btn_alta').prop('disabled', true).text('…');

            $.post(API + '?op=alta', {
                csrf: csrf(),
                codigo_internacion: ci,
                estado: estadoSalida,
                fecha_egreso: $('#al_fecha').val(),
                peso_egreso: $('#al_peso').val(),
                indicaciones_alta: $('#al_indicaciones').val()
            }, null, 'json')
            .done(function (r) {
                if (!r || !r.success) { error((r && r.error) || 'No se pudo dar el alta.'); return; }
                $('#modalint').modal('hide');
                listar();
            })
            .fail(function (x) {
                var m = 'No se pudo dar el alta.';
                try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
                error(m);
            })
            .always(function () { $btn.prop('disabled', false).text('Dar el alta'); });
        }

        var texto = estadoSalida === 'FALLECIDO'
            ? 'La ficha de la mascota va a quedar marcada como fallecida y deja de aparecer en los avisos de vacunas.'
            : 'Después del egreso no se le pueden agregar controles ni tratamientos.';

        if (window.Swal) {
            Swal.fire({
                title: 'Cerrar la internación?',
                text: texto,
                icon: 'question',
                showCancelButton: true,
                confirmButtonText: 'Sí, cerrar',
                cancelButtonText: 'No'
            }).then(function (res) { if (res.isConfirmed) { hacer(); } });
        } else if (confirm('Cerrar la internación?')) {
            hacer();
        }
    }

    function anular() {
        var ci = $('#int_codigo').val();
        if (!ci) { return; }

        function hacer(motivo) {
            $.post(API + '?op=anular', { csrf: csrf(), codigo_internacion: ci, motivo: motivo },
                   null, 'json')
            .done(function (r) {
                if (!r || !r.success) { error((r && r.error) || 'No se pudo anular.'); return; }
                $('#modalint').modal('hide');
                listar();

                /* Si la internacion habia marcado la ficha como fallecida, la
                   anulacion la desmarca, y eso hay que DECIRLO: es un cambio
                   en la ficha de la mascota, no en la internacion que se
                   estaba anulando, y vuelve a ponerla en los avisos de
                   vacunas. Nadie lo iria a mirar por su cuenta. */
                if (parseInt(r.desmarcada, 10) === 1 && window.Swal) {
                    Swal.fire({
                        title: 'Internación anulada',
                        text: 'La mascota también quedó desmarcada como fallecida, ' +
                              'así que vuelve a aparecer en los avisos de vacunas.',
                        icon: 'success'
                    });
                }
            })
            .fail(function (x) {
                var m = 'No se pudo anular.';
                try { m = JSON.parse(x.responseText).error || m; } catch (e) {}
                error(m);
            });
        }

        /* Si esta internacion habia egresado como fallecido, anularla toca la
           ficha de la mascota. Se avisa ANTES, no despues. */
        var eraFallecido = $('#int_estado_actual').val() === 'FALLECIDO';

        if (window.Swal) {
            Swal.fire({
                title: 'Anular la internación?',
                html: 'Si hay tratamientos que descontaron stock hay que quitarlos primero: ' +
                      'cada salida tiene que volver por su propio camino.' +
                      (eraFallecido
                        ? '<br><br>Esta internación había egresado como <b>fallecido</b>: al anularla, ' +
                          'la mascota queda desmarcada y vuelve a aparecer en los avisos de vacunas.'
                        : ''),
                input: 'text',
                inputPlaceholder: 'Por qué se anula (opcional)',
                icon: 'warning',
                showCancelButton: true,
                confirmButtonText: 'Anular',
                cancelButtonText: 'No'
            }).then(function (res) { if (res.isConfirmed) { hacer(res.value || ''); } });
        } else if (confirm('Anular la internación?')) {
            hacer('');
        }
    }

    function recargar() {
        var n = $('#int_numero').val();
        listar();
        if (n) { abrir(n); }
    }

    /* ---------------------------------------------------------------------
       ARRANQUE
       --------------------------------------------------------------------- */

    function init() {
        $.getJSON(API + '?op=veterinarios').done(function (r) {
            if (!r || !r.success) { return; }
            estado.veterinarios = r.veterinarios || [];
            var html = '<option value="">—</option>';
            estado.veterinarios.forEach(function (v) {
                html += '<option value="' + esc(v.codusu) + '">' + esc(v.nomusu) + '</option>';
            });
            $('#int_vet').html(html);
            $('#tr_vet').html(html);
        });

        $('#i_ver').on('click', listar);
        $('#i_nuevo').on('click', nueva);
        $('#i_estado, #i_desde, #i_hasta').on('change', listar);
        $('#i_texto').on('keyup', function (e) { if (e.which === 13) { listar(); } });

        $('#tabla_int').on('click', '.int-abrir', function () { abrir($(this).data('numero')); });

        $('#int_masc_buscar').on('keyup', function () {
            clearTimeout(timerMasc);
            timerMasc = setTimeout(buscar_mascotas, 250);
        });

        $('#int_btn_guardar').on('click', guardar);
        $('#int_btn_alta').on('click', dar_alta);
        $('#int_btn_anular').on('click', anular);

        $('#ev_agregar').on('click', agregar_control);
        $('#tabla_int_ev').on('click', '.ev-quitar', function () { quitar_control($(this).data('codigo')); });

        /* Sin deposito no hay producto que buscar: el campo se habilita
           cuando hay de donde sacar. */
        $('#tr_almacen').on('change', function () {
            var hay = $(this).val() !== '';
            $('#tr_prod_buscar').prop('disabled', !hay)
                .attr('placeholder', hay ? 'Jeringa, ampolla, suero…' : 'Elegí primero el depósito…');
            if (!hay) {
                $('#tr_prod_buscar').val('');
                $('#tr_codigo_producto').val('');
                $('#tr_cantidad').val('');
                $('#tr_pista_stock').text('');
            }
        });

        $('#tr_prod_buscar').on('keyup', function () {
            clearTimeout(timerProd);
            timerProd = setTimeout(buscar_productos, 250);
        });

        $('#tr_agregar').on('click', agregar_tratamiento);
        $('#tabla_int_tr').on('click', '.tr-quitar', function () { quitar_tratamiento($(this).data('codigo')); });

        listar();
    }

    return { init: init, listar: listar };
})();

$(document).ready(function () { INT.init(); });
