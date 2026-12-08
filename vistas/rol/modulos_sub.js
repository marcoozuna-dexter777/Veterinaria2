
   

/* El rol que esta abierto en el modal. Los botones de la grilla mandan el
   submodulo y el permiso; el rol sale de aca, que es el unico lugar que lo
   sabe. */
var ROL_PERMISOS_ABIERTO = null;

function permiso(codrol){
ROL_PERMISOS_ABIERTO = codrol;
$(document).ready(function(){
    /* TODO: Limpiar informacion */

 $('#modalmodulos').modal('show');

    /* TODO: Listar informacion en el datatable js */
    $('#modulossub_data').DataTable({
        "aProcessing": true,
        "aServerSide": true,
        dom: 'Bfrtip',
         "ordering": false,
//          "searching": false, 
        /* 'copiarHtml5' no es un nombre valido de boton de DataTables -el
           real es 'copyHtml5'-, asi que ese boton nunca aparecio. Quedan
           Excel y CSV, que es lo que se usa. */
        buttons: ['excelHtml5', 'csvHtml5'],
        "ajax":{
            url:"../../compartidos/funciones2.php?op=modulos_sub",
            type:"post",
           data:{rol:codrol}
   
        },
        
        "bDestroy": true,
        "responsive": true,
        "bInfo":true,
        "iDisplayLength": 10,
        "order": [[ 0, "desc" ]],
        "language": {
            "sProcessing":     "Procesando...",
            "sLengthMenu":     "Mostrar _MENU_ registros",
            "sZeroRecords":    "No se encontraron resultados",
            "sEmptyTable":     "Ningún dato disponible en esta tabla",
            "sInfo":           "Mostrando registros del _START_ al _END_ de un total de _TOTAL_ registros",
            "sInfoEmpty":      "Mostrando registros del 0 al 0 de un total de 0 registros",
            "sInfoFiltered":   "(filtrado de un total de _MAX_ registros)",
            "sInfoPostFix":    "",
            "sSearch":         "Buscar:",
            "sUrl":            "",
            "sInfoThousands":  ",",
            "sLoadingRecords": "Cargando...",
            "oPaginate": {
                "sFirst":    "Primero",
                "sLast":     "Último",
                "sNext":     "Siguiente",
                "sPrevious": "Anterior"
            },

        },
    });
        
});

}
/* El token sale del formulario de roles, que ya lo imprime. Sin esto el
   servidor rechaza el cambio con 403: los dos endpoints pasaron a exigir
   sesion y token, porque antes cualquiera sin entrar al sistema podia
   darle permisos a un rol mandando un codperrol. */
function csrfRol() { return $('#rol_form input[name=csrf]').val(); }

/* Antes estas dos recargaban la tabla adentro del callback sin mirar la
   respuesta -que ademas venia vacia-, asi que un cambio rechazado se veia
   igual que uno aplicado. */
function cambiarPermisoRol(operacion, codsubmod, codper) {
    if (ROL_PERMISOS_ABIERTO === null) {
        avisoPermisoRol("Volvé a abrir los permisos de este rol y probá de nuevo.");
        return;
    }

    $.ajax({
        url: "../../compartidos/funciones2.php?op=" + operacion,
        type: "POST",
        dataType: "json",
        data: {
            rol:       ROL_PERMISOS_ABIERTO,
            codsubmod: codsubmod,
            codper:    codper,
            csrf:      csrfRol()
        }
    })
    .done(function (r) {
        if (!r || !r.success) {
            avisoPermisoRol((r && r.error) || "No se pudo cambiar el permiso.");
            return;
        }
        $('#modulossub_data').DataTable().ajax.reload(null, false);
    })
    .fail(function (xhr) {
        var msg = "No se pudo cambiar el permiso.";
        try {
            var r = JSON.parse(xhr.responseText);
            if (r && r.error) { msg = r.error; }
        } catch (e) { /* llego algo que no era JSON */ }
        if (xhr.status === 401) { msg = "Tu sesion expiro. Volve a entrar."; }
        avisoPermisoRol(msg);
    });
}

/* El modal de permisos esta abierto cuando esto se dispara, y Bootstrap le
   atrapa el foco a todo lo que quede afuera: un SweetAlert colgado del body
   se ve pero no se le puede dar a Aceptar. */
function avisoPermisoRol(texto) {
    var modal = document.getElementById('modalmodulos');
    var conf = { title: 'Permisos', text: texto, icon: 'error' };
    if (modal && $(modal).hasClass('show')) { conf.target = modal; }
    swal.fire(conf);
}

/* Reciben el SUBMODULO y el PERMISO, no el id de la fila de PermisosRoles.

   Con el id no se podia empezar: un rol nuevo no tiene filas, asi que no hay
   id que mandar, y por eso su pantalla de permisos salia vacia. Con estos dos
   datos el servidor crea la fila en el primer clic. */
function habilitar_sub(codsubmod, codper){
    cambiarPermisoRol("habilitar_sub", codsubmod, codper);
}

function deshabilitar_sub(codsubmod, codper){
    cambiarPermisoRol("deshabilitar_sub", codsubmod, codper);
}



