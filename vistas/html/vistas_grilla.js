/* =========================================================================
   VISTAS GUARDADAS DE FILTROS  -  lo que se ve y lo que se toca

   Un solo archivo para las 50 pantallas con grilla. Lo carga js.php al
   final del body, asi que cuando corre ya existen jQuery, Bootstrap y la
   grilla.

   DOS COSAS HACE ESTE ARCHIVO
   ---------------------------
   1. Al entrar a una pantalla, le pide al servidor que aplique la vista
      predeterminada del usuario, si tiene una.
   2. Agrega "Mis vistas" al menu Opciones, con su ventanita.

   DE DONDE SALE EL NOMBRE DE LA PANTALLA
   --------------------------------------
   Del atributo name de la grilla: <table id='tabla_datos' name='EMPLEADOS'>.
   Lo escribe el index.php de cada pantalla y ya estaba ahi; no hubo que
   tocar ninguna. Si una pantalla no tiene grilla, no hay name y todo esto
   se saltea solo.
   ========================================================================= */

var URL_VISTAS = '../../controladores/vistas_grilla.php';

/* El nombre de la tabla de esta pantalla, o '' si no hay grilla. */
function vgTabla() {
    var $t = $('#tabla_datos');
    return $t.length ? ($t.attr('name') || '') : '';
}

/* El token CSRF.

   Primero el de header.php, que esta en las 51 pantallas. El fallback
   recorre cualquier otro input llamado csrf porque cada modulo tiene el
   suyo en su propio formulario, y asi esto sigue andando aunque alguna
   pantalla no pase por header.php. */
function vgCsrf() {
    var v = $('#csrf_global').val();
    if (v) { return v; }
    var $otro = $('input[name="csrf"]').filter(function () { return !!this.value; }).first();
    return $otro.length ? $otro.val() : '';
}

function vgPost(op, datos) {
    datos = datos || {};
    datos.csrf  = vgCsrf();
    datos.tabla = vgTabla();
    return $.ajax({ url: URL_VISTAS + '?op=' + op, type: 'POST',
                    dataType: 'json', data: datos });
}

function vgEscapar(t) {
    return $('<div>').text(t === null || t === undefined ? '' : t).html();
}


/* =========================================================================
   1. APLICAR LA PREDETERMINADA AL ENTRAR

   Corre una vez por carga de pagina. Si el usuario no tiene vista
   predeterminada en esta pantalla, el servidor contesta cambio = 0 y no
   pasa nada mas: por eso esto no le cambia el comportamiento a nadie que
   no haya guardado una vista.

   La grilla se recarga SOLO si algo cambio de verdad. Normalmente no
   cambia -los filtros ya son los de la vista, porque se aplico la vez
   anterior-, asi que no hay una segunda consulta en cada carga. Se nota
   nada mas la primera vez despues de haber tocado un filtro sin guardarlo,
   que es justo cuando tiene que notarse.
   ========================================================================= */
$(document).ready(function () {
    if (!vgTabla()) { return; }

    vgPost('aplicar_predeterminada')
        .done(function (r) {
            if (!r || r.success !== true || !r.hay_vista) { return; }
            vgFiltrarLaGrilla(r.filtro);
        });
        /* Sin .fail: que falle esto no puede impedirle a nadie usar la
           pantalla. En el peor caso ve el listado sin filtrar. */
});

/* -------------------------------------------------------------------------
   PEDIRLE A LA GRILLA QUE SE FILTRE

   Lo importante: NO alcanza con restaurar las filas guardadas. La grilla
   carga por el listado normal, que no mira los filtros del usuario -esta
   dicho en Filtro.js: "en null la tabla se comporta como el listado
   normal"-. Asi que la grilla arranca sin filtrar SIEMPRE, y hay que
   volver a filtrarla en CADA carga, haya cambiado algo o no.

   Por eso se mira hay_vista y no cambio. 'cambio' dice si hubo que tocar lo
   guardado, que es otra cosa: la segunda vez que entras es 0 y la grilla
   igual necesita filtrarse.

   Se reintenta un momento despues si la tabla todavia no esta armada: este
   ready y el de la pantalla compiten, y cual gana depende del orden en que
   js.php y el script del modulo terminen de cargar.
   ------------------------------------------------------------------------- */
