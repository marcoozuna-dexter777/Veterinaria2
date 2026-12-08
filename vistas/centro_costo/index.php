<?php
/* =========================================================================
   CENTROS DE COSTO - la pantalla

   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML.

   Esta pagina es la version corta del patron de Unidades de Medida. Las
   pantallas viejas arrastran ~970 lineas del "Theme Customizer" de la
   plantilla Velzon mas un bloque muerto de "Base Example" con gridjs, todo
   copiado y pegado pantalla por pantalla. Nada de eso hace falta, asi que
   aca no esta.
   ========================================================================= */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");
    exit;
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">

<head>
<title>Veterinaria | Centros de Costo</title>
<?php require_once("../html/head.php"); ?>
    <!-- compras.css ya no es solo de Compras: tiene el nowrap de los titulos
         de columna, el resaltado de la fila marcada y el ancho de la columna
         de seleccion. -->
    <link rel="stylesheet" href="../../assets/css/compras.css?v=<?php echo @filemtime(__DIR__ . "/../../assets/css/compras.css"); ?>"/>
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
</head>

<body>

    <div id="layout-wrapper">

<?php require_once("../html/header.php"); ?>

<?php require_once("../html/menu.php"); ?>

        <div class="main-content">

            <div class="page-content">
                <div class="container-fluid">

                    <!-- start page title -->
                    <div class="row">
                        <div class="col-12">
                            <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                                <h4 class="mb-sm-0">CENTROS DE COSTO</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">CENTROS DE COSTO</li>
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
                                <div class="card-body">

                                    <div id="contenedorTabla">
<?php
/* =========================================================================
   LOS TITULOS DE LA GRILLA

   Salen de dbo.campos, igual que las celdas, y por el MISMO procedimiento
   -buscar_cabeceras- que usa el listado. Si los titulos se leyeran con una
   consulta propia y las celdas con otra, bastaria con que ordenaran distinto
   para que las columnas quedaran corridas respecto de sus encabezados: es lo
   que pasaba en Ciudad.

   Aca NO se abre una conexion con sqlsrv_connect() como en las pantallas
   viejas. Esas abren la suya, la cierran con sqlsrv_close() y de paso se
   llevan puesta la conexion compartida de la pagina.
   ========================================================================= */
require_once("../../modelos/CentroCosto.php");

$cc_vista   = new CentroCosto();
$cabeceras  = array();
$error_grid = '';

try {
    $cabeceras = $cc_vista->get_cabeceras('centro_costo');
} catch (Exception $e) {
    error_log('[centro_costo] cabeceras: ' . $e->getMessage());
    $error_grid = 'No se pudieron leer las columnas de la grilla.';
}

if ($error_grid !== '' || count($cabeceras) === 0) {
    /* Sin cabeceras la grilla sale vacia y sin explicacion. Se dice que pasa
       y donde se arregla, en vez de dejar una tabla en blanco que parece que
       no hay datos cargados. */
    echo '<div class="alert alert-warning">'
       . 'La grilla todavia no esta configurada para esta pantalla. '
       . 'Se arregla en <strong>Configuracion &gt; Configuracion de Grillas</strong>, '
       . 'eligiendo la tabla <code>centro_costo</code>.'
       . '</div>';
} else {
    echo '<div style="overflow-x:auto;">';
    echo '<table id="tabla_datos" name="centro_costo" class="display nowrap" style="width:100%">';
    echo '<thead><tr>';
    echo '<th class="col-sel"><input type="checkbox" class="check-todas" title="Marcar todas"></th>';
    foreach ($cabeceras as $titulo) {
        echo '<th>' . htmlspecialchars($titulo, ENT_QUOTES, 'UTF-8') . '</th>';
    }
    echo '</tr></thead>';
    echo '</table>';
    echo '</div>';
}
?>
<!-- Listar.js escribe aca el "Total de registros: N". Sin este div esa
     linea no aparece en ningun lado. -->
<div id="totalRegistros"></div>

                                    </div>

                                </div>
                            </div>
                        </div><!--end col-->
                    </div><!--end row-->

                </div>
                <!-- container-fluid -->
            </div>
            <!-- End Page-content -->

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

<?php require_once("../html/footer.php"); ?>

    <?php require_once("../html/js.php"); ?>
    <script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>
    <?php require_once("./formulario_centro_costo.php"); ?>

    <?php
    /* El ?v=filemtime es contra el cache del navegador: cambia solo cuando el
       archivo cambia, asi que el cache sigue sirviendo mientras no toques
       nada. Sin esto, una pantalla nueva corre el js viejo. */
    $v_listar = @filemtime(__DIR__ . "/../Clases/Listar.js");
    $v_func   = @filemtime(__DIR__ . "/funciones_centro_costo.js");
    ?>
<!-- Listar.js va ANTES del js del modulo: funciones_centro_costo.js llama a
     initTablaDatos, que vive ahi.

     NO se carga Filtro.js. El filtro por columna necesita su propio par
     filtrarN/borrarN en compartidos/funciones2.php, numerado a mano por
     modulo; para un catalogo de cuatro filas no tiene sentido inventar uno
     mas. El buscador del navegador alcanza, y Opciones sigue exportando. -->
<script src="../Clases/Listar.js?v=<?php echo $v_listar; ?>"></script>
<script src="funciones_centro_costo.js?v=<?php echo $v_func; ?>"></script>
<script src="../html/boton.js?v=<?php echo @filemtime(__DIR__ . '/../html/boton.js'); ?>"></script>
<script src="../html/modulos.js?v=<?php echo @filemtime(__DIR__ . "/../html/modulos.js"); ?>"></script>

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>
