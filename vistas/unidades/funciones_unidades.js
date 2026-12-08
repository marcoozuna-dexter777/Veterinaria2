$(document).on("click","#btnnuevo",function(){
    /* TODO: Limpiar informacion */
    $('#codigo_unidad').val('');
    $('#nombre_unidad').val('');
    $('#nomesta').val('');
    $('#nomesta').val('');
    $("#uni_form")[0].reset();
    $('#modaluni').modal('show');
});




/* =========================================================================
   EL LISTADO

   Aca habia ~90 lineas que inicializaban #tabla_datos a mano: la misma
   configuracion de DataTables copiada en los once modulos, cada copia con
   sus propias diferencias -uno tenia paginado, otro no; uno tenia el menu
   Opciones completo, otro solo "Insertar Campos"-. Por eso las grillas se
   veian distintas entre modulos.

   Ahora lo hace initTablaDatos(), en ../Clases/Listar.js, que es la misma
   funcion que usa Compras: alto fijo con scroll, menu Opciones con
   exportacion, idioma en castellano, total de registros, y el enlace en la
   primera columna para abrir un registro.

   Tambien se saco un segundo $('#tabla_datos').DataTable({...}) que algunos
   archivos tenian al final: inicializaba la tabla POR SEGUNDA VEZ con otra
   configuracion, y la que quedaba mandando dependia del orden.
   ========================================================================= */
var CONFIG_LISTADO = {
    tableId:      '#tabla_datos',
    ajaxUrl:      '../../controladores/unidad.php?op=listar',
    exportTitle:  'Unidades',
    linkColumnIndex: 1,   // la 0 es la columna de seleccion
    linkClass:    'unidade-link',
    linkDataAttr: 'codigo_unidad'
};

$(document).ready(function () {

    /* errMode estaba en 'none'. Se habia puesto asi para que DataTables no
       tirara su alert() bloqueante, y eso estaba bien; el problema es que
       'none' no es "manejar el error", es "callarlo": si el endpoint devuelve
       un fatal de PHP en vez de JSON, la tabla se queda con las filas viejas
       y el usuario cree que eso es el resultado. */
    $.fn.dataTable.ext.errMode = function (settings, helpPage, message) {
        console.error('[DataTables] ' + message);
        if (typeof Swal === 'undefined') { return; }
        Swal.fire({
            title: 'No se pudo cargar el listado',
            text: 'El servidor devolvio una respuesta que no se pudo interpretar, '
                + 'asi que lo que ves en pantalla puede no estar actualizado.',
            icon: 'error'
        });
    };

    initTablaDatos(CONFIG_LISTADO);
});


/* Abrir un registro desde el enlace del codigo, como en Compras.

   Delegado en document: #tabla_datos se destruye y se vuelve a crear en cada
   recarga, asi que el handler no puede colgar del elemento. Llama a la misma
   editar() de siempre, que es la que llena el formulario. */
$(document).on('click', '#tabla_datos .unidade-link', function (e) {
    e.preventDefault();
    var codigo = $(this).data('id');
    if (codigo === undefined || codigo === null || codigo === '' || codigo === 'undefined') {
        codigo = $.trim($(this).text());
    }
    if (codigo === '') { return; }
    $('#lbltitulo').html('Editar Registro');
    editar(codigo);
});


/* El boton Eliminar solo cuando hay un registro abierto.

   En un alta no hay nada que borrar, y un boton rojo sobre un formulario
   vacio invita a apretarlo.

   Se engancha a 'shown' Y a ajaxComplete: editar() llena el campo dentro de
   un $.post, que termina DESPUES de que el modal se muestra. Sin el segundo,
   el boton quedaria oculto al abrir para editar. */
function actualizarBotonEliminar() {
    var hay = $.trim(String($('#codigo_unidad').val() || '')) !== '';
    $('#btneliminar').toggle(hay);
}
$(document).on('shown.bs.modal', '#modaluni', actualizarBotonEliminar);
$(document).ajaxComplete(actualizarBotonEliminar);


/* =========================================================================
   ELIMINAR

   Como estaba:

       function eliminar(UsuarioID, codigo) {
           swal.fire(...).then((result) => {
               if (result.value) {
                   $.post(".../?op=eliminar", {UsuarioID: UsuarioID, ...}, ...);
                   $('#tabla_datos').DataTable().ajax.reload();
                   swal.fire({text: 'Registro Eliminado', icon: 'success'});
               }
           });
       }

   Tres cosas mal:

   1. El UsuarioID viajaba desde el HTML. Un valor puesto en la pagina se
      edita desde el navegador, asi que se podia borrar a nombre de otra
      persona -y el procedimiento comprueba los permisos DE ESE usuario-.
      Ahora el servidor lo toma de la sesion y aca no se manda.
   2. El reload y el cartel de exito corrian SIN ESPERAR la respuesta. Como
      el reload solia ganar la carrera, la fila borrada seguia apareciendo, y
      "Registro Eliminado" salia igual aunque el borrado hubiera fallado por
      falta de permisos o porque el registro estaba en uso.
   3. El boton vivia en una columna de la grilla. Ahora esta en el pie del
      formulario, al lado de Guardar: se borra el registro que se esta
      mirando, despues de haberlo abierto y visto.
   ========================================================================= */