function vgFiltrarLaGrilla(filtro, intento) {
    if (!filtro || !filtro.nombretabla) { return; }
    intento = intento || 0;

    var listo = typeof window.filtroAplicarGuardado === 'function'
             && $.fn.DataTable
             && $('#tabla_datos').length
             && $.fn.DataTable.isDataTable($('#tabla_datos')[0]);

    if (listo) { window.filtroAplicarGuardado(filtro); return; }

    /* Hasta 10 intentos en 2 segundos. Despues se deja: mejor el listado
       sin filtrar que una pantalla que sigue intentando para siempre. */
    if (intento < 10) {
        setTimeout(function () { vgFiltrarLaGrilla(filtro, intento + 1); }, 200);
    } else {
        console.warn('[vistas] la grilla no se armo a tiempo; queda sin filtrar');
    }
}


/* =========================================================================
   2. EL ITEM EN EL MENU "OPCIONES"

   Se inserta desde aca y no desde Listar.js, que es donde se dibuja el
   menu, por un motivo que aparecio probando: Listar.js NO es el unico que
   arma esa barra. Empleados tiene su propia copia de barraDeOpciones() en
   funciones_empleados.js, y puede haber mas. Un item agregado solo en
   Listar.js no sale en esas pantallas, y agregarlo en cada copia es
   repetir lo mismo en varios archivos que despues se desincronizan.

   Asi que esto busca el menu que HAYA y se engancha ahi. Da igual quien lo
   haya dibujado.

   Se reintenta en tres momentos porque la barra se arma y se vuelve a
   armar: al cargar, cada vez que DataTables se reinicializa -filtrar borra
   y rehace el menu- y al abrirlo. El chequeo del id evita que se agregue
   dos veces.
   ========================================================================= */
function vgAgregarItemAlMenu() {
    if (!vgTabla()) { return; }                       /* pantalla sin grilla */
    if (document.getElementById('btn-vistas')) { return; }  /* ya esta */

    var $menu = $('#btnOpciones').siblings('.dropdown-menu').first();
    if (!$menu.length) { return; }

    var $item = $('<li><a class="dropdown-item" href="#" id="btn-vistas">Mis vistas</a></li>');

    /* Debajo de "Insertar Campos" si existe, que es el otro item que habla
       de como se ve la grilla. Si no, arriba de todo. */
    var $insert = $menu.find('#btn-insert').closest('li');
    if ($insert.length) { $item.insertAfter($insert); } else { $menu.prepend($item); }
}

$(document).ready(vgAgregarItemAlMenu);
$(document).on('show.bs.dropdown', vgAgregarItemAlMenu);

/* En init.dt se llama DOS veces, y la segunda con setTimeout 0.

   Medido en Empleados: su barraDeOpciones() se engancha a init.dt DESPUES
   que esta -js.php carga este archivo antes que el script de la pantalla-,
   asi que corre despues, hace $barra.find('.dropdown').remove() y se lleva
   el item puesto un instante antes. El setTimeout 0 deja pasar a todos los
   demas manejadores del mismo evento y vuelve a ponerlo.

   La llamada directa igual queda: en las pantallas que NO tienen su propia
   barra, el item aparece sin esperar nada. */
$(document).on('init.dt', function () {
    vgAgregarItemAlMenu();
    setTimeout(vgAgregarItemAlMenu, 0);
});

/* Delegado en document: el item se crea despues de que este archivo corre,
   y mas de una vez. */
$(document).on('click', '#btn-vistas', function (e) {
    e.preventDefault();
    vgAbrir();
});


/* =========================================================================
   3. LA VENTANITA

   Se arma desde el JS y no desde un .php incluido: asi entra en cualquier
   pantalla donde corra Listar.js, sin tener que agregarle un require_once a
   cada index.php ni depender de que todas incluyan el mismo archivo.

   Se arma UNA vez, la primera que se abre.
   ========================================================================= */
