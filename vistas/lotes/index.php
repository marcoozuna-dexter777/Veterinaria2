
<?php require_once("../../conexion/conexion.php");?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


 
<head>
<title>Veterinaria | LOTES DE PRODUCTOS</title>
 <?php require_once("../html/head.php"); ?>
    <!-- compras.css ya no es solo de Compras: tiene el nowrap de los titulos
         de columna, el resaltado de la fila marcada y el ancho de la columna
         de seleccion.

         Va aca, dentro del <head> real de la pagina. Ojo: mas abajo hay un
         echo "<head>"..."</head>" que pertenece a un SEGUNDO documento HTML
         anidado dentro de este -herencia del bloque que arma las cabeceras-;
         ese no es el head de la pagina. -->
    <link rel="stylesheet" href="../../assets/css/compras.css?v=<?php echo @filemtime(__DIR__ . "/../../assets/css/compras.css"); ?>"/>

    <!-- jsvectormap css -->
    <link href="../../assets/libs/jsvectormap/css/jsvectormap.min.css" rel="stylesheet" type="text/css" />

    <!--Swiper slider css-->
    <link href="../../assets/libs/swiper/swiper-bundle.min.css" rel="stylesheet" type="text/css" />
                                            

<body>

    <div id="layout-wrapper">

 <?php require_once("../html/header.php"); ?>


        <!-- ========== App Menu ========== -->
  
<?php require_once("../html/menu.php"); ?>
        <!-- ============================================================== -->
        <!-- Start right Content here -->
        <!-- ============================================================== -->
     

        
        <div class="main-content">

            <div class="page-content">
                <div class="container-fluid">

                    <!-- start page title -->
                    <div class="row">
                        <div class="col-12">
                            <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                                <h4 class="mb-sm-0">LOTES DE PRODUCTOS</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">LOTES DE PRODUCTOS</li>
                                    </ol>
                                </div>

                            </div>
                        </div>
                    </div>
                    <!-- end page title -->
                  <div class="row">
                        <div class="col-lg-12">
                            <div class="card">
                                <div class="card-header">
 <button type="button" id="btnnuevo" class="btn btn-primary btn-label waves-effect waves-light rounded-pill"><i class="ri-user-smile-line label-icon align-middle rounded-pill fs-16 me-2"></i> Nuevo Registro</button>
 
                                </div>
                                <div class="card-header">

                                </div>
                                <div class="card-body">
 

                                    <div id="contenedorTabla">
<!-- ACA HABIA UN SEGUNDO <script src="../html/boton.js">, pegado por error DENTRO
     de <div id="contenedorTabla">. El mismo archivo ya se carga mas abajo, junto
     con los demas scripts de la pantalla, asi que este sobraba. -->


<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
<script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>



                                        
                                       <?php
// Conectar a SQL Server
$conn = conexion_sqlsrv();   /* usuario y contrasena en conexion/credenciales.php */

if($conn === false) {
    die(print_r(sqlsrv_errors(), true));
}

// Realizar la consulta
/* LOS TITULOS DE LA GRILLA

   Faltaba el ORDER BY. Sin el, SQL Server no garantiza ningun orden, asi
   que los titulos podian salir en un orden y los datos en otro: paso
   apenas se le agregaron columnas a esta grilla -NUMERO DE LOTE aparecia
   como ultimo titulo y sus datos salian en la segunda columna-. DataTables
   mapea los datos POR POSICION, asi que basta eso para que todo quede
   corrido.

   El criterio es el mismo que usa dbo.listar y el resto del sistema:
   ISNULL(orden, codcamp), codcamp. Los dos lados tienen que ordenar igual. */
$sql = "SELECT dbo.campos.nomcampver
FROM     dbo.campos INNER JOIN
dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
WHERE  (dbo.tabla.nomtab = 'lote_productos' and dbo.campos.estado='SI')
ORDER BY ISNULL(dbo.campos.orden, dbo.campos.codcamp), dbo.campos.codcamp";
$stmt = sqlsrv_query($conn, $sql);

