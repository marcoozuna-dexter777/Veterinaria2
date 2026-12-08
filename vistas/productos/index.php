<?php
/* Puerta de entrada del modulo Productos.  (punto 3, el mismo de Compras)

   Esta pagina se servia a cualquiera: no habia un solo isset() de sesion ni
   aca ni en los includes de vistas/html. Sin haber iniciado sesion se veia el
   menu, el listado de productos y el formulario entero con los combos ya
   cargados de marcas, tipos, unidades e impuestos. Encima header.php imprime
   $_SESSION["nomemp"] sin comprobar nada, asi que la pagina salia salpicada
   de warnings de PHP con rutas del servidor.

   Va ANTES de cualquier salida, porque header() no puede redirigir si el
   navegador ya recibio HTML. Por eso tambien se quito la linea en blanco que
   estaba arriba del <?php: un solo salto de linea ya cuenta como salida. */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");   // el login vive en la raiz
    exit;
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


 
<head>
<title>Veterinaria | Productos</title>
 <?php require_once("../html/head.php"); ?>
    <!-- jsvectormap css -->
    <link href="../../assets/libs/jsvectormap/css/jsvectormap.min.css" rel="stylesheet" type="text/css" />

    <!--Swiper slider css-->
    <link href="../../assets/libs/swiper/swiper-bundle.min.css" rel="stylesheet" type="text/css" />
     <link rel="stylesheet" href="https://cdn.datatables.net/fixedcolumns/4.3.0/css/fixedColumns.dataTables.min.css">
<script src="https://cdn.datatables.net/fixedcolumns/4.3.0/js/dataTables.fixedColumns.min.js"></script>                                 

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
                                <h4 class="mb-sm-0">PRODUCTOS</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">PRODUCTOS</li>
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
/* LOS TITULOS DE LA GRILLA

   Esta consulta pedia estado='SI' AND visible='SI', y las dos cosas NO
   significan lo mismo:

     estado  = la columna SE VE EN LA GRILLA
     visible = el campo SE VE EN "Insertar Campos"

   Productos tiene campos con estado='SI' y visible='NO' -se ven en la
   grilla pero no se pueden sacar desde Insertar Campos-. Con el filtro de
   mas, esos campos NO imprimian su <th>, pero el SELECT de op=listar si
   mandaba su dato. DataTables mapea los datos POR POSICION, asi que desde
   ahi en adelante cada valor caia bajo el titulo de la columna anterior:
   por eso en ESTADO no habia nada y "En Progreso" aparecia bajo FECHA BAJA.

   Y faltaba el ORDER BY. Sin el, SQL Server no garantiza ningun orden, asi
   que los titulos podian salir en un orden distinto del de los datos sin
   que nadie tocara nada. El criterio es el mismo que usa el resto del
   sistema: ISNULL(orden, codcamp), codcamp. */
$sql = "SELECT dbo.campos.nomcampver
FROM     dbo.campos INNER JOIN
dbo.tabla ON dbo.campos.codtab = dbo.tabla.codtab
WHERE  (dbo.tabla.nomtab = 'PRODUCTOS' and dbo.campos.estado='SI')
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
   /* ====== Ajustes generales de la tabla ====== */
table { 
    width: 100%; 
}
th, td { 
    padding: 8px; 
    text-align: left; 
    position: relative; 
}
#tabla_datos th {
    white-space: nowrap;   /* Evita saltos de línea */
    width: auto;           /* Ajusta al contenido */
}

/* ====== Dropdown personalizado en la tabla ====== */
.dropdown-content { 
    display: none; 
    position: absolute; 
    background-color: #f9f9f9; 
    min-width: 200px; 
    box-shadow: 0px 8px 16px rgba(0,0,0,0.2); 
    padding: 10px; 
    z-index: 1000; 
}
th.active .dropdown-content { 
    display: block; 
}
th .dropdown-content input[type='text'], 
th .dropdown-content button { 
    width: 100%; 
    padding: 5px; 
    margin-top: 5px; 
}

/* ====== Botones ====== */
button {
    border: none; 
    padding: 10px 40px; 
}

/* ====== Submenús ====== */
.dropdown-submenu { 
    position: relative; 
}
.dropdown-submenu > .dropdown-menu { 
    top: 0; 
    left: 100%; 
    margin-top: -1px; 
    display: none; 
    position: absolute; 
}
.dropdown-submenu:hover > .dropdown-menu { 
    display: block; 
}

/* ====== Asegurar que no se mezclen con Bootstrap ====== */
.dt-buttons .dropdown-menu {
    font-size: 14px;
    z-index: 1050; /* más alto que la tabla */
}


    </style>";
echo "</head>";
echo "<body>";
echo "<div style='overflow-x:auto;'>";
echo "<table id='tabla_datos' name='PRODUCTOS' class='display nowrap' style='width:100%'>";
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

/* Se quitaron los <th> de Editar y Eliminar: la grilla ya no trae esos dos
   botones por fila. El producto se abre haciendo clic en su CODIGO y la baja
   esta adentro del modal, igual que en el resto del sistema. Los <th> tienen
   que ser exactamente tantos como las celdas que manda el JSON -DataTables
   mapea por posicion-, asi que si alguna vez vuelven los botones, estas dos
   lineas vuelven con ellos. */ 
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
<div id="totalRegistros">                                   
    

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
    <?php require_once("./formulario_productos.php"); ?>
    <?php
    /* La fecha del archivo pegada a la URL. filemtime cambia sola al
       guardar, asi que el navegador pide el .js de nuevo cuando cambio y
       sigue usando el que tiene cuando no. Sin esto, un arreglo en el JS no
       se ve hasta que alguien limpia el cache a mano. */
    function v($archivo) {
        $ruta = __DIR__ . '/' . $archivo;
        return $archivo . (file_exists($ruta) ? '?v=' . filemtime($ruta) : '');
    }
    ?>
    <script src="<?php echo v('funciones_productos.js'); ?>"></script>
    <script src="<?php echo v('filtro_productos.js'); ?>"></script>
    <script src="<?php echo v('../html/boton.js'); ?>"></script>
    <?php /* modulos.js ya lo carga filtro_modulos.php con su version. Esta
             segunda etiqueta lo volvia a pedir SIN version, y el navegador
             se quedaba con la copia vieja. Se saco. */ ?>
<div id="scrollBarFixed">
    <div id="scrollBarInner"></div>
</div>
    
</body>

</html>

