
    <div id="modalpermiso" class="modal fade" tabindex="-1" aria-labelledby="myModalLabel" style="display: none;">
    <div class="modal-dialog">
        <div class="modal-content">
            <div class="modal-header">
                <h5 class="modal-title">Campos Visibles</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Close"> </button>
            </div>

            <div class="modal-body">
                <table id="permisos_data" class="table table-bordered dt-responsive nowrap table-striped align-middle" style="width:100%">
                    <thead>
                        <tr>
                            <th>Campos</th>
                            <th></th>
                        </tr>
                    </thead>
                    <tbody>

                    </tbody>
                </table>
            </div>

            <div class="modal-footer">
                <button type="reset" class="btn btn-light" data-bs-dismiss="modal" id="btnRefrescar">Cerrar</button>
            </div>
        </div>
    </div>
</div>
       <script>
        // Variable global para indicar que estamos en el contexto de modulos
        window.esModulos = true;

        /* Aca quedaban sueltos un window.location.reload() y una llave de
           cierre sin funcion, resto de una funcion borrada a medias. La llave
           hacia que el navegador tirara "Uncaught SyntaxError: Unexpected
           token '}'" y descartara TODO este bloque <script>, asi que
           agregarScripts() y destruir() no existian en ninguna pagina. */

        function agregarScripts() {
               var tablas = document.getElementById('tabla_datos');
    var tabla = tablas.getAttribute('name');
    tabla = tabla.toUpperCase();
    /* Aca habia un alert(tabla) suelto, resto de depuracion: cortaba la
       pagina con un cartel del navegador en cada llamada. */
  switch (tabla) {
      case "USUARIOS":
       var script1 = document.createElement("script");
            script1.src = "../usuarios/funciones3.js";
            document.body.appendChild(script1);

            var script2 = document.createElement("script");
            script2.src = "../usuarios/funcciones_usuario.js";
            document.body.appendChild(script2);

       break;
       case "ROLES":
       var script1 = document.createElement("script");
            script1.src = "../rol/funciones_rol.js";
            document.body.appendChild(script1);

            var script2 = document.createElement("script");
            script2.src = "../rol/funcionesfiltro.js";
            document.body.appendChild(script2);
       break;
       case "TIPODEPRODUCTO":
       var script1 = document.createElement("script");
            script1.src = "../tipoproducto/funcionestipo.js";
            document.body.appendChild(script1);

            var script2 = document.createElement("script");
            script2.src = "../tipoproducto/filtrotipo.js";
            document.body.appendChild(script2);
       break;
       case "DEPARTAMENTOS":
       var script1 = document.createElement("script");
            script1.src = "../departamentos/filtrodepartamentos.js";
            document.body.appendChild(script1);

            var script2 = document.createElement("script");
            script2.src = "../departamentos/funcionesdepartamentos.js";
            document.body.appendChild(script2);
       break;
        case "DISTRITOS":
       var script1 = document.createElement("script");
            script1.src = "../distritos/funciones_disitritos.js";
            document.body.appendChild(script1);

            var script2 = document.createElement("script");
            script2.src = "../distritos/filtro_distritos.js";
            document.body.appendChild(script2);
       break;
       case "CIUDAD":
       var script1 = document.createElement("script");
            script1.src = "../ciudad/funciones_ciudad.js";
            document.body.appendChild(script1);

            var script2 = document.createElement("script");
            script2.src = "../ciudad/filtro_ciudad.js";
            document.body.appendChild(script2);
       break;
        case "PROVEEDORES":
       var script1 = document.createElement("script");
            script1.src = "../proveedor/funciones_proveedor.js";
            document.body.appendChild(script1);

            var script2 = document.createElement("script");
            script2.src = "../proveedor/filtro_proveedor.js";
            document.body.appendChild(script2);
       break;
        case "PRODUCTOS":
       var script1 = document.createElement("script");
            script1.src = "../productos/funciones_productos.js";
            document.body.appendChild(script1);

            var script2 = document.createElement("script");
            script2.src = "../productos/filtro_productos.js";
            document.body.appendChild(script2);
       break;
//       case "PRODUCTOS":
//       var script1 = document.createElement("script");
//            script1.src = "../produ/funciones_prod.js";
//            document.body.appendChild(script1);
//
//            var script2 = document.createElement("script");
//            script2.src = "../produ/filtro_prod.js";
//            document.body.appendChild(script2);
//       break;
  }
           
        }
 function destruir() {
            if ($.fn.DataTable.isDataTable('#tabla_datos')) {
                $('#tabla_datos').DataTable().destroy();
            }
        }

    </script>
    <script src="../html/modulos.js?v=<?php echo @filemtime(__DIR__ . "/modulos.js"); ?>"></script>
   
   