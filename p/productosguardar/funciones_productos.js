//
//
//
//$(document).on("click","#btnnuevo",function(){
//    /* TODO: Limpiar informacion */
//    $('#codigoproducto').val('0');
//    $('#nombre').val('');
//    $('#descripcion_corta').val('');
//    $('#descripcion_larga').val('');
//    $('#codesta').val('');
//    $('#sku').val('');
//    $('#codigo_barras').val('');
//    $('#codigo_externo').val('');
//    $('#codigo_marca').val('');
//    $('#codtip').val('');
//    $('#codigo_unidad').val('');
//    $('#contenido_neto').val('');
//    $('#unidad_contenido').val('');
//    $('#color').val('');
//    $('#talla').val('');
//    $('#modelo').val('');
//    $('#temporada').val('');
//    $('#codigo_impuesto').val('');
//    $('#costo_estandar').val('');
//    $('#costo_promedio').val('');
//    $('#margen_objetivo').val('');
//    $('#stock_minimo').val('');
//    $('#stock_maximo').val('');
//    $('#punto_reorden').val('');
//    $('#metodo_valuacion').val('');
//    $('#lead_time_dias').val('');
//    $('#peso_neto_kg').val('');
//    $('#peso_bruto_kg').val('');
//    $('#largo_cm').val('');
//    $('#ancho_cm').val('');
//    $('#alto_cm').val('');
//    $('#unidades_por_caja').val('');
//    $('#cajas_por_pallet').val('');
//    $('#pais_origen').val('');
//    $('#nivel').val('');
//    $('#codigo').val('');
//    // Limpiar checkboxes
//    $('#gestiona_stock').prop('checked', false);
//    $('#requiere_lote').prop('checked', false);
//    $('#requiere_serie').prop('checked', false);
//    $('#requiere_caducidad').prop('checked', false);
//    // Desmarcar árbol
//    if ($('#miArbol').length) {
//        try {
//            $('#miArbol').jstree('uncheck_all');
//        } catch(e) {}
//    }
//    $('#modalprod').modal('show');
//});

$(document).on("click","#btnnuevo",function(){
    /* TODO: Limpiar informacion */
 
    $('#modalprod').modal('show');
});


