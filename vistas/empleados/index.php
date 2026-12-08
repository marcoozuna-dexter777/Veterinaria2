
<?php require_once("../../conexion/conexion.php");?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


 
<head>
<title>Veterinaria | Empleados</title>
 <?php require_once("../html/head.php"); ?>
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
                                <h4 class="mb-sm-0">EMPLEADOS</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">EMPLEADOS</li>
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


<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
<script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>
                                        
                                        
                                       <?php
// Conectar a SQL Server
$conn = conexion_sqlsrv();   /* usuario y contrasena en conexion/credenciales.php */

if($conn === false) {
    die(print_r(sqlsrv_errors(), true));
}

// Realizar la consulta
$sql = "SELECT dbo.campos.nomcampver
FROM     dbo.campos INNER JOIN
dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
WHERE  (dbo.tabla.nomtab = 'EMPLEADOS' and dbo.campos.estado='SI')
ORDER BY ISNULL(dbo.campos.orden, dbo.campos.codcamp), dbo.campos.codcamp";
/* El ORDER BY es el MISMO criterio que usa vistas/html/cabeceras.php. Sin el,
   el orden de los titulos queda librado al que devuelva el motor, y el dia
   que no coincida con el de las celdas los datos salen abajo del titulo
   equivocado sin ningun error. */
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
echo "<table id='tabla_datos' name='EMPLEADOS' class='display nowrap' style='width:100%'>";
echo "<thead><tr>";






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

/* Sin columnas de Editar ni Eliminar: se abre con clic en el nombre
   y la baja esta adentro del modal. */
echo "</tr>";
echo '</thead>';
echo '</table>';
echo "</div>";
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
<?php require_once("formulario_empleados.php"); ?>
<?php require_once("../html/footer.php"); ?>
    </div>
    <?php require_once("../html/js.php"); ?>
    <?php require_once("../html/filtro_tabla.php"); ?>
    <?php require_once("../html/filtro_modulos.php"); ?>
   
    <?php
    /* La fecha del archivo pegada a la URL. filemtime cambia sola al
       guardar, asi que el navegador pide el .js de nuevo cuando cambio y
       sigue usando el que tiene cuando no. Sin esto se pierde media tarde
       buscando en el codigo un error que ya estaba arreglado: lo que corre
       es el archivo viejo que el navegador guardo. */
    function v($archivo) {
        $ruta = __DIR__ . '/' . $archivo;
        return $archivo . (file_exists($ruta) ? '?v=' . filemtime($ruta) : '');
    }
    ?>
    <script src="<?php echo v('funciones_empleados.js'); ?>"></script>
    <script src="<?php echo v('filtro_empleados.js'); ?>"></script>
<!--<!-- ACA HABIA <script src="filtro_ciudad.js">, que en esta carpeta da 404.
     Sobraba: el filtro de esta pantalla es filtro_empleados.js y ya se carga
     mas arriba. Se saca el pedido muerto. -->-->
    <script src="<?php echo v('../html/boton.js'); ?>"></script>
    <?php /* modulos.js ya lo carga filtro_modulos.php, con su version
             pegada a la URL. Esta segunda etiqueta lo pedia otra vez y SIN
             version, asi que el navegador se quedaba con la copia vieja y
             un cambio en ese archivo no se veia nunca. Se saco. */ ?>
     

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>

