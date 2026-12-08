/* =========================================================================
   TIPOS DE PAGO - pantalla

   ESTA PANTALLA NO EXISTIA. El controlador controladores/tipospagos.php
   estaba en el proyecto desde siempre, pero no habia ni carpeta de vistas ni
   entrada de menu: no habia forma de llegar. Y si alguien hubiera llegado,
   el listar moria con un fatal error de PHP (llamaba a get_tpa(), un metodo
   que no existia) y el guardar creaba una ciudad.

   Los tipos que hay hoy (efectivo, transferencia, cheque, debito automatico,
   tarjeta) se cargaron a mano en la base.
   ========================================================================= */

var URL_TIPOS = "../../controladores/tipospagos.php";
var CACHE_ESTADOS = null;

if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}

$(document).ready(function () {

    $.fn.dataTable.ext.errMode = 'none';

    $('#tabla_datos').DataTable({
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
        "ordering": false,
        "searching": false,
        buttons: ['copyHtml5', 'excelHtml5', 'csvHtml5'],
        "ajax": {
            url: URL_TIPOS + "?op=listar",
            type: "post",
            error: function (xhr) {
                alertaError(xhr.status === 401
                    ? "Tu sesión expiró. Volvé a entrar."
                    : "No se pudo leer el listado.");
            }
        },
        "bDestroy": true,
        "scrollX": true,
        "responsive": false,
        "bInfo": true,
        "iDisplayLength": 10,
        "order": [[0, "desc"]],
        /* =================================================================
           LA COLUMNA QUE ABRE EL REGISTRO

           Ya no hay botones de Editar ni de Eliminar en la grilla: el
           registro se abre haciendo clic en su nombre, como en Clientes, y
           la baja esta adentro del modal. Una columna de botones por accion
           se come el ancho de la pantalla y obliga a mandar HTML en cada
           fila del JSON.

           El codigo sale de la columna 0, que es la primera que devuelve
           `listar`. La 1 es el nombre.

           type !== 'display' devuelve el dato crudo: si no, la exportacion a
           Excel y CSV se lleva la etiqueta <a> adentro de la celda.
           ================================================================= */
        "columnDefs": [{
            targets: 1,
            render: function (data, type, row) {
                if (type !== 'display') { return data; }
                var cod = (row && row[0] !== undefined && row[0] !== null) ? String(row[0]) : '';
                return '<a href="#" class="abrir-registro" data-id="'
                     + cod.replace(/&/g, '&amp;').replace(/"/g, '&quot;') + '">'
                     + escapar(data) + '</a>';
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

    $('.dt-buttons').append(
        '<div class="dropdown d-inline-block ms-2">' +
        '  <button class="dt-button buttons-html5 btn btn-light btn-sm dropdown-toggle" type="button"' +
        '          data-bs-toggle="dropdown" aria-expanded="false"' +
        '          style="font-size:14px; padding:6px 12px; height:40px;">Opciones</button>' +
        '  <ul class="dropdown-menu">' +
        '    <li><a class="dropdown-item" href="#" id="btn-insert">Insertar Campos</a></li>' +
        '  </ul>' +
        '</div>');

    $("#tipo_form").on("submit", guardar);
});


var TITULO = "Tipos de pago";

function mostrarError(texto) {
    var caja = $("#tipo_error");
    if (caja.length) { caja.removeClass("d-none").text(texto); }
    else { alertaError(texto); }
}
function limpiarError() { $("#tipo_error").addClass("d-none").text(''); }
function alertaError(texto) { swalEnModal({ title: TITULO, text: texto, icon: 'error' }); }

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

function escapar(t) {
    return $('<div>').text(t === null || t === undefined ? '' : t).html();
}

function cargarEstados(cuandoEsteListo) {
    if (CACHE_ESTADOS) { cuandoEsteListo(); return; }

    $.getJSON(URL_TIPOS + "?op=combos")
        .done(function (r) {
            if (!r || !r.success) {
                alertaError((r && r.error) || "No se pudieron leer los estados.");
                return;
            }
            CACHE_ESTADOS = r.estados;

            var opciones = ['<option value="">Seleccioná un estado</option>'];
            $.each(r.estados, function (i, e) {
                opciones.push('<option value="' + e.codesta + '">' + escapar(e.nomesta) + '</option>');
            });
            $("#codesta").html(opciones.join(''));
            cuandoEsteListo();
        })
        .fail(function (xhr) {
            alertaError(errorDe(xhr, "No se pudieron leer los estados."));
        });
}

function campoCodigo() { return $("#codigo_tipo_pago"); }
function nombreCampoCodigo() { return "codigo_tipo_pago"; }


$(document).on("click", "#btnnuevo", function () {
    cargarEstados(function () {
        limpiarError();
        $("#tipo_form")[0].reset();
        campoCodigo().val('');                 /* vacio = alta */
        $("#tipo_en_uso").text('');
        $("#btnbaja").addClass("d-none").removeData("id");
        $("#lbltitulo").text("Nuevo tipo de pago");
        $("#modaltipo").modal("show");
    });
});

function editar(codigo) {
    cargarEstados(function () {
        var datos = {};
        datos[nombreCampoCodigo()] = codigo;

        $.getJSON(URL_TIPOS + "?op=buscar", datos)
            .done(function (data) {
                if (!data || data.error) {
                    alertaError((data && data.error) || "No se pudo abrir el registro.");
                    return;
                }

                limpiarError();
                $("#tipo_form")[0].reset();

                campoCodigo().val(data[nombreCampoCodigo()]);
                $("#nombre").val(data.nombre_tipo_pago);
                $("#codesta").val(data.codesta || '');

                var usos = parseInt(data.pagos_hechos, 10) || 0;
                $("#tipo_en_uso").text(usos === 0
                    ? "Todavía no se registró ningún pago con este tipo."
                    : (usos === 1 ? "Se usó en 1 pago."
                                  : "Se usó en " + usos + " pagos."));

                $("#btnbaja").removeClass("d-none").data("id", codigo);
                $("#lbltitulo").text("Editar tipo de pago");
                $("#modaltipo").modal("show");
            })
            .fail(function (xhr) {
                alertaError(errorDe(xhr, "No se pudo abrir el registro."));
            });
    });
}

function guardar(e) {
    e.preventDefault();
    limpiarError();

    var boton = $("#btnguardar");
    boton.prop("disabled", true);

    $.ajax({
        url: URL_TIPOS + "?op=guardar",
        type: "POST",
        dataType: "json",
        data: new FormData($("#tipo_form")[0]),
        contentType: false,
        processData: false
    })
    .done(function (r) {
        if (!r || !r.success) {
            mostrarError((r && r.error) || "No se pudo guardar.");
            return;
        }
        $("#modaltipo").modal("hide");
        $('#tabla_datos').DataTable().ajax.reload(null, false);
        swal.fire({
            title: TITULO,
            text: r.era_alta ? 'Creado.' : 'Cambios guardados.',
            icon: 'success'
        });
    })
    .fail(function (xhr) {
        mostrarError(errorDe(xhr, "No se pudo guardar. No se guardó nada."));
    })
    .always(function () { boton.prop("disabled", false); });
}

function eliminar(codigo) {
    swalEnModal({
        title: "Dar de baja",
        text: "Deja de aparecer al registrar un pago. Los pagos ya hechos se conservan.",
        icon: "warning",
        confirmButtonText: "Dar de baja",
        showCancelButton: true,
        cancelButtonText: "Cancelar"
    }).then(function (result) {
        if (!result.value) { return; }

        var datos = { csrf: $("input[name=csrf]").val() };
        datos[nombreCampoCodigo()] = codigo;

        $.ajax({
            url: URL_TIPOS + "?op=eliminar",
            type: "POST",
            dataType: "json",
            data: datos
        })
        .done(function (r) {
            if (!r || !r.success) {
                alertaError((r && r.error) || "No se pudo dar de baja.");
                return;
            }
            $("#modaltipo").modal("hide");
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            swal.fire({ title: TITULO, text: 'Dado de baja.', icon: 'success' });
        })
        .fail(function (xhr) {
            alertaError(errorDe(xhr, "No se pudo dar de baja."));
        });
    });
}


/* ------------------------------------------------------------------------
   ABRIR EL REGISTRO Y DARLO DE BAJA

   El clic va delegado sobre la tabla y no sobre cada enlace: DataTables
   vuelve a armar las filas en cada recarga y en cada cambio de pagina, y un
   handler puesto sobre los enlaces se pierde en la primera recarga.
   ------------------------------------------------------------------------ */
$(document).on("click", "#tabla_datos .abrir-registro", function (e) {
    e.preventDefault();
    editar($(this).data("id"));
});

/* El boton de baja vive en el pie del modal y solo aparece en una edicion:
   en un alta no hay nada que dar de baja todavia. */
$(document).on("click", "#btnbaja", function () {
    var cod = $(this).data("id");
    if (cod === undefined || cod === null || cod === '') { return; }
    eliminar(cod);
});

/* ------------------------------------------------------------------------
   SweetAlert COLGADO DENTRO DEL MODAL

   El boton de baja esta adentro del modal, asi que la confirmacion se abre
   con el modal abierto. Bootstrap le atrapa el foco a todo lo que quede
   fuera del modal: un SweetAlert colgado del body se ve, pero no se le puede
   dar ni a Confirmar ni a Cancelar con el teclado. Pasandole el modal como
   target queda adentro del mismo atrapa-foco y se comporta normal.
   ------------------------------------------------------------------------ */
function swalEnModal(opciones) {
    var modal = document.querySelector('#modaltipo');
    var conf  = $.extend({}, opciones);
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    return swal.fire(conf);
}