if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}
    
    
$(document).ready(function(){

    $.fn.dataTable.ext.errMode = 'none';

    var tabla = $('#tabla_datos').DataTable({
        processing: true,
        serverSide: true,
        dom: 'Bfrtip',
        ordering: false,
        searching: false,
        paging: false,
        info: false,
        scrollX: true,
        fixedHeader: true,
        scrollY: "400px",
        scrollCollapse: true,
        responsive: false,
        autoWidth: false,
        order: [[0, "desc"]],
        buttons: [
            {
                extend: 'excelHtml5',
                title: 'Productos',
                className: 'd-none',
                attr: { id: 'btnExcelHidden' }
            },
            {
                extend: 'csvHtml5',
                title: 'Productos',
                className: 'd-none',
                attr: { id: 'btnCsvHidden' }
            }
        ],
        ajax: {
            url: "../../controladores/productos.php?op=listar",
            type: "post"
        },
        destroy: true,
        language: {
            sProcessing: "Procesando...",
            sZeroRecords: "No se encontraron resultados",
            sEmptyTable: "Ningún dato disponible en esta tabla",
            sLoadingRecords: "Cargando..."
        },
        drawCallback: function(settings) {
            var total = this.api().rows().count();
            $('#totalRegistros').text("Total de registros: " + total);
        }
    });

    /* ======= MENÚ PERSONALIZADO ======= */
    $('.dt-buttons').append(`
      <div class="dropdown d-inline-block ms-2">
        <button class="dt-button btn btn-light btn-sm dropdown-toggle"
          type="button" data-bs-toggle="dropdown" aria-expanded="false"
          style="font-size: 14px; padding: 6px 12px; height: 40px;">
          Opciones
        </button>
        <ul class="dropdown-menu">
          <li><a class="dropdown-item" href="#" id="btn-insert">Insertar Campos</a></li>
          <li class="dropdown-submenu">
            <a class="dropdown-item dropdown-toggle" href="#">Exportar a</a>
            <ul class="dropdown-menu">
              <li><a class="dropdown-item" href="#" id="exportExcel">Excel</a></li>
              <li><a class="dropdown-item" href="#" id="exportCsv">CSV</a></li>
            </ul>
          </li>
        </ul>
      </div>
    `);

    // Conectar los enlaces del menú con los botones ocultos
    $('#exportExcel').on('click', function(e){
        e.preventDefault();
        $('#btnExcelHidden').click();
    });

    $('#exportCsv').on('click', function(e){
        e.preventDefault();
        $('#btnCsvHidden').click();
    });

    /* ======= SCROLL FIJO ======= */
    $('#scrollBarInner').width($('#tabla_datos').width());

    const tableContainer = $('#tabla_datos').parent()[0];
    document.addEventListener('keydown', (e) => {
        if (e.key === 'ArrowRight') tableContainer.scrollLeft += 50;
        if (e.key === 'ArrowLeft')  tableContainer.scrollLeft -= 50;
        if (e.key === 'ArrowDown')  tableContainer.scrollTop += 50;
        if (e.key === 'ArrowUp')    tableContainer.scrollTop -= 50;
    });
});  
//$(document).ready(function(){
//
//    $.fn.dataTable.ext.errMode = 'none';
//
//    var tabla = $('#tabla_datos').DataTable({
//        processing: true,
//        serverSide: true,
//        dom: 'Bfrtip',
//        ordering: false,
//        searching: false,
//        paging: false,
//        info: false,
//        scrollX: true,
//        fixedHeader: true,
//        scrollY: "400px",
//        scrollCollapse: true,
//        responsive: false,
//        autoWidth: false,
//        order: [[0, "desc"]],
//        buttons: [
//            {
//                text: 'Opciones',
//                className: 'btn btn-light btn-sm',
//                action: function () {
//                    var offcanvas = new bootstrap.Offcanvas(document.getElementById('offcanvasOpciones'));
//                    offcanvas.show();
//                }
//            },
//            {
//                extend: 'excelHtml5',
//                title: 'Productos',
//                className: 'd-none',
//                attr: { id: 'btnExcelHidden' }
//            },
//            {
//                extend: 'csvHtml5',
//                title: 'Productos',
//                className: 'd-none',
//                attr: { id: 'btnCsvHidden' }
//            }
//        ],
//        ajax: {
//            url: "../../controladores/productos.php?op=listar",
//            type: "post"
//        },
//        destroy: true,
//        language: {
//            sProcessing: "Procesando...",
//            sZeroRecords: "No se encontraron resultados",
//            sEmptyTable: "Ningún dato disponible en esta tabla",
//            sLoadingRecords: "Cargando..."
//        },
//        drawCallback: function(settings) {
//            var total = this.api().rows().count();
//            $('#totalRegistros').text("Total de registros: " + total);
//        }
//    });
//
//    // Eventos del offcanvas
//    $('#exportExcel').on('click', function(e){
//        e.preventDefault();
//        $('#btnExcelHidden').click();
//        bootstrap.Offcanvas.getInstance(document.getElementById('offcanvasOpciones')).hide();
//    });
//
//    $('#exportCsv').on('click', function(e){
//        e.preventDefault();
//        $('#btnCsvHidden').click();
//        bootstrap.Offcanvas.getInstance(document.getElementById('offcanvasOpciones')).hide();
//    });
//
//    /* ======= SCROLL FIJO + FLECHAS ======= */
//    $('#scrollBarInner').width($('#tabla_datos').width());
//
//    const tableContainer = $('#tabla_datos').parent()[0];
//    document.addEventListener('keydown', (e) => {
//        if (e.key === 'ArrowRight') tableContainer.scrollLeft += 50;
//        if (e.key === 'ArrowLeft')  tableContainer.scrollLeft -= 50;
//        if (e.key === 'ArrowDown')  tableContainer.scrollTop += 50;
//        if (e.key === 'ArrowUp')    tableContainer.scrollTop -= 50;
//    });
//});


    
function eliminar(UsuarioID,codigo_producto){
    Swal.fire({
        title:"Eliminar!",
        text:"Desea Eliminar el Registro?",
        icon: "error",
        confirmButtonText : "Si",
        showCancelButton : true,
        cancelButtonText: "No",
    }).then((result)=>{
        if (result.value){
            $.post("../../controladores/productos.php?op=eliminar",{UsuarioID:UsuarioID,codigo_producto:codigo_producto},function(data){
                console.log(data);
            });

            $('#tabla_datos').DataTable().ajax.reload();

            Swal.fire({
                title:'Productos',
                text: 'Registro Eliminado',
                icon: 'success'
            });
        }
    });
}