$(document).on('click', '#btneliminar', function (e) {
    e.preventDefault();

    var codigo = $.trim(String($('#codigo_unidad').val() || ''));
    if (codigo === '') {
        console.error('[Unidades] Eliminar sin codigo cargado.');
        return;
    }

    Swal.fire({
        title: 'Eliminar',
        text: '¿Desea eliminar el registro N° ' + codigo + '?',
        icon: 'warning',
        showCancelButton: true,
        confirmButtonText: 'Sí, eliminar',
        cancelButtonText: 'No'
    }).then(function (result) {
        if (!result.value) { return; }

        $.ajax({
            url: '../../controladores/unidad.php?op=eliminar',
            type: 'post',
            /* El token tambien en el borrado: es una escritura, y el servidor
               la rechaza sin el. */
            data: { codigo_unidad: codigo, csrf: $('#uni_form input[name=csrf]').val() },
            dataType: 'json'
        })
        .done(function (data) {
            if (!data || data.success !== true) {
                Swal.fire({ title: 'Unidades', text: (data && data.error) ? data.error : 'No se pudo eliminar.', icon: 'error' });
                return;
            }
            $('#modaluni').modal('hide');
            $('#tabla_datos').DataTable().ajax.reload(null, false);
            Swal.fire({ title: 'Unidades', text: 'Registro eliminado', icon: 'success' });
        })
        .fail(function (xhr) {
            var msg = 'No se pudo eliminar.';
            try { msg = JSON.parse(xhr.responseText).error || msg; } catch (err) { /* no era JSON */ }
            console.error('[Unidades] eliminar fallo: HTTP ' + xhr.status);
            Swal.fire({ title: 'Unidades', text: msg, icon: 'error' });
        });
    });
});


function guardar(e){
    e.preventDefault();
    var formData = new FormData($("#uni_form")[0]);
    /* TODO: Guardar Informacion */
    $.ajax({
        url:"../../controladores/unidad.php?op=guardar",
        type:"POST",
        data:formData,
        contentType:false,
        processData:false,
        /* dataType json: sin esto, un fatal de PHP llega con codigo 200 y
               cuerpo HTML, jQuery lo da por bueno, y el cartel de exito sale
               igual. */
        dataType: "json",
        success:function(data){
            if (data && data.success === false) {
                Swal.fire({title:'Unidades', text: data.error || 'No se pudo guardar.', icon:'error'});
                return;
            }
            $('#tabla_datos').DataTable().ajax.reload();
            $('#modaluni').modal('hide');

            /* TODO: Mensaje de sweetalert */
            swal.fire({
                title:'Unidades',
                text: 'Registro Confirmado',
                icon: 'success'
            });
        }
    });
}

function init(){
    $("#uni_form").on("submit",function(e){
        guardar(e);
    });
}
init();


    function editar(codigo_unidad){
        
    $.post("../../controladores/unidad.php?op=mostrar",{codigo_unidad:codigo_unidad},function(data){
        data=JSON.parse(data);
        $('#codigo_unidad').val(data.codigo_unidad);
        $('#nombre_unidad').val(data.nombre_unidad);
        /* #codesta y no #nomesta: el combo del formulario es
           <select id="codesta">, y #nomesta no existe en esta pagina. Al
           editar, el Estado quedaba en "Seleccione estado" aunque la unidad
           tuviera uno, y al guardar el navegador frenaba por el required -o
           peor, se guardaba el estado equivocado si alguien elegia otro-. */
        $('#codesta').val(data.codesta);
    });
//    $('#lbltitulo').html('Editar Registro');
    /* TODO: Mostrar Modal */
  
    $('#modaluni').modal('show');
}



/* Aca habia un segundo $('#tabla_datos').DataTable({scrollX, responsive}).

   Corria al cargar el archivo -antes del $(document).ready- y armaba la tabla
   con la configuracion POR DEFECTO, que ordena. Despues initTablaDatos la
   volvia a armar con ordering:false, pero destroy() de DataTables limpia las
   clases sorting/sorting_disabled y NO la sorting_asc de la columna que
   quedaba ordenada: la flechita de la primera columna sobrevivia a la
   reinicializacion y quedaba pintada para siempre.

   Es el mismo bloque que el comentario de arriba decia haber sacado. */