function vgAsegurarModal() {
    if (document.getElementById('modalvistas')) { return; }

    $('body').append(`
    <div id="modalvistas" class="modal fade" tabindex="-1" aria-labelledby="lblvistas" aria-hidden="true">
      <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content">

          <div class="modal-header">
            <h5 class="modal-title" id="lblvistas">Mis vistas</h5>
            <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Cerrar"></button>
          </div>

          <div class="modal-body">
            <div id="vg_error" class="alert alert-danger d-none" role="alert"></div>
            <div id="vg_ok" class="alert alert-success d-none" role="status"></div>

            <div id="vg_lista" class="mb-3">
              <div class="text-muted small">Cargando…</div>
            </div>

            <hr>

            <div class="fw-semibold small mb-2">Guardar los filtros que tenés puestos ahora</div>
            <div class="d-flex gap-2 align-items-start flex-wrap">
              <input type="text" class="form-control" id="vg_nombre" maxlength="60"
                     placeholder="Nombre de la vista" style="max-width:260px">
              <button type="button" class="btn btn-primary" id="vg_guardar">Guardar</button>
            </div>
            <div class="form-check mt-2">
              <input class="form-check-input" type="checkbox" id="vg_pred_nueva">
              <label class="form-check-label small" for="vg_pred_nueva">
                Que sea la predeterminada de esta pantalla
              </label>
            </div>
            <div class="form-text">
              Si ya hay una vista con ese nombre, se reemplaza.
            </div>
          </div>

          <div class="modal-footer">
            <button type="button" class="btn btn-light" data-bs-dismiss="modal">Cerrar</button>
          </div>

        </div>
      </div>
    </div>`);
}

function vgAviso(texto, esError) {
    $('#vg_error').toggleClass('d-none', !esError).text(esError ? texto : '');
    $('#vg_ok').toggleClass('d-none', !!esError).text(esError ? '' : texto);
}

function vgLimpiarAvisos() {
    $('#vg_error').addClass('d-none').text('');
    $('#vg_ok').addClass('d-none').text('');
}

function vgPintarLista(vistas) {
    if (!vistas || !vistas.length) {
        $('#vg_lista').html(
            '<div class="text-muted small">Todavía no guardaste ninguna vista en esta pantalla. '
          + 'Poné los filtros que quieras y guardalos acá abajo con un nombre.</div>');
        return;
    }

    var html = '<div class="list-group">';
    vistas.forEach(function (v) {
        var esPred = String(v.predeterminada) === '1' || v.predeterminada === true;
        html += '<div class="list-group-item d-flex align-items-center gap-2 flex-wrap">'
             +   '<div class="flex-grow-1">'
             +     '<span class="fw-medium">' + vgEscapar(v.nombre) + '</span>'
             +     (esPred ? ' <span class="badge bg-primary">predeterminada</span>' : '')
             +     '<div class="text-muted small">' + (v.cuantos_filtros || 0)
             +       (String(v.cuantos_filtros) === '1' ? ' filtro' : ' filtros') + '</div>'
             +   '</div>'
             +   '<button type="button" class="btn btn-sm btn-outline-primary vg-aplicar"'
             +     ' data-id="' + v.codvista + '">Aplicar</button>'
             +   '<button type="button" class="btn btn-sm btn-outline-secondary vg-pred"'
             +     ' data-id="' + v.codvista + '" data-valor="' + (esPred ? '0' : '1') + '">'
             +     (esPred ? 'Quitar predeterminada' : 'Predeterminada') + '</button>'
             +   '<button type="button" class="btn btn-sm btn-outline-danger vg-borrar"'
             +     ' data-id="' + v.codvista + '" data-nombre="' + vgEscapar(v.nombre) + '">Borrar</button>'
             + '</div>';
    });
    html += '</div>';

    $('#vg_lista').html(html);
}

function vgCargarLista() {
    $('#vg_lista').html('<div class="text-muted small">Cargando…</div>');

    vgPost('listar')
        .done(function (r) {
            if (!r || r.success !== true) {
                $('#vg_lista').html('');
                vgAviso((r && r.error) || 'No se pudieron leer las vistas.', true);
                return;
            }
            vgPintarLista(r.vistas);
        })
        .fail(function (xhr) {
            $('#vg_lista').html('');
            var msg = 'No se pudieron leer las vistas.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { }
            if (xhr.status === 401) { msg = 'Tu sesión expiró. Volvé a entrar.'; }
            vgAviso(msg, true);
        });
}

/* Abre la ventanita. Lo llama el item del menu Opciones, que arma
   Listar.js. */
function vgAbrir() {
    vgAsegurarModal();
    vgLimpiarAvisos();
    $('#vg_nombre').val('');
    $('#vg_pred_nueva').prop('checked', false);
    vgCargarLista();
    $('#modalvistas').modal('show');
}

/* El click va delegado en document porque la ventanita se arma despues de
   que este archivo corre, y un handler puesto sobre elementos que todavia
   no existen no se engancha a nada. */