function imprimirProcedure(nombreSP, params) {
    let sql = `EXEC ${nombreSP} `;
    let valores = [];

    for (const key in params) {
        let valor = params[key];
        if (typeof valor === 'string') {
            valor = `'${valor}'`; // comillas para strings
        }
        valores.push(`@${key} = ${valor}`);
    }

    sql += valores.join(", ");
    console.log(sql); // lo ves en consola
    return sql;
}

//function guardar(e){
//    e.preventDefault();
//    var formData = new FormData($("#prod_form")[0]);
//    /* TODO: Guardar Informacion */
//    
//        let params = {};
//    formData.forEach((value, key) => {
//        params[key] = value;
//    });
//
////     Imprimir el SP con los datos
//    imprimirProcedure("sp_guardar_producto", params);
//
//
//    
//    $.ajax({
//        url:"../../controladores/productos.php?op=guardar",
//        type:"POST",
//        data:formData,
//        contentType:false,
//        processData:false,
//        success:function(data){
//            // Intentar interpretar respuesta (si no se puede, NO mostrar error: ya se guardó)
//            var resp = null;
//            try {
//                resp = (typeof data === "string") ? JSON.parse(data) : data;
//            } catch (err) {
//                resp = null;
//            }
//
//            // Si el backend devuelve status=error, mostramos error. Si no, éxito.
//            if (resp && resp.status && resp.status !== "ok") {
//                const msg = resp.message || "No se pudo guardar el registro";
//                if (typeof Swal !== "undefined") {
//                    Swal.fire({ title: "Error", text: msg, icon: "error" });
//                } else if (typeof swal !== "undefined") {
//                    swal.fire({ title: "Error", text: msg, icon: "error" });
//                } else {
//                    alert(msg);
//                }
//                return;
//            }
//
//            // Cerrar modal (Bootstrap 5) - primero, para que aunque falle la tabla igual se cierre
//            try {
//                var modalEl = document.getElementById("modalprod");
//                if (modalEl && typeof bootstrap !== "undefined" && bootstrap.Modal) {
//                    var instance = bootstrap.Modal.getInstance(modalEl);
//                    if (!instance) instance = new bootstrap.Modal(modalEl);
//                    instance.hide();
//                } else if (typeof $('#modalprod').modal === "function") {
//                    // fallback si existe plugin jQuery modal (Bootstrap 4)
//                    $('#modalprod').modal('hide');
//                } else if (modalEl) {
//                    // último recurso: ocultar manualmente
//                    modalEl.classList.remove('show');
//                    modalEl.setAttribute('aria-hidden', 'true');
//                    modalEl.style.display = 'none';
//                    document.body.classList.remove('modal-open');
//                    document.body.style.removeProperty('padding-right');
//                    // remover backdrop
//                    document.querySelectorAll('.modal-backdrop').forEach(function(b){ b.remove(); });
//                }
//            } catch (e) {
//                // no-op
//            }
//
//            /* TODO: Mensaje de sweetalert */
//            var okMsg = (resp && resp.message) ? resp.message : "Registro Confirmado";
//            if (typeof Swal !== "undefined") {
//                Swal.fire({ title:'Productos', text: okMsg, icon: 'success' });
//            } else if (typeof swal !== "undefined") {
//                swal.fire({ title:'Productos', text: okMsg, icon: 'success' });
//            } else {
//                alert(okMsg);
//            }
//
//            // Recargar tabla (al final, y protegido)
//            try {
//                if ($.fn.DataTable && $.fn.DataTable.isDataTable && $.fn.DataTable.isDataTable('#tabla_datos')) {
//                    $('#tabla_datos').DataTable().ajax.reload(null, false);
//                }
//            } catch (e) {
//                console.warn("No se pudo recargar DataTable:", e);
//            }
//        },
//        error: function(xhr, status, error) {
//            console.error("Error AJAX:", status, error, xhr && xhr.responseText);
//            const msg = "No se pudo guardar el registro";
//            if (typeof Swal !== "undefined") {
//                Swal.fire({ title: "Error", text: msg, icon: "error" });
//            } else if (typeof swal !== "undefined") {
//                swal.fire({ title: "Error", text: msg, icon: "error" });
//            } else {
//                alert(msg);
//            }
//        }
//    });
//}


