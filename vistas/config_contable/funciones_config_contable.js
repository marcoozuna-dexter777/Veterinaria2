/* ===========================================================================
   CORRESPONDENCIAS CONTABLES

   Contra que cuenta se imputa cada cosa. Es lo que hace posible que los
   asientos se carguen solos.

   SE GUARDA AL ELEGIR, sin boton. Son decenas de filas y un boton por fila
   seria una pantalla imposible; un boton unico al final seria peor, porque
   nadie sabe que quedo sin guardar. Cada combo manda lo suyo y la fila dice
   al instante como quedo.

   ELEGIR UNA CUENTA ES CONFIRMARLA. Eso lo decide el procedimiento, no este
   archivo: guardar pone confirmada = 'SI'. Lo unico que queda "sin
   confirmar" es lo que sembro el script de instalacion y nadie miro.
   =========================================================================== */
(function ($) {
    "use strict";

    var URL      = "../../controladores/config_contable.php";
    var SISTEMA  = [];
    var CATALOGO = [];
    var CUENTAS  = [];
    var ESTADO   = {};   // clave/codigo_mapeo -> estado del informe

    var TITULOS = {
        'SISTEMA':       'Cuentas del sistema',
        'TIPO_COBRO':    'Tipos de cobro — con qué te pagan',
        'TIPO_PAGO':     'Tipos de pago — con qué pagás vos',
        'TIPO_PRODUCTO': 'Tipos de producto — venta, costo y stock de cada uno',
        'MOTIVO_AJUSTE': 'Motivos de ajuste — contra qué se imputa cada pérdida'
    };

    function esc(s) {
        return $('<div>').text(s === null || s === undefined ? '' : s).html();
    }

    function aviso(texto, clase) {
        $('#cc_aviso').removeClass('d-none alert-danger alert-success alert-warning')
                      .addClass('alert-' + (clase || 'danger')).text(texto);
    }
    function limpiarAviso() { $('#cc_aviso').addClass('d-none').text(''); }

    function errorDe(xhr, porDefecto) {
        var r = xhr.responseText;
        if (typeof r === 'string') { try { r = JSON.parse(r); } catch (e) { r = null; } }
        if (r && r.error) { return r.error; }
        if (xhr.status === 401) { return "Tu sesión venció. Volvé a entrar."; }
        return porDefecto;
    }

    /* ---------------------------------------------------------------------
       LEER
       --------------------------------------------------------------------- */
    function cargar() {
        $.ajax({ url: URL + "?op=listar", type: "GET", dataType: "json" })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo leer.'); return; }
             SISTEMA  = r.sistema  || [];
             CATALOGO = r.catalogo || [];
             CUENTAS  = r.cuentas  || [];
             dibujar();
             pintarResumen(r.resumen || {});
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudieron leer las correspondencias.')); });
    }

    function pintarResumen(r) {
        var inval = parseInt(r.invalidas, 10) || 0;
        var falta = parseInt(r.faltan, 10) || 0;
        var oblig = parseInt(r.faltan_obliga, 10) || 0;
        var tibia = parseInt(r.sin_confirmar, 10) || 0;
        var ok    = parseInt(r.ok, 10) || 0;

        $('#cc_n_invalidas').text(inval);
        $('#cc_n_faltan').text(falta);
        $('#cc_n_oblig').text(oblig);
        $('#cc_n_tibias').text(tibia);
        $('#cc_n_ok').text(ok);

        var v = $('#cc_veredicto').removeClass('d-none alert-success alert-warning alert-danger');

        if (inval > 0 || oblig > 0) {
            v.addClass('alert-danger').html(
                '<strong>Todavía no se pueden generar asientos.</strong> '
              + (inval > 0 ? 'Hay ' + inval + ' correspondencia(s) apuntando a una cuenta que ya no sirve. ' : '')
              + (oblig > 0 ? 'Faltan ' + oblig + ' imprescindible(s).' : ''));
        } else if (tibia > 0) {
            v.addClass('alert-warning').html(
                '<strong>Falta que alguien las mire.</strong> Hay ' + tibia + ' correspondencia(s) '
              + 'que propuso el script de instalación y nadie confirmó. '
              + 'Una cuenta mal elegida imputa mal en silencio.');
        } else {
            v.addClass('alert-success').html(
                '<strong>Listo.</strong> Todo lo imprescindible está mapeado y confirmado.');
        }
    }

    /* ---------------------------------------------------------------------
       DIBUJAR
       --------------------------------------------------------------------- */
    function estadoDe(fila) {
        if (fila.codigo_cuenta === null || fila.codigo_cuenta === '') { return 'FALTA'; }
        if (fila.cuenta_valida === 'NO') { return 'INVALIDA'; }
        if (fila.confirmada === 'NO') { return 'SIN CONFIRMAR'; }
        return 'OK';
    }

    function comboCuentas(fila) {
        var est = estadoDe(fila);
        var id  = fila.tipo === 'SISTEMA'
                ? 'S|' + fila.clave
                : 'C|' + fila.codigo_mapeo;

        var html = ['<select class="form-select form-select-sm cc-cuenta" data-id="' + esc(id) + '">'];
        html.push('<option value="">— sin elegir —</option>');

        /* El grupo sugerido va primero y aparte. No se ocultan las demas: el
           contador puede tener una razon para salirse del grupo esperado, y
           una pantalla que no deja hacer lo correcto se termina salteando
           por SQL. */
        var sug = fila.grupo_sugerido;
        var dentro = [], fuera = [];
        CUENTAS.forEach(function (c) {
            var o = '<option value="' + c.codigo_cuenta + '"'
                  + (String(c.codigo_cuenta) === String(fila.codigo_cuenta) ? ' selected' : '')
                  + '>' + esc(c.codigo) + '  ' + esc(c.nombre) + '</option>';
            if (sug && String(c.grupo) === String(sug)) { dentro.push(o); } else { fuera.push(o); }
        });

        if (dentro.length) {
            html.push('<optgroup label="Las esperables aquí">' + dentro.join('') + '</optgroup>');
            html.push('<optgroup label="El resto del plan">' + fuera.join('') + '</optgroup>');
        } else {
            html.push(fuera.join(''));
        }

        html.push('</select>');

        if (est === 'INVALIDA') {
            html.push('<div class="small text-danger mt-1">'
                    + 'La cuenta elegida (' + esc(fila.cuenta_codigo) + ') se dio de baja '
                    + 'o dejó de ser imputable. Hay que elegir otra.</div>');
        }
        return html.join('');
    }

    function badge(est) {
        if (est === 'OK')            { return '<span class="badge bg-success-subtle text-success">confirmada</span>'; }
        if (est === 'SIN CONFIRMAR') { return '<span class="badge bg-warning-subtle text-warning">sin confirmar</span>'; }
        if (est === 'INVALIDA')      { return '<span class="badge bg-danger">inválida</span>'; }
        return '<span class="badge bg-danger-subtle text-danger">sin cuenta</span>';
    }

    function claseFila(est) {
        if (est === 'INVALIDA')      { return 'cc-mala'; }
        if (est === 'FALTA')         { return 'cc-sin'; }
        if (est === 'SIN CONFIRMAR') { return 'cc-tibio'; }
        return '';
    }

    function dibujar() {
        var filtro = $('#cc_filtro').val();
        var filas  = [];

        /* Las del sistema y las de catalogo se juntan en una sola lista
           agrupada por origen: para el que la usa es la misma pregunta
           repetida, y separarlas en pestanas obliga a recordar en cual
           estaba lo que falta. */
        var grupos = [{ clave: 'SISTEMA', filas: SISTEMA }];
        ['TIPO_COBRO','TIPO_PAGO','TIPO_PRODUCTO','MOTIVO_AJUSTE'].forEach(function (cat) {
            grupos.push({ clave: cat,
                          filas: CATALOGO.filter(function (f) { return f.catalogo === cat; }) });
        });

        var mostradas = 0;

        grupos.forEach(function (g) {
            if (filtro !== 'TODO' && filtro !== 'PENDIENTES' && filtro !== g.clave) { return; }

            var visibles = g.filas.filter(function (f) {
                if (filtro !== 'PENDIENTES') { return true; }
                return estadoDe(f) !== 'OK';
            });
            if (!visibles.length) { return; }

            filas.push('<tr class="cc-grupo"><td colspan="3">' + esc(TITULOS[g.clave])
                     + ' <span class="text-muted fw-normal">(' + visibles.length + ')</span></td></tr>');

            visibles.forEach(function (f) {
                var est = estadoDe(f);
                mostradas++;

                var etiqueta = f.tipo === 'SISTEMA'
                    ? esc(f.clave).replace(/_/g, ' ')
                    : esc(f.etiqueta) + (f.rol && f.rol !== 'UNICA'
                        ? ' <span class="badge bg-light text-muted">' + esc(f.rol.toLowerCase()) + '</span>'
                        : '');

                filas.push(
                  '<tr class="' + claseFila(est) + '">'
                + '<td><div class="cc-que">' + etiqueta
                +     (f.obligatoria === 'SI'
                        ? ' <span class="text-danger" title="Sin esto no se puede generar el asiento">*</span>' : '')
                +     '</div>'
                +     (f.descripcion ? '<div class="cc-desc">' + esc(f.descripcion) + '</div>' : '')
                + '</td>'
                + '<td>' + comboCuentas(f) + '</td>'
                + '<td class="cc-estado">' + badge(est) + '</td>'
                + '</tr>');
            });
        });

        $('#cc_cuerpo').html(filas.length ? filas.join('')
            : '<tr><td colspan="3" class="text-success">'
            + (filtro === 'PENDIENTES' ? 'No queda nada pendiente.' : 'No hay nada para mostrar.')
            + '</td></tr>');
    }

    /* ---------------------------------------------------------------------
       GUARDAR AL ELEGIR
       --------------------------------------------------------------------- */
    $(document).on('change', '.cc-cuenta', function () {
        limpiarAviso();

        var sel   = $(this);
        var id    = String(sel.data('id'));
        var parte = id.split('|');
        var fila  = sel.closest('tr');

        var datos = { csrf: $('#cc_csrf').val(), codigo_cuenta: sel.val() };
        if (parte[0] === 'S') { datos.tipo = 'SISTEMA';  datos.clave = parte[1]; }
        else                  { datos.tipo = 'CATALOGO'; datos.codigo_mapeo = parte[1]; }

        sel.prop('disabled', true);
        fila.find('.cc-estado').html('<span class="text-muted small">guardando…</span>');

        $.ajax({ url: URL + "?op=guardar", type: "POST", dataType: "json", data: datos })
         .done(function (r) {
             if (!r || !r.success) {
                 aviso((r && r.error) || 'No se pudo guardar.');
                 fila.find('.cc-estado').html(badge('FALTA'));
                 return;
             }

             /* Se actualiza la fila en memoria para no recargar toda la
                pantalla: recargar perderia la posicion del scroll justo
                cuando se esta completando una lista larga. */
             var lista = parte[0] === 'S' ? SISTEMA : CATALOGO;
             lista.forEach(function (f) {
                 var coincide = parte[0] === 'S'
                     ? f.clave === parte[1]
                     : String(f.codigo_mapeo) === parte[1];
                 if (coincide) {
                     f.codigo_cuenta = sel.val() === '' ? null : sel.val();
                     f.confirmada    = sel.val() === '' ? 'NO' : 'SI';
                     f.cuenta_valida = sel.val() === '' ? null : 'SI';
                 }
             });

             var est = sel.val() === '' ? 'FALTA' : 'OK';
             fila.find('.cc-estado').html(badge(est));
             fila.removeClass('cc-mala cc-sin cc-tibio').addClass(claseFila(est));
             pintarResumen(r.resumen || {});
         })
         .fail(function (xhr) {
             aviso(errorDe(xhr, 'No se pudo guardar la correspondencia.'));
             fila.find('.cc-estado').html('<span class="badge bg-danger">no se guardó</span>');
         })
         .always(function () { sel.prop('disabled', false); });
    });

    /* ---------------------------------------------------------------------
       CONFIRMAR TODAS LAS PROPUESTAS DE UNA
       --------------------------------------------------------------------- */
    $(document).on('click', '#cc_confirmar_todo', function () {
        limpiarAviso();
        var tibias = parseInt($('#cc_n_tibias').text(), 10) || 0;
        if (tibias === 0) { aviso('No hay propuestas sin confirmar.', 'success'); return; }

        swal.fire({
            title: 'Confirmar ' + tibias + ' propuesta(s)',
            html: 'Estás diciendo que revisaste esas correspondencias y están bien.<br>'
                + '<span class="text-muted small">Son las que propuso el script de instalación. '
                + 'Una cuenta mal elegida imputa mal en silencio en todos los asientos.</span>',
            icon: 'question',
            showCancelButton: true,
            confirmButtonText: 'Las revisé, confirmar',
            cancelButtonText: 'Cancelar'
        }).then(function (res) {
            if (!res.isConfirmed) { return; }
            $.ajax({ url: URL + "?op=confirmar_todo", type: "POST", dataType: "json",
                     data: { csrf: $('#cc_csrf').val() } })
             .done(function (r) {
                 if (!r || !r.success) { aviso((r && r.error) || 'No se pudo.'); return; }
                 aviso(r.filas + ' correspondencia(s) confirmadas.', 'success');
                 cargar();
             })
             .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo confirmar.')); });
        });
    });

    $(document).on('change', '#cc_filtro', dibujar);

    $(function () { cargar(); });

})(jQuery);
