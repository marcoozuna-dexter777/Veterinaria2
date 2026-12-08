/* ===========================================================================
   PLAN DE CUENTAS

   El arbol viene del servidor YA ORDENADO (por "ruta", no por codigo: en
   texto '1.10' caeria entre '1.1' y '1.2'). Este archivo no reordena nada:
   lo dibuja en el orden en que llega. Si algun dia se ve desordenado, el
   problema esta en la columna "ruta" de la base, no aca.

   LAS REGLAS NO ESTAN ACA. Que una cuenta con subcuentas no pueda ser
   imputable, que el codigo tenga que colgar del padre, que una cuenta con
   asientos no se pueda mover: todo eso lo decide dbo.GuardarCuenta. Lo de
   aca es para avisar rapido y para que la pantalla no ofrezca lo imposible.
   =========================================================================== */
(function ($) {
    "use strict";

    var URL     = "../../controladores/plan_cuentas.php";
    var CUENTAS = [];                 // tal como llegan, en orden
    var CERRADOS = {};                // codigo_cuenta -> true si esta contraido

    /* ---------------------------------------------------------------------
       AVISOS
       --------------------------------------------------------------------- */
    function aviso(texto, clase) {
        $('#pc_aviso').removeClass('d-none alert-danger alert-success alert-warning')
                      .addClass('alert-' + (clase || 'danger'))
                      .text(texto);
    }
    function limpiarAviso() { $('#pc_aviso').addClass('d-none').text(''); }

    function errorDe(xhr, porDefecto) {
        var r = xhr.responseText;
        if (typeof r === 'string') { try { r = JSON.parse(r); } catch (e) { r = null; } }
        if (r && r.error) { return r.error; }
        if (xhr.status === 401) { return "Tu sesión venció. Volvé a entrar."; }
        return porDefecto;
    }

    function esc(s) {
        return $('<div>').text(s === null || s === undefined ? '' : s).html();
    }

    /* ---------------------------------------------------------------------
       LEER
       --------------------------------------------------------------------- */
    function cargar(alTerminar) {
        $.ajax({ url: URL + "?op=listar", type: "GET", dataType: "json" })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo leer el plan.'); return; }
             CUENTAS = r.cuentas || [];
             dibujar();
             llenarPadres();
             if (typeof alTerminar === 'function') { alTerminar(); }
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo leer el plan de cuentas.')); });
    }

    /* Una cuenta esta oculta si CUALQUIER antepasado esta contraido. Se
       resuelve subiendo por codigo_padre y no mirando solo al padre
       directo: contraer "1 ACTIVO" tiene que esconder tambien los nietos. */
    function ocultaPorPadre(fila, porCodigo) {
        var p = fila.codigo_padre;
        while (p) {
            if (CERRADOS[p]) { return true; }
            var padre = porCodigo[p];
            p = padre ? padre.codigo_padre : null;
        }
        return false;
    }

    function dibujar() {
        var texto    = $.trim($('#pc_buscar').val() || '').toLowerCase();
        var verBajas = $('#pc_ver_bajas').is(':checked');
        var porCodigo = {};
        CUENTAS.forEach(function (c) { porCodigo[c.codigo_cuenta] = c; });

        var filas = [], vistas = 0, imputables = 0, bajas = 0;

        CUENTAS.forEach(function (c) {
            var esBaja = !!c.fecha_baja;
            if (esBaja) { bajas++; }
            if (c.imputable === 'SI' && !esBaja) { imputables++; }
            if (esBaja && !verBajas) { return; }

            /* Buscando, la sangria y el contraido no corren: lo que se
               quiere es ver las coincidencias, vengan de donde vengan. */
            if (texto !== '') {
                if ((c.codigo + ' ' + c.nombre).toLowerCase().indexOf(texto) === -1) { return; }
            } else if (ocultaPorPadre(c, porCodigo)) {
                return;
            }

            vistas++;
            var tieneHijas = parseInt(c.hijas, 10) > 0;
            var movs       = parseInt(c.movimientos, 10) || 0;
            var sangria    = texto !== '' ? 0 : (parseInt(c.nivel, 10) - 1) * 18;

            var flecha = '';
            if (tieneHijas && texto === '') {
                flecha = '<a href="#" class="pc-plegar text-muted me-1" data-id="' + c.codigo_cuenta + '">'
                       + (CERRADOS[c.codigo_cuenta] ? '&#9656;' : '&#9662;') + '</a>';
            } else {
                flecha = '<span class="me-1" style="display:inline-block;width:1em"></span>';
            }

            filas.push(
              '<tr class="pc-n' + c.nivel + (esBaja ? ' pc-baja' : '') + '" data-id="' + c.codigo_cuenta + '">'
              + '<td class="pc-cod"><span class="pc-sangria" style="width:' + sangria + 'px"></span>'
              +     flecha + esc(c.codigo) + '</td>'
              + '<td class="pc-nom">' + esc(c.nombre)
              +     (movs > 0 ? ' <span class="badge bg-light text-muted">' + movs + ' asientos</span>' : '')
              +     (esBaja ? ' <span class="badge bg-secondary">de baja</span>' : '')
              + '</td>'
              + '<td>' + (c.imputable === 'SI'
                          ? '<span class="badge bg-success-subtle text-success">imputa</span>'
                          : '<span class="text-muted small">agrupa</span>') + '</td>'
              + '<td class="small text-muted">' + (c.naturaleza === 'D' ? 'Deudora' : 'Acreedora') + '</td>'
              + '<td class="pc-acc">'
              +   '<a href="#" class="pc-editar link-primary small me-2" data-id="' + c.codigo_cuenta + '">Editar</a>'
              +   (esBaja
                   ? '<a href="#" class="pc-reactivar link-success small" data-id="' + c.codigo_cuenta + '">Reactivar</a>'
                   : (parseInt(c.nivel, 10) === 1 ? ''
                      : '<a href="#" class="pc-baja-link link-danger small" data-id="' + c.codigo_cuenta + '">Baja</a>'))
              + '</td>'
              + '</tr>');
        });

        $('#pc_cuerpo').html(filas.length ? filas.join('')
            : '<tr><td colspan="5" class="text-muted">No hay cuentas que coincidan.</td></tr>');

        $('#pc_conteo').html(
            '<strong>' + CUENTAS.length + '</strong> cuentas · '
          + '<strong>' + imputables + '</strong> imputables · '
          + bajas + ' dadas de baja'
          + (texto !== '' ? ' · mostrando ' + vistas : ''));
    }

    /* El combo de padres ofrece SOLO las no imputables y las que no tienen
       asientos: colgarle una subcuenta a una cuenta que ya recibio asientos
       lo rechaza el procedimiento, asi que mejor no ofrecerla. */
    function llenarPadres() {
        var sel = $('#pc_padre');
        var actual = sel.val();
        var html = ['<option value="">— ninguna (es un grupo del 1 al 6) —</option>'];

        CUENTAS.forEach(function (c) {
            if (c.fecha_baja) { return; }
            if (c.imputable === 'SI' && (parseInt(c.movimientos, 10) || 0) > 0) { return; }
            var sangria = Array(parseInt(c.nivel, 10)).join('   ');
            html.push('<option value="' + c.codigo_cuenta + '">'
                      + sangria + esc(c.codigo) + '  ' + esc(c.nombre) + '</option>');
        });

        sel.html(html.join(''));
        if (actual) { sel.val(actual); }
    }

    /* ---------------------------------------------------------------------
       EL FORMULARIO
       --------------------------------------------------------------------- */
    function limpiarForm() {
        $('#pc_codigo_cuenta').val('');
        $('#pc_codigo, #pc_nombre, #pc_desc').val('');
        $('#pc_imputable').val('SI');
        $('#pc_naturaleza').val('D');
        $('#pc_padre').val('');
        $('#pc_titulo_form').text('Nueva cuenta');
        $('#pc_cancelar').addClass('d-none');
        $('#pc_estado').text('');
        $('#pc_codigo').prop('disabled', false);
    }

    $(document).on('click', '#pc_cancelar', function () { limpiarForm(); limpiarAviso(); });

    /* Al elegir el padre se propone el codigo que sigue. Escribir codigos a
       mano es como se llega a huecos, repetidos y cuentas colgadas del padre
       equivocado. No se pisa lo que el usuario ya haya escrito. */
    $(document).on('change', '#pc_padre', function () {
        var padre = $(this).val();
        if (!padre) { return; }
        if ($.trim($('#pc_codigo').val()) !== '' && $('#pc_codigo_cuenta').val() !== '') { return; }

        $.ajax({ url: URL + "?op=siguiente_codigo&codigo_padre=" + encodeURIComponent(padre),
                 type: "GET", dataType: "json" })
         .done(function (r) {
             if (r && r.success && r.codigo) {
                 $('#pc_codigo').val(r.codigo);
                 $('#pc_estado').text('Código propuesto. Se puede cambiar.');
             }
         });

        /* Una cuenta que cuelga de otra casi siempre hereda su naturaleza.
           Es una sugerencia: las regularizadoras van al reves y se cambian
           a mano. */
        var p = CUENTAS.filter(function (c) { return String(c.codigo_cuenta) === String(padre); })[0];
        if (p && $('#pc_codigo_cuenta').val() === '') { $('#pc_naturaleza').val(p.naturaleza); }
    });

    $(document).on('click', '.pc-editar', function (e) {
        e.preventDefault();
        var id = String($(this).data('id'));
        var c = CUENTAS.filter(function (x) { return String(x.codigo_cuenta) === id; })[0];
        if (!c) { return; }

        limpiarAviso();
        $('#pc_codigo_cuenta').val(c.codigo_cuenta);
        $('#pc_codigo').val(c.codigo);
        $('#pc_nombre').val(c.nombre);
        $('#pc_desc').val(c.descripcion || '');
        $('#pc_imputable').val(c.imputable);
        $('#pc_naturaleza').val(c.naturaleza);
        $('#pc_padre').val(c.codigo_padre || '');
        $('#pc_titulo_form').text('Editar ' + c.codigo);
        $('#pc_cancelar').removeClass('d-none');

        /* Con subcuentas o con asientos el codigo no se puede cambiar: lo
           rechaza el procedimiento. Se deshabilita el campo para que no se
           escriba algo que va a ser rechazado al guardar. */
        var trabado = parseInt(c.hijas, 10) > 0 || (parseInt(c.movimientos, 10) || 0) > 0;
        $('#pc_codigo').prop('disabled', trabado);
        $('#pc_estado').text(trabado
            ? (parseInt(c.hijas, 10) > 0
               ? 'Tiene subcuentas: el código no se puede cambiar.'
               : 'Ya tiene asientos: el código no se puede cambiar.')
            : '');

        $('html, body').animate({ scrollTop: $('#pc_titulo_form').offset().top - 90 }, 200);
    });

    $(document).on('click', '#pc_guardar', function () {
        limpiarAviso();

        var datos = {
            codigo_cuenta: $('#pc_codigo_cuenta').val(),
            codigo:        $.trim($('#pc_codigo').val()),
            nombre:        $.trim($('#pc_nombre').val()),
            codigo_padre:  $('#pc_padre').val(),
            imputable:     $('#pc_imputable').val(),
            naturaleza:    $('#pc_naturaleza').val(),
            descripcion:   $.trim($('#pc_desc').val()),
            csrf:          $('#pc_csrf').val()
        };

        if (datos.codigo === '') { aviso('La cuenta necesita un código.'); $('#pc_codigo').focus(); return; }
        if (datos.nombre === '') { aviso('La cuenta necesita un nombre.'); $('#pc_nombre').focus(); return; }

        var boton = $(this);
        boton.prop('disabled', true).text('Guardando…');

        $.ajax({ url: URL + "?op=guardar", type: "POST", dataType: "json", data: datos })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo guardar.'); return; }
             aviso(r.era_alta ? 'Cuenta creada.' : 'Cuenta guardada.', 'success');
             limpiarForm();
             cargar();
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo guardar la cuenta.')); })
         .always(function () { boton.prop('disabled', false).text('Guardar'); });
    });

    /* ---------------------------------------------------------------------
       BAJA Y REACTIVACION
       --------------------------------------------------------------------- */
    function mandar(op, id) {
        $.ajax({ url: URL + "?op=" + op, type: "POST", dataType: "json",
                 data: { codigo_cuenta: id, csrf: $('#pc_csrf').val() } })
         .done(function (r) {
             if (!r || !r.success) { aviso((r && r.error) || 'No se pudo.'); return; }
             aviso(op === 'eliminar' ? 'Cuenta dada de baja.' : 'Cuenta reactivada.', 'success');
             cargar();
         })
         .fail(function (xhr) { aviso(errorDe(xhr, 'No se pudo cambiar la cuenta.')); });
    }

    $(document).on('click', '.pc-baja-link', function (e) {
        e.preventDefault();
        var id = $(this).data('id');
        var c = CUENTAS.filter(function (x) { return String(x.codigo_cuenta) === String(id); })[0];
        limpiarAviso();

        swal.fire({
            title: 'Dar de baja',
            html: 'La cuenta <strong>' + esc(c ? c.codigo + ' ' + c.nombre : '') + '</strong> '
                + 'deja de ofrecerse para asientos nuevos.<br>'
                + '<span class="text-muted small">No se borra: los asientos que ya la usan '
                + 'se siguen pudiendo leer, y se puede reactivar.</span>',
            icon: 'warning',
            showCancelButton: true,
            confirmButtonText: 'Dar de baja',
            cancelButtonText: 'Cancelar'
        }).then(function (res) { if (res.isConfirmed) { mandar('eliminar', id); } });
    });

    $(document).on('click', '.pc-reactivar', function (e) {
        e.preventDefault();
        limpiarAviso();
        mandar('reactivar', $(this).data('id'));
    });

    /* ---------------------------------------------------------------------
       PLEGAR Y BUSCAR
       --------------------------------------------------------------------- */
    $(document).on('click', '.pc-plegar', function (e) {
        e.preventDefault();
        var id = $(this).data('id');
        CERRADOS[id] = !CERRADOS[id];
        dibujar();
    });

    $(document).on('click', '#pc_colapsar', function () {
        var todosCerrados = Object.keys(CERRADOS).some(function (k) { return CERRADOS[k]; });
        CERRADOS = {};
        if (!todosCerrados) {
            /* Contraer deja a la vista solo los seis grupos. */
            CUENTAS.forEach(function (c) {
                if (parseInt(c.hijas, 10) > 0 && parseInt(c.nivel, 10) >= 1) {
                    CERRADOS[c.codigo_cuenta] = true;
                }
            });
        }
        $('#pc_colapsar').text(todosCerrados ? 'Contraer todo' : 'Expandir todo');
        dibujar();
    });

    var tecleando = null;
    $(document).on('input', '#pc_buscar', function () {
        clearTimeout(tecleando);
        tecleando = setTimeout(dibujar, 180);
    });

    $(document).on('change', '#pc_ver_bajas', dibujar);

    /* --------------------------------------------------------------------- */
    $(function () { cargar(); });

})(jQuery);