function guardar(e) {
    e.preventDefault();

    var formData = new FormData($("#prod_form")[0]);

    // Debug opcional
    let params = {};
    formData.forEach((value, key) => {
        params[key] = value;
    });
    imprimirProcedure("sp_guardar_producto", params);

    $.ajax({
        url: "../../controladores/productos.php?op=guardar",
        type: "POST",
        data: formData,
        contentType: false,
        processData: false,

        success: function (data) {
            var resp = null;

            try {
                resp = (typeof data === "string") ? JSON.parse(data) : data;
            } catch (err) {
                resp = null;
            }

            // ❌ Error del backend
            if (resp && resp.status && resp.status !== "ok") {
                const msg = resp.message || "No se pudo guardar el registro";

                if (typeof Swal !== "undefined") {
                    Swal.fire({ title: "Error", text: msg, icon: "error" });
                } else {
                    alert(msg);
                }
                return;
            }

            // ✅ Cerrar modal
            try {
                var modalEl = document.getElementById("modalprod");

                if (modalEl && typeof bootstrap !== "undefined" && bootstrap.Modal) {
                    var instance = bootstrap.Modal.getInstance(modalEl);
                    if (!instance) instance = new bootstrap.Modal(modalEl);
                    instance.hide();
                } else if (typeof $('#modalprod').modal === "function") {
                    $('#modalprod').modal('hide');
                } else if (modalEl) {
                    modalEl.classList.remove('show');
                    modalEl.setAttribute('aria-hidden', 'true');
                    modalEl.style.display = 'none';
                    document.body.classList.remove('modal-open');
                    document.body.style.removeProperty('padding-right');
                    document.querySelectorAll('.modal-backdrop').forEach(function (b) { b.remove(); });
                }
            } catch (e) {}

            // ✅ Mensaje de éxito
            var okMsg = (resp && resp.message) ? resp.message : "Registro Confirmado";

            if (typeof Swal !== "undefined") {
                Swal.fire({
                    title: 'Productos',
                    text: okMsg,
                    icon: 'success'
                });
            } else {
                alert(okMsg);
            }

            // 🔥 RECARGAR DATATABLE (CORRECTO)
            try {
                if (tabla && $.fn.DataTable.isDataTable('#tabla_datos')) {
                    tabla.ajax.reload(null, false); // 🔥 mantiene posición
                }
            } catch (e) {
                console.warn("Error recargando DataTable:", e);
            }
        },

        error: function (xhr, status, error) {
            console.error("Error AJAX:", status, error, xhr && xhr.responseText);

            const msg = "No se pudo guardar el registro";

            if (typeof Swal !== "undefined") {
                Swal.fire({ title: "Error", text: msg, icon: "error" });
            } else {
                alert(msg);
            }
        }
    });
    
    if ($.fn.DataTable.isDataTable('#tabla_datos')) {
    $('#tabla_datos').DataTable().clear().destroy();
}
    
    
 $(document).ready(function(){

    $.fn.dataTable.ext.errMode = 'none';

    var tabla = $('#tabla_datos').DataTable({
        processing: true,
        serverSide: true,
        dom: 'Bfrtip',
        ordering: false,
        searching: false,
        paging: false,
        info: false,
        scrollX: true,
        fixedHeader: true,
        scrollY: "400px",
        scrollCollapse: true,
        responsive: false,
        autoWidth: false,
        order: [[0, "desc"]],
        buttons: [
            {
                extend: 'excelHtml5',
                title: 'Productos',
                className: 'd-none',
                attr: { id: 'btnExcelHidden' }
            },
            {
                extend: 'csvHtml5',
                title: 'Productos',
                className: 'd-none',
                attr: { id: 'btnCsvHidden' }
            }
        ],
        ajax: {
            url: "../../controladores/productos.php?op=listar",
            type: "post"
        },
        destroy: true,
        language: {
            sProcessing: "Procesando...",
            sZeroRecords: "No se encontraron resultados",
            sEmptyTable: "Ningún dato disponible en esta tabla",
            sLoadingRecords: "Cargando..."
        },
        drawCallback: function(settings) {
            var total = this.api().rows().count();
            $('#totalRegistros').text("Total de registros: " + total);
        }
    });

    /* ======= MENÚ PERSONALIZADO ======= */
    $('.dt-buttons').append(`
      <div class="dropdown d-inline-block ms-2">
        <button class="dt-button btn btn-light btn-sm dropdown-toggle"
          type="button" data-bs-toggle="dropdown" aria-expanded="false"
          style="font-size: 14px; padding: 6px 12px; height: 40px;">
          Opciones
        </button>
        <ul class="dropdown-menu">
          <li><a class="dropdown-item" href="#" id="btn-insert">Insertar Campos</a></li>
          <li class="dropdown-submenu">
            <a class="dropdown-item dropdown-toggle" href="#">Exportar a</a>
            <ul class="dropdown-menu">
              <li><a class="dropdown-item" href="#" id="exportExcel">Excel</a></li>
              <li><a class="dropdown-item" href="#" id="exportCsv">CSV</a></li>
            </ul>
          </li>
        </ul>
      </div>
    `);

    // Conectar los enlaces del menú con los botones ocultos
    $('#exportExcel').on('click', function(e){
        e.preventDefault();
        $('#btnExcelHidden').click();
    });

    $('#exportCsv').on('click', function(e){
        e.preventDefault();
        $('#btnCsvHidden').click();
    });

    /* ======= SCROLL FIJO ======= */
    $('#scrollBarInner').width($('#tabla_datos').width());

    const tableContainer = $('#tabla_datos').parent()[0];
    document.addEventListener('keydown', (e) => {
        if (e.key === 'ArrowRight') tableContainer.scrollLeft += 50;
        if (e.key === 'ArrowLeft')  tableContainer.scrollLeft -= 50;
        if (e.key === 'ArrowDown')  tableContainer.scrollTop += 50;
        if (e.key === 'ArrowUp')    tableContainer.scrollTop -= 50;
    });
});
}