if($stmt === false) {
    die(print_r(sqlsrv_errors(), true));
}
// Generar la tabla HTML con solo las cabeceras
echo "<!DOCTYPE html>";
echo "<html>";
echo "<head>";
echo "<style>
        table { width: 100%; }
        th, td { padding: 8px; text-align: left; position: relative; }
        .dropdown-content { display: none; position: absolute; background-color: #f9f9f9; min-width: 200px; box-shadow: 0px 8px 16px 0px rgba(0,0,0,0.2); padding: 10px; z-index: 1000; }
        th.active .dropdown-content { display: block; }
        th .dropdown-content input[type='text'], th .dropdown-content button { width: 100%; padding: 5px; margin-top: 5px; }
        button {
    border: none; /* Quita los bordes */
    padding: 10px 40px; /* Ajusta el tamaño de los botones */
}
    </style>";
echo "</head>";
echo "<body>";
echo "<div style='overflow-x:auto;'>";
echo "<table id='tabla_datos' name='lote_productos' class='display nowrap' style='width:100%'>";
echo "<thead><tr>";
echo '<th class="col-sel"><input type="checkbox" class="check-todas" title="Marcar todas"></th>';






$results = array();
while($row = sqlsrv_fetch_array($stmt, SQLSRV_FETCH_ASSOC)) {
    $results[] = $row;
}

// Crear cabeceras de columna con los resultados
foreach ($results as $row) {
    
    foreach ($row as $value) {
        echo "<th>";
        echo htmlspecialchars($value) . " ";     
 echo  "</th>";
    }

}

/* Aca se agregaban <th>Editar</th> y <th>Eliminar</th>.
   Se sacaron: se abre un registro desde el enlace del codigo y se
   borra desde el boton Eliminar del formulario, como en Compras. */ 
echo "</tr>";
echo '</thead>';
echo '</table>';
echo "</div>";
?>
<!-- Listar.js escribe aca el "Total de registros: N". Sin este div esa
     linea no aparece en ningun lado. -->
<div id="totalRegistros"></div>
<?php
echo "</body>";
echo "</html>";


sqlsrv_free_stmt($stmt);
sqlsrv_close($conn);
?>    






                                                  
</div>
                                   
    

                                </div>
                            </div>
                        </div><!--end col-->
                    </div><!--end row-->
                    
                    
                    
                    
                    
                    
                </div>
                <!-- container-fluid -->
            </div>
            <!-- End Page-content -->

            <?php /* ACA ESTABA EL CREDITO DE LA PLANTILLA de administracion sobre la
                     que esta armado el sistema: su nombre a la izquierda y "disenado y
                     desarrollado por" su autor a la derecha. Venia con la plantilla y se
                     copio a las 44 pantallas que tienen pie. No es del sistema.

                     El ano salia de <script>document.write(new Date().getFullYear())
                     </script>, o sea del reloj de la computadora del que mira. Ahora sale
                     de date('Y') en PHP, que es el reloj del servidor: uno solo para
                     todos y no se puede equivocar. De paso, un <script> menos. */ ?>
            <footer class="footer">
                <div class="container-fluid">
                    <div class="row">
                        <div class="col-sm-12">
                            <?php echo date('Y'); ?> &copy; Veterinaria.
                        </div>
                    </div>
                </div>
            </footer>
        </div>
        <!-- end main content-->

    </div>
    <!-- END layout-wrapper -->



    <!--start back-to-top-->
    <button onclick="topFunction()" class="btn btn-danger btn-icon" id="back-to-top">
        <i class="ri-arrow-up-line"></i>
    </button>
    <!--end back-to-top-->

    <!--preloader-->
    <div id="preloader">
        <div id="status">
            <div class="spinner-border text-primary avatar-sm" role="status">
                <span class="visually-hidden">Loading...</span>
            </div>
        </div>
    </div>

    
    <?php /* Aca estaba el Theme Customizer de la plantilla Velzon: el panel
             de personalizacion -disposicion, 11 temas, modo oscuro, colores,
             tamanos e imagenes de fondo- y el engranaje que lo abria.

             Por que se saco:
               - se guardaba en sessionStorage, asi que se perdia al cerrar el
                 navegador y no viajaba con el usuario a otra computadora: no
                 era una preferencia, era un cambio que duraba una sesion;
               - no estaba en las pantallas nuevas, con lo cual desde ellas se
                 veia el efecto pero no habia como deshacerlo;
               - una de sus opciones escondia el menu lateral ENTERO, y para
                 recuperarlo habia que volver a este panel;
               - varios temas cambian el azul que los modales nuevos tienen
                 escrito a mano, y el sistema quedaba en dos colores.

             Adentro venia ademas un bloque muerto de ejemplo de la plantilla
             (gridjs, "Base Example") que no mostraba nada.

             Sacado el 2026-12-07. El comentario va en PHP y no en HTML
             porque un comentario de HTML viaja enterito al navegador. */ ?>
<?php require_once("../html/footer.php"); ?>
    </div>
    <?php require_once("../html/js.php"); ?>
    <?php require_once("../html/filtro_tabla.php"); ?>
    <?php require_once("../html/filtro_modulos.php"); ?>
    <?php require_once("./formulario_lotes.php"); ?>
    <?php $v_listar = @filemtime(__DIR__ . "/../Clases/Listar.js");
      $v_filtro = @filemtime(__DIR__ . "/../Clases/Filtro.js");
      /* Los dos .js del modulo iban SIN ?v=: el navegador se quedaba con la
         copia vieja en cache aunque el archivo ya hubiera cambiado en disco, y
         una pagina nueva terminaba corriendo el js de antes. filemtime cambia
         solo cuando el archivo cambia, asi que el cache sigue sirviendo
         mientras no toques nada. */
      $v_func   = @filemtime(__DIR__ . "/funciones_lotes.js");
      $v_filmod = @filemtime(__DIR__ . "/filtro_lotes.js"); ?>
<!-- Las dos clases reutilizables. Van ANTES de los scripts del modulo:
     funciones_*.js llama a initTablaDatos y filtro_*.js a initFiltroTabla.
     El ?v=filemtime es contra el cache del navegador. -->
<script src="../Clases/Listar.js?v=<?php echo $v_listar; ?>"></script>
<script src="../Clases/Filtro.js?v=<?php echo $v_filtro; ?>"></script>
<script src="funciones_lotes.js?v=<?php echo $v_func; ?>"></script>
    <script src="filtro_lotes.js?v=<?php echo $v_filmod; ?>"></script>
    <script src="../html/boton.js?v=<?php echo @filemtime(__DIR__ . '/../html/boton.js'); ?>"></script>
       <script src="../html/modulos.js?v=<?php echo @filemtime(__DIR__ . "/../html/modulos.js"); ?>"></script>
     

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>


