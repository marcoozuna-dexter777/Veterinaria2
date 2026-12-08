/* =========================================================================
   EMPLEADOS - pantalla

   Este modulo no existia: la tabla dbo.Empleados se cargaba entrando a la
   base a mano. Los dos empleados que hay hoy tienen 17 usuarios colgados.

   Como en los demas modulos nuevos:
     - no hay columnas de Editar ni de Eliminar: el empleado se abre haciendo
       clic en su nombre, y la baja esta adentro del modal;
     - un solo lugar decide si salio bien: el "success" del JSON. Los modulos
       viejos mostraban "Registro Confirmado" adentro del success: de jQuery,
       sin mirar el contenido de la respuesta, asi que felicitaban igual
       cuando el procedimiento habia fallado;
     - los combos se piden una vez por sesion, no una vez por apertura.

   Necesita, en este orden: jQuery, Bootstrap, DataTables y SweetAlert2.
   ========================================================================= */

var URL_EMPLEADOS = "../../controladores/empleados.php";

/* Cargos y ciudades no cambian entre una apertura del formulario y la
   siguiente. Se piden una vez. */
var CACHE_COMBOS_EMP = null;

if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}

/* =========================================================================
   LA BARRA DE LA GRILLA

   Copiar NO esta: copia la tabla al portapapeles sin dejar rastro y no hace
   nada que Excel no haga mejor. Excel y CSV SI estan, pero ESCONDIDOS
   (`className: 'd-none'`): se disparan desde "Opciones -> Exportar a", asi
   la barra queda con un solo control en vez de cuatro botones sueltos.

   `buttons` no puede faltar ni ser un arreglo vacio: la extension crea el
   contenedor .dt-buttons y de ahi cuelga todo el menu.

   exportOptions deja afuera la ultima columna, que es la de botones: sin
   eso, en el Excel aparece el <button> entero como texto.
   ========================================================================= */
var BOTONES_EXPORTAR_EMPLEADOS = [
    {
        extend: 'excelHtml5',
        title: 'Empleados',
        className: 'd-none',
        attr: { id: 'btnExcelEmpleados' },
        exportOptions: { columns: ':not(:last-child)' }
    },
    {
        extend: 'csvHtml5',
        title: 'Empleados',
        className: 'd-none',
        attr: { id: 'btnCsvEmpleados' },
        exportOptions: { columns: ':not(:last-child)' }
    }
];

/* El filtro no filtra: rearma la tabla entera con su propia configuracion, y
   al rearmarla DataTables tira el contenedor .dt-buttons con el menu adentro.
   Por eso esto es una funcion y se llama desde dos lados: directo despues del
   init, y desde `init.dt`, que DataTables dispara cada vez que la tabla se
   inicializa, venga de donde venga.

   Borra el menu anterior antes de poner el nuevo, asi que llamarla de mas no
   duplica nada. */