function init(){
    // Importante: el submit es del FORM, no del DIV del modal
    $("#prod_form").on("submit",function(e){
        guardar(e);
    });
}
init();



function editar(codigo_producto){
    $.post("../../controladores/productos.php?op=mostrar",{codigo_producto:codigo_producto},function(data){
        data = JSON.parse(data);
        console.log("Datos recibidos del backend:", data);

        // Campos básicos
        if ($('#codigo_producto').length) $('#codigo_producto').val(data.codigo_producto);
        if ($('#nombre').length) $('#nombre').val(data.nombre);
        if ($('#descripcion_corta').length) $('#descripcion_corta').val(data.descripcion_corta);
        if ($('#descripcion_larga').length) $('#descripcion_larga').val(data.descripcion_larga);
        if ($('#fecha_alta').length) $('#fecha_alta').val(data.fecha_alta);
        if ($('#fecha_baja').length) $('#fecha_baja').val(data.fecha_baja);
        if ($('#codesta').length) $('#codesta').val(data.codesta);
        if ($('#nomesta').length) $('#nomesta').val(data.nomesta);
        if ($('#codusu').length) $('#codusu').val(data.codusu);
        if ($('#nomusu').length) $('#nomusu').val(data.nomusu);
        if ($('#sku').length) $('#sku').val(data.sku);
        if ($('#codigo_barras').length) $('#codigo_barras').val(data.codigo_barras);
        if ($('#codigo_externo').length) $('#codigo_externo').val(data.codigo_externo);
        if ($('#codigo_marca').length) $('#codigo_marca').val(data.codigo_marca);
        if ($('#nombre_marca').length) $('#nombre_marca').val(data.nombre_marca);
        if ($('#codtip').length) $('#codtip').val(data.codtip);
        if ($('#nomtip').length) $('#nomtip').val(data.nomtip);
        if ($('#codigo_unidad').length) $('#codigo_unidad').val(data.codigo_unidad);
        if ($('#nombre_unidad').length) $('#nombre_unidad').val(data.nombre_unidad);
        if ($('#contenido_neto').length) $('#contenido_neto').val(data.contenido_neto);
        if ($('#unidad_contenido').length) $('#unidad_contenido').val(data.unidad_contenido);
        if ($('#color').length) $('#color').val(data.color);
        if ($('#talla').length) $('#talla').val(data.talla);
        if ($('#modelo').length) $('#modelo').val(data.modelo);
        if ($('#temporada').length) $('#temporada').val(data.temporada);
        if ($('#codigo_impuesto').length) $('#codigo_impuesto').val(data.codigo_impuesto);
        if ($('#nombre_impuesto').length) $('#nombre_impuesto').val(data.nombre_impuesto);
        if ($('#costo_estandar').length) $('#costo_estandar').val(data.costo_estandar);
        if ($('#costo_promedio').length) $('#costo_promedio').val(data.costo_promedio);
        if ($('#margen_objetivo').length) $('#margen_objetivo').val(data.margen_objetivo);
        if ($('#gestiona_stock').length) $('#gestiona_stock').prop('checked', data.gestiona_stock == 1 || data.gestiona_stock == '1');
        if ($('#stock_minimo').length) $('#stock_minimo').val(data.stock_minimo);
        if ($('#stock_maximo').length) $('#stock_maximo').val(data.stock_maximo);
        if ($('#punto_reorden').length) $('#punto_reorden').val(data.punto_reorden);
        if ($('#metodo_valuacion').length) $('#metodo_valuacion').val(data.metodo_valuacion);
        if ($('#requiere_lote').length) $('#requiere_lote').prop('checked', data.requiere_lote == 1 || data.requiere_lote == '1');
        if ($('#requiere_serie').length) $('#requiere_serie').prop('checked', data.requiere_serie == 1 || data.requiere_serie == '1');
        if ($('#requiere_caducidad').length) $('#requiere_caducidad').prop('checked', data.requiere_caducidad == 1 || data.requiere_caducidad == '1');
        if ($('#lead_time_dias').length) $('#lead_time_dias').val(data.lead_time_dias);
        if ($('#peso_neto_kg').length) $('#peso_neto_kg').val(data.peso_neto_kg);
        if ($('#peso_bruto_kg').length) $('#peso_bruto_kg').val(data.peso_bruto_kg);
        if ($('#largo_cm').length) $('#largo_cm').val(data.largo_cm);
        if ($('#ancho_cm').length) $('#ancho_cm').val(data.ancho_cm);
        if ($('#alto_cm').length) $('#alto_cm').val(data.alto_cm);
        if ($('#unidades_por_caja').length) $('#unidades_por_caja').val(data.unidades_por_caja);
        if ($('#cajas_por_pallet').length) $('#cajas_por_pallet').val(data.cajas_por_pallet);
        if ($('#pais_origen').length) $('#pais_origen').val(data.pais_origen);
        if ($('#nivel').length) $('#nivel').val(data.nivel);
        if ($('#codigo').length) $('#codigo').val(data.codigo);

        // Marcar el nodo en el árbol si existe
        if ($('#miArbol').length && $('#miArbol').jstree(true) && data.nivel && data.codigo) {
            $('#miArbol').jstree('uncheck_all');
            var tree = $('#miArbol').jstree(true);
            if (tree) {
                tree.get_json(null, {flat: true}).forEach(function(node) {
                    if (node.id == data.nivel && node.data == data.codigo) {
                        tree.check_node(node);
                    }
                });
            }
        }

        // Actualizar título del modal
        $('#lbltitulo').text('Editar Producto');
    });

    // Mostrar Modal
    $('#modalprod').modal('show');
}

// Inicialización duplicada eliminada - el DataTable ya se inicializa arriba en $(document).ready