/* =========================================================================
   NUEVO REGISTRO

   El btnnuevo original limpiaba los campos pero NO tocaba el titulo ni el
   codigo. Con la grilla vieja daba igual, porque el titulo casi no se usaba;
   ahora que se abre un registro desde el enlace -y ese handler pone "Editar
   Registro"- el titulo quedaba pegado: apretar Nuevo mostraba "Editar
   Registro", y como el codigo tampoco se limpiaba, aparecia el boton
   Eliminar sobre un alta.

   Va al final del archivo a proposito: los handlers corren en el orden en
   que se registran, asi que este corre DESPUES del que ya estaba y tiene la
   ultima palabra.
   ========================================================================= */
$(document).on('click', '#btnnuevo', function () {
    $('#codigo_unidad').val('');
    $('#lbltitulo').html('Nuevo Registro');
    $('#btneliminar').hide();
});


/* =========================================================================
   PESTANAS Y AUDITORIA
   ========================================================================= */

/* Fecha y hora de los sellos, o una raya si no hay dato.

   La raya y no un espacio en blanco: un campo vacio se lee como "todavia no
   cargue esto", y una raya como "no aplica". Los registros viejos no tienen
   sello de alta porque nadie sabe cuando se crearon, y eso hay que poder
   distinguirlo de un error. */
function fechaHora(valor) {
    if (!valor) { return '\u2014'; }
    var m = String(valor).match(/^(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2})/);
    if (!m) { return String(valor); }
    return m[3] + '/' + m[2] + '/' + m[1] + ' ' + m[4] + ':' + m[5];
}

/* Cambiar de pestana: se ocultan todos los paneles y se muestra el elegido. */
$(document).on('click', '#nav_unidades .tab-compras', function () {
    var $b = $(this);
    $('#nav_unidades .tab-compras').removeClass('activa').each(function () {
        $('#' + $(this).data('panel')).hide();
    });
    $b.addClass('activa');
    $('#' + $b.data('panel')).show();
});

/* Llena los cinco campos con lo que devolvio el servidor.

   Se engancha a ajaxSuccess y no se toca editar(): editar() es distinta en
   cada modulo -llena campos distintos- y lo unico que importa aca es que la
   respuesta de op=mostrar trae los sellos. Asi este bloque es identico en los
   diez y no hay que recordar de agregarlo adentro de cada editar(). */
$(document).ajaxSuccess(function (e, xhr, opts) {
    if (!opts || !/op=mostrar/.test(opts.url || '')) { return; }
    var d;
    try { d = (typeof xhr.responseJSON === 'object' && xhr.responseJSON) || JSON.parse(xhr.responseText); }
    catch (err) { return; }
    if (!d) { return; }
    $('#aud_fecha_alta').val(fechaHora(d.fecha_alta));
    $('#aud_creada_por').val(d.creado_por || '\u2014');
    $('#aud_fecha_modificacion').val(fechaHora(d.fecha_modificacion));
    $('#aud_modificada_por').val(d.modificado_por || '\u2014');
    $('#aud_fecha_baja').val(fechaHora(d.fecha_baja));
});

/* La pestana Auditoria, solo cuando hay algo que auditar.

   En un alta los cinco campos salen vacios: son los sellos de lo que paso, y
   todavia no paso nada. Mostrar una solapa que solo tiene rayas invita a
   entrar a buscar algo que no existe. Se oculta la PESTANA, no los campos: si
   se ocultaran solo los campos quedaria una solapa vacia, que es peor. */
function actualizarPestanaAuditoria() {
    var hay = $.trim(String($('#codigo_unidad').val() || '')) !== '';
    var $tab = $('#nav_unidades [data-panel="unidades-auditoria"]');
    $tab.toggle(hay);
    if (!hay && $tab.hasClass('activa')) {
        $('#nav_unidades .tab-compras').first().trigger('click');
    }
}

/* Al abrir el modal se vuelve siempre a la primera pestana: quien dejo
   abierta Auditoria y abre otro registro veria el formulario "vacio" porque
   los campos estan en la solapa de al lado. */
$(document).on('show.bs.modal', '#modaluni', function () {
    $('#nav_unidades .tab-compras').first().trigger('click');
});
$(document).on('shown.bs.modal', '#modaluni', actualizarPestanaAuditoria);
$(document).ajaxComplete(actualizarPestanaAuditoria);
$(document).on('click', '#btnnuevo', function () {
    $('#aud_fecha_alta, #aud_creada_por, #aud_fecha_modificacion, #aud_modificada_por, #aud_fecha_baja').val('');
    setTimeout(actualizarPestanaAuditoria, 0);
});