$(document).on('click', '#vg_guardar', function () {
    vgLimpiarAvisos();

    var nombre = $.trim($('#vg_nombre').val());
    if (nombre === '') {
        vgAviso('Ponele un nombre a la vista.', true);
        return;
    }

    var $b = $(this).prop('disabled', true);

    vgPost('guardar', { nombre: nombre,
                        predeterminada: $('#vg_pred_nueva').is(':checked') ? 1 : 0 })
        .done(function (r) {
            if (!r || r.success !== true) {
                vgAviso((r && r.error) || 'No se pudo guardar la vista.', true);
                return;
            }
            $('#vg_nombre').val('');
            $('#vg_pred_nueva').prop('checked', false);
            vgAviso('Vista «' + r.nombre + '» guardada.', false);
            vgCargarLista();
        })
        .fail(function (xhr) {
            var msg = 'No se pudo guardar la vista.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { }
            vgAviso(msg, true);
        })
        .always(function () { $b.prop('disabled', false); });
});

$(document).on('click', '.vg-aplicar', function () {
    vgLimpiarAvisos();
    var $b = $(this).prop('disabled', true);

    vgPost('aplicar', { codvista: $(this).data('id') })
        .done(function (r) {
            if (!r || r.success !== true) {
                vgAviso((r && r.error) || 'No se pudo aplicar la vista.', true);
                $b.prop('disabled', false);
                return;
            }
            /* NO se recarga la pagina, aunque seria mas simple.

               Al cargar, la pantalla aplica la vista PREDETERMINADA. Si
               acabas de aplicar otra y se recargara, la predeterminada la
               pisaria al instante: elegir una vista que no es la
               predeterminada no serviria de nada.

               Asi que se filtra la grilla en el momento. El modal del
               filtro no queda desactualizado porque lee del servidor cada
               vez que se abre. */
            vgFiltrarLaGrilla(r.filtro);
            vgAviso('Vista aplicada.', false);
            $b.prop('disabled', false);
        })
        .fail(function (xhr) {
            var msg = 'No se pudo aplicar la vista.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (e) { }
            vgAviso(msg, true);
            $b.prop('disabled', false);
        });
});

$(document).on('click', '.vg-pred', function () {
    vgLimpiarAvisos();
    var $b = $(this).prop('disabled', true);

    vgPost('predeterminada', { codvista: $(this).data('id'),
                               valor: $(this).data('valor') })
        .done(function (r) {
            if (!r || r.success !== true) {
                vgAviso((r && r.error) || 'No se pudo cambiar la predeterminada.', true);
                return;
            }
            vgCargarLista();
        })
        .fail(function () { vgAviso('No se pudo cambiar la predeterminada.', true); })
        .always(function () { $b.prop('disabled', false); });
});

$(document).on('click', '.vg-borrar', function () {
    vgLimpiarAvisos();

    var id     = $(this).data('id');
    var nombre = $(this).data('nombre');

    /* Nada de confirm() del navegador: bloquea la pagina y ademas trabaria
       la extension con la que se prueba esto. SweetAlert ya esta cargado en
       todas las pantallas; si por algo no estuviera, se borra directo, que
       es reversible volviendo a guardar la vista. */
    if (typeof Swal === 'undefined') { vgBorrarVista(id); return; }

    Swal.fire({
        title: '¿Borrar la vista «' + nombre + '»?',
        text: 'Los filtros que tenés puestos ahora no se tocan.',
        icon: 'warning', showCancelButton: true,
        confirmButtonText: 'Borrar', cancelButtonText: 'No',
        confirmButtonColor: '#f06548',
        /* Sin esto el cartel sale DETRAS del modal: Bootstrap le pone
           z-index 1055 al modal y SweetAlert usa menos. */
        didOpen: function () {
            var c = document.querySelector('.swal2-container');
            if (c) { c.style.zIndex = 2000; }
        }
    }).then(function (res) { if (res.isConfirmed) { vgBorrarVista(id); } });
});

function vgBorrarVista(id) {
    vgPost('borrar', { codvista: id })
        .done(function (r) {
            if (!r || r.success !== true) {
                vgAviso((r && r.error) || 'No se pudo borrar la vista.', true);
                return;
            }
            vgAviso('Vista borrada.', false);
            vgCargarLista();
        })
        .fail(function () { vgAviso('No se pudo borrar la vista.', true); });
}