function barraDeOpciones() {

    $('.dt-buttons .dropdown').remove();

    $('.dt-buttons').append(
        '<div class="dropdown d-inline-block ms-2">' +
        '  <button class="dt-button buttons-html5 btn btn-light btn-sm dropdown-toggle" type="button"' +
        '          id="btnOpciones" data-bs-toggle="dropdown" aria-expanded="false"' +
        '          data-bs-auto-close="outside"' +
        '          style="font-size:14px; padding:6px 12px; height:40px;">Opciones</button>' +
        '  <ul class="dropdown-menu">' +
        '    <li><a class="dropdown-item" href="#" id="btn-insert">Insertar Campos</a></li>' +
        '    <li><hr class="dropdown-divider"></li>' +
        '    <li class="submenu-exportar">' +
        '      <a class="dropdown-item dropdown-toggle" href="#" id="abrirExportar"' +
        '         aria-expanded="false">Exportar a</a>' +
        '      <ul class="dropdown-menu">' +
        '        <li><a class="dropdown-item" href="#" id="exportExcel">Excel</a></li>' +
        '        <li><a class="dropdown-item" href="#" id="exportCsv">CSV</a></li>' +
        '      </ul>' +
        '    </li>' +
        '  </ul>' +
        '</div>');

    /* Bootstrap 5 no trae menus anidados y ninguna hoja del proyecto define
       .dropdown-submenu, asi que el submenu se posiciona y se abre a mano.
       Clase propia para no pisar a nadie; el estilo se inyecta una sola vez. */
    if (!document.getElementById('estilo-submenu-exportar')) {
        $('head').append(
            '<style id="estilo-submenu-exportar">' +
            '.submenu-exportar { position: relative; }' +
            '.submenu-exportar > .dropdown-menu { top: 0; left: 100%; margin-top: -.5rem; }' +
            '@media (max-width: 575.98px) {' +
            '  .submenu-exportar > .dropdown-menu { position: static; left: auto;' +
            '    margin-top: 0; border: 0; padding-left: 1rem; }' +
            '}' +
            '</style>');
    }

    /* El handler va atado DIRECTO al elemento, no delegado en document:
       delegado corre cuando el evento ya llego a document, que es donde
       escucha Bootstrap, y el stopPropagation llega tarde. */
    $('#abrirExportar').on('click', function (e) {
        e.preventDefault();
        e.stopPropagation();
        var sub = $(this).next('.dropdown-menu');
        sub.toggleClass('show');
        $(this).attr('aria-expanded', sub.hasClass('show') ? 'true' : 'false');
    });

    function cerrarOpciones() {
        $('.submenu-exportar > .dropdown-menu').removeClass('show');
        $('#abrirExportar').attr('aria-expanded', 'false');
        var boton = document.getElementById('btnOpciones');
        if (boton && window.bootstrap && bootstrap.Dropdown) {
            bootstrap.Dropdown.getOrCreateInstance(boton).hide();
        }
    }

    /* Va una sola vez: cuelga de document, que no se rearma nunca. Sin la
       guarda se acumularia uno por cada vez que se rehace la tabla. */
    if (!window.__submenuExportarEnganchado) {
        window.__submenuExportarEnganchado = true;
        $(document).on('hidden.bs.dropdown', function () {
            $('.submenu-exportar > .dropdown-menu').removeClass('show');
            $('#abrirExportar').attr('aria-expanded', 'false');
        });
    }

    $('#exportExcel').on('click', function (e) {
        e.preventDefault();
        $('#btnExcelEmpleados').click();
        cerrarOpciones();
    });

    $('#exportCsv').on('click', function (e) {
        e.preventDefault();
        $('#btnCsvEmpleados').click();
        cerrarOpciones();
    });

    $('#btn-insert').on('click', cerrarOpciones);
}

/* CADA vez que se inicializa la tabla, no solo la primera. */
$(document).on('init.dt', function (e, settings) {
    if (settings && settings.nTable && settings.nTable.id === 'tabla_datos') {
        barraDeOpciones();
    }
});


$(document).ready(function () {

    $.fn.dataTable.ext.errMode = 'none';

    $('#tabla_datos').DataTable({
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
        "ordering": false,
        "searching": false,
        buttons: BOTONES_EXPORTAR_EMPLEADOS,
        "ajax": {
            url: URL_EMPLEADOS + "?op=listar",
            type: "post",
            error: function (xhr) {
                alertaError(xhr.status === 401
                    ? "Tu sesión expiró. Volvé a entrar."
                    : "No se pudo leer el listado de empleados.");
            }
        },
        "destroy": true,
        "scrollX": true,
        "responsive": false,
        "bInfo": true,
        "iDisplayLength": 10,
        "order": [[0, "desc"]],

        /* =================================================================
           LA COLUMNA QUE ABRE EL REGISTRO

           La 0 es el codigo y la 1 el nombre. El enlace va sobre el
           CODIGO: es el dato que identifica al registro y el que no se
           repite, asi que es donde la gente lo busca.

           type !== 'display' devuelve el dato crudo: si no, la exportacion a
           Excel y CSV se lleva la etiqueta <a> adentro de la celda.
           ================================================================= */
        "columnDefs": [{
            targets: 0,
            render: function (data, type) {
                if (type !== 'display') { return data; }
                var cod = (data === null || data === undefined) ? '' : String(data);
                return '<a href="#" class="abrir-registro" data-id="'
                     + cod.replace(/&/g, '&amp;').replace(/"/g, '&quot;') + '">'
                     + escapar(cod) + '</a>';
            }
        }],

        "language": {
            "sProcessing":     "Procesando...",
            "sLengthMenu":     "Mostrar _MENU_ registros",
            "sZeroRecords":    "No se encontraron resultados",
            "sEmptyTable":     "Ningún dato disponible en esta tabla",
            "sInfo":           "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
            "sInfoEmpty":      "Mostrando registros del 0 al 0 de un total de 0 registros",
            "sInfoFiltered":   "(filtrado de un total de _MAX_ registros)",
            "sInfoPostFix":    "",
            "sUrl":            "",
            "sInfoThousands":  ",",
            "sLoadingRecords": "Cargando...",
            "oPaginate": {
                "sFirst": "Primero", "sLast": "Último",
                "sNext": "Siguiente", "sPrevious": "Anterior"
            }
        }
    });

    /* Llamada DIRECTA, ademas del enganche a `init.dt`. Con serverSide,
       `init.dt` espera a que termine la primera carga de datos, y si ese
       ajax falla -sesion vencida- no llega nunca: justo cuando mas falta
       hace el menu. */
    barraDeOpciones();

    $("#empleado_form").on("submit", guardar);
});


var TITULO_EMP = "Empleados";

/* ------------------------------------------------------------------------
   MENSAJES
   ------------------------------------------------------------------------ */
function mostrarError(texto) {
    var caja = $("#empleado_error");
    if (caja.length) { caja.removeClass("d-none").text(texto); }
    else { alertaError(texto); }
}

function limpiarError() {
    $("#empleado_error").addClass("d-none").text('');
}

/* SweetAlert colgado DENTRO del modal cuando el modal esta abierto:
   Bootstrap le atrapa el foco a todo lo que quede afuera, y un aviso colgado
   del body se ve pero no se le puede dar a Aceptar con el teclado. */
function swalEnModal(opciones) {
    var modal = document.getElementById('modalempleado');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return swal.fire(conf);
}

function alertaError(texto) {
    swalEnModal({ title: TITULO_EMP, text: texto, icon: 'error' });
}

/* jQuery entrega el JSON ya parseado cuando el servidor manda el
   Content-Type correcto, pero si el controlador muere antes de mandarlo
   llega texto suelto. Esto cubre los dos casos sin reventar. */
function comoJson(data) {
    if (typeof data === 'string') {
        try { return JSON.parse(data); } catch (e) { return null; }
    }
    return data;
}

function errorDe(xhr, porDefecto) {
    var r = comoJson(xhr.responseText);
    if (r && r.error) { return r.error; }
    if (xhr.status === 401) { return "Tu sesión expiró. Volvé a entrar."; }
    return porDefecto;
}

/* Un nombre o una ciudad pueden traer < o &. Sin escapar, eso se interpreta
   como HTML. */
function escapar(t) {
    return $('<div>').text(t === null || t === undefined ? '' : t).html();
}


/* ------------------------------------------------------------------------
   COMBOS
   ------------------------------------------------------------------------ */
/* EL FORMULARIO SE ABRE AUNQUE LOS COMBOS FALLEN.

   Antes, si `op=combos` contestaba cualquier cosa que no fuera success
   -sesion vencida, o un error de SQL en las consultas de cargo y ciudad-
   esta funcion cortaba y NO llamaba a cuandoEsteListo(): el modal no se
   abria nunca, ni para dar de alta ni para editar, y la pantalla quedaba
   sin explicacion. Un combo vacio es un problema chico; no poder cargar a
   nadie es un problema grande.

   Ahora el formulario abre igual, los combos quedan con su opcion vacia y
   el motivo se ve ARRIBA DEL FORMULARIO, donde se lee: el aviso lo pone
   quien abre, despues de limpiar los avisos viejos. */
var ERROR_COMBOS_EMP = null;

function cargarCombos(cuandoEsteListo) {
    if (CACHE_COMBOS_EMP) { ERROR_COMBOS_EMP = null; cuandoEsteListo(); return; }

    $.getJSON(URL_EMPLEADOS + "?op=combos")
        .done(function (r) {
            if (!r || !r.success) {
                ERROR_COMBOS_EMP = (r && r.error) || "No se pudieron leer los cargos y ciudades.";
                cuandoEsteListo();
                return;
            }
            ERROR_COMBOS_EMP = null;
            CACHE_COMBOS_EMP = r;

            var cargos = ['<option value="">— sin cargo —</option>'];
            $.each(r.cargos, function (i, c) {
                cargos.push('<option value="' + c.codcar + '">' + escapar(c.nomcar) + '</option>');
            });
            $("#codcar").html(cargos.join(''));

            var ciudades = ['<option value="">— sin ciudad —</option>'];
            $.each(r.ciudades, function (i, c) {
                ciudades.push('<option value="' + c.codciu + '">' + escapar(c.nomciu) + '</option>');
            });
            $("#codciu").html(ciudades.join(''));

            cuandoEsteListo();
        })
        .fail(function (xhr) {
            ERROR_COMBOS_EMP = errorDe(xhr, "No se pudieron leer los cargos y ciudades.");
            cuandoEsteListo();
        });
}

/* Se llama DESPUES de limpiarAvisos(), que es la que borra el cartel. */
function avisarCombos() {
    if (ERROR_COMBOS_EMP) {
        mostrarError(ERROR_COMBOS_EMP
            + " Los combos de cargo y ciudad van a quedar vacios; el resto del formulario funciona.");
    }
}


/* ------------------------------------------------------------------------
   ABRIR
   ------------------------------------------------------------------------ */
function limpiarAvisos() {
    limpiarError();
    $("#empleado_baja").addClass("d-none").text('');
    $("#empleado_usuarios").text('');
    $("#btnbaja").addClass("d-none").removeData("id");
    $("#btnreactivar").addClass("d-none").removeData("id");

    /* Siempre se abre por la primera solapa. Sin esto, el modal se abre
       donde lo dejo el empleado anterior: se hace clic en uno nuevo y lo
       primero que se ve es su fecha de ingreso en blanco. */
    var primera = document.querySelector('#tab_datos_link');
    if (primera && window.bootstrap && bootstrap.Tab) {
        bootstrap.Tab.getOrCreateInstance(primera).show();
    }
    mostrarCalculado(null, null);
}

/* -------------------------------------------------------------------------
   EL LEGAJO
   ------------------------------------------------------------------------- */

/* Un <input type="date"> solo acepta exactamente AAAA-MM-DD. El driver
   devuelve la columna DATE como texto, pero segun la version puede venir con
   la hora pegada ("2020-03-15 00:00:00.000"), y con eso el input se queda
   VACIO sin decir nada: parece que la fecha no estaba guardada.

   Se cortan los diez primeros caracteres y listo. Nada de new Date(): con
   'AAAA-MM-DD' JavaScript lo interpreta como UTC, y en Paraguay -UTC-03:00-
   eso devuelve el dia ANTERIOR. Ya nos paso con los turnos. */
function soloFecha(v) {
    if (!v) { return ''; }
    var t = String(v).trim();
    return /^\d{4}-\d{2}-\d{2}/.test(t) ? t.substring(0, 10) : '';
}

/* Lo que el procedimiento calculo a partir de la fecha de ingreso.

   dias_vacaciones viene en NULL cuando no hay fecha de ingreso, y ese NULL
   es informacion: no es que el calculo fallara, es que falta el dato. Se
   dice con esas palabras en vez de mostrar un cero, que se leeria como "no
   le corresponden vacaciones". */
function mostrarCalculado(anios, dias) {
    var caja = $("#legajo_calculado");

    if (anios === null || anios === undefined || anios === '') {
        caja.html('<span class="text-muted small">Antigüedad y vacaciones:'
                + ' se calculan al cargar la fecha de ingreso.</span>');
        return;
    }

    var a = parseInt(anios, 10) || 0;
    var textoAnios = a === 0 ? "menos de un año"
                   : (a === 1 ? "1 año" : a + " años");

    var textoDias = (dias === null || dias === undefined || dias === '')
        ? "no se puede calcular"
        : (parseInt(dias, 10) + " días de vacaciones al año");

    caja.html('<span class="small"><strong>Antigüedad:</strong> ' + escapar(textoAnios)
            + ' &nbsp;·&nbsp; <strong>Le corresponden:</strong> ' + escapar(textoDias)
            + '</span>');
}

/* Cargar una fecha de salida ya pasada y dejar tildado "Trabaja acá" es una
   contradiccion. El procedimiento la resuelve igual -deriva el estado de la
   fecha- pero si solo lo hiciera el servidor, el usuario guardaria con el
   tilde puesto y veria el empleado inactivo sin entender por que.

   Se compara como TEXTO, que para AAAA-MM-DD ordena igual que como fecha, y
   asi se evita el new Date() y su corrimiento de un dia. */
$(document).on("change", "#fecha_egreso", function () {
    var salida = $.trim($(this).val());
    if (salida === '') { return; }

    var hoy = new Date();
    var hoyTexto = hoy.getFullYear() + '-'
                 + String(hoy.getMonth() + 1).padStart(2, '0') + '-'
                 + String(hoy.getDate()).padStart(2, '0');

    if (salida <= hoyTexto) {
        $("#activo").prop("checked", false);
    }
});

$(document).on("click", "#btnnuevo", function () {
    cargarCombos(function () {
        limpiarAvisos();
        avisarCombos();
        $("#empleado_form")[0].reset();
        $("#codemp").val('');                  /* vacio = alta */
        $("#activo").prop("checked", true);
        $("#lbltitulo").text("Nuevo empleado");
        $("#modalempleado").modal("show");
    });
});

/* El clic va delegado sobre la tabla y no sobre cada enlace: DataTables
   vuelve a armar las filas en cada recarga y en cada cambio de pagina, y un
   handler puesto sobre los enlaces se pierde en la primera recarga. */
$(document).on("click", "#tabla_datos .abrir-registro", function (e) {
    e.preventDefault();
    editar($(this).data("id"));
});

function editar(codemp) {
    cargarCombos(function () {
        $.getJSON(URL_EMPLEADOS + "?op=buscar", { codemp: codemp })
            .done(function (data) {
                if (!data || data.error) {
                    alertaError((data && data.error) || "No se pudo abrir el empleado.");
                    return;
                }

                limpiarAvisos();
                avisarCombos();
                $("#empleado_form")[0].reset();

                $("#codemp").val(data.codemp);
                $("#nomemp").val(data.nomemp || '');
                $("#apeemp").val(data.apeemp || '');
                $("#cedulaemp").val(data.cedulaemp || '');
                $("#telemp").val(data.telemp || '');
                $("#codcar").val(data.codcar || '');
                $("#codciu").val(data.codciu || '');
                $("#activo").prop("checked", String(data.estadoemp || 'SI') === 'SI');

                /* --- legajo --- */
                $("#fecha_ingreso").val(soloFecha(data.fecha_ingreso));
                $("#fecha_egreso").val(soloFecha(data.fecha_egreso));
                $("#tipo_contrato").val(data.tipo_contrato || '');
                $("#matricula_profesional").val(data.matricula_profesional || '');
                $("#email").val(data.email || '');
                $("#emergencia_nombre").val(data.emergencia_nombre || '');
                $("#emergencia_telefono").val(data.emergencia_telefono || '');

                mostrarCalculado(data.antiguedad_anios, data.dias_vacaciones);

                /* Cuantos usuarios dependen de el. Es la razon por la que la
                   baja puede ser rechazada, asi que se dice antes. */
                var usuarios = parseInt(data.usuarios_activos, 10) || 0;
                $("#empleado_usuarios").text(
                    usuarios === 0
                        ? "Ningún usuario del sistema depende de este empleado."
                        : (usuarios === 1
                            ? "1 usuario del sistema depende de este empleado. Para darlo de baja hay que sacarle el usuario primero."
                            : usuarios + " usuarios del sistema dependen de este empleado. Para darlo de baja hay que sacarles el usuario primero."));

                if (data.dado_de_baja) {
                    $("#empleado_baja").removeClass("d-none")
                        .text("Este empleado está dado de baja. No aparece en la lista ni se puede elegir al crear un usuario.");
                    $("#btnreactivar").removeClass("d-none").data("id", data.codemp);
                } else {
                    $("#btnbaja").removeClass("d-none").data("id", data.codemp);
                }

                $("#lbltitulo").text("Editar empleado");
                $("#modalempleado").modal("show");
            })
            .fail(function (xhr) {
                alertaError(errorDe(xhr, "No se pudo abrir el empleado."));
            });
    });
}


/* ------------------------------------------------------------------------
   GUARDAR
   ------------------------------------------------------------------------ */
function guardar(e) {
    e.preventDefault();
    limpiarError();

    var cedula = $.trim($("#cedulaemp").val());
    if (cedula !== '' && !/^\d+$/.test(cedula)) {
        mostrarError("La cédula tiene que ser solo números, sin puntos ni guiones.");
        return;
    }

    var boton = $("#btnguardar");
    boton.prop("disabled", true);

    $.ajax({
        url: URL_EMPLEADOS + "?op=guardar",
        type: "POST",
        dataType: "json",
        data: new FormData($("#empleado_form")[0]),
        contentType: false,
        processData: false
    })
    .done(function (r) {
        /* Se mira el "success" en vez de dar por hecho que salio bien. */
        if (!r || !r.success) {
            mostrarError((r && r.error) || "No se pudo guardar el empleado.");
            return;
        }
        $("#modalempleado").modal("hide");
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        swal.fire({
            title: TITULO_EMP,
            text: r.era_alta ? 'Empleado creado.' : 'Cambios guardados.',
            icon: 'success'
        });
    })
    .fail(function (xhr) {
        mostrarError(errorDe(xhr, "No se pudo guardar el empleado. No se guardó nada."));
    })
    .always(function () {
        boton.prop("disabled", false);
    });
}


/* ------------------------------------------------------------------------
   DAR DE BAJA Y REACTIVAR

   Los dos botones viven en el pie del modal. Reciben solo el codigo del
   empleado: el que hace la operacion sale de la SESION en el servidor.
   ------------------------------------------------------------------------ */
$(document).on("click", "#btnbaja", function () {
    var codemp = $(this).data("id");
    if (codemp === undefined || codemp === null || codemp === '') { return; }

    swalEnModal({
        title: "Dar de baja",
        text: "El empleado deja de aparecer y no se va a poder elegir al crear un usuario. "
            + "Su historial se conserva y se lo puede reactivar.",
        icon: "warning",
        confirmButtonText: "Dar de baja",
        showCancelButton: true,
        cancelButtonText: "Cancelar"
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: URL_EMPLEADOS + "?op=eliminar",
            type: "POST",
            dataType: "json",
            data: { codemp: codemp, csrf: $("#empleado_form input[name=csrf]").val() }
        })
        .done(function (r) {
            /* La recarga y el aviso van DENTRO del done: en los modulos
               viejos estaban afuera del $.post, o sea que corrian antes de
               que el servidor contestara. */
            if (!r || !r.success) {
                alertaError((r && r.error) || "No se pudo dar de baja el empleado.");
                return;
            }
            $("#modalempleado").modal("hide");
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            swal.fire({ title: TITULO_EMP, text: 'Empleado dado de baja.', icon: 'success' });
        })
        .fail(function (xhr) {
            alertaError(errorDe(xhr, "No se pudo dar de baja el empleado."));
        });
    });
});

$(document).on("click", "#btnreactivar", function () {
    var codemp = $(this).data("id");
    if (codemp === undefined || codemp === null || codemp === '') { return; }

    $.ajax({
        url: URL_EMPLEADOS + "?op=reactivar",
        type: "POST",
        dataType: "json",
        data: { codemp: codemp, csrf: $("#empleado_form input[name=csrf]").val() }
    })
    .done(function (r) {
        if (!r || !r.success) {
            alertaError((r && r.error) || "No se pudo reactivar el empleado.");
            return;
        }
        $("#modalempleado").modal("hide");
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        swal.fire({ title: TITULO_EMP, text: 'Empleado reactivado.', icon: 'success' });
    })
    .fail(function (xhr) {
        alertaError(errorDe(xhr, "No se pudo reactivar el empleado."));
    });
});
