<?php
/* Puerta de entrada del modulo Marcas.  (mismo criterio que Compras)

   Esta pagina se servia a cualquiera: sin sesion se veia el menu, el listado
   y el formulario. Va ANTES de cualquier salida, porque header() no puede
   redirigir si el navegador ya recibio HTML. Por eso tambien se quito la
   linea en blanco que estaba arriba del <?php: un salto de linea ya cuenta
   como salida. */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");
    exit;
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


 
<head>
<title>Veterinaria | MARCAS</title>
 <?php require_once("../html/head.php"); ?>
    <!-- jsvectormap css -->
    <link href="../../assets/libs/jsvectormap/css/jsvectormap.min.css" rel="stylesheet" type="text/css" />

    <!--Swiper slider css-->
    <link href="../../assets/libs/swiper/swiper-bundle.min.css" rel="stylesheet" type="text/css" />

    <!-- ============ Tailwind, fuentes y la hoja compartida ============
         El formulario usa clases tw- (tw-peer, peer-invalid:tw-block) y las
         pestanas .tab-compras, que viven en assets/css/compras.css. Sin esto
         los avisos de validacion no se ven y las pestanas salen como botones
         sueltos.

         El orden importa: primero el <script> del CDN, que crea el objeto
         global `tailwind`, y recien despues la config que le asigna
         tailwind.config. Al reves tira ReferenceError y se pierde el tema.

         Version fijada a proposito: sin numero la URL devuelve "la ultima" y
         la pantalla cambiaria sola. -->
    <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800;900&amp;display=swap" rel="stylesheet"/>
    <link href="https://fonts.googleapis.com/css2?family=Material+Symbols+Outlined:wght,FILL@100..700,0..1&amp;display=swap" rel="stylesheet"/>
    <script src="https://cdn.tailwindcss.com/3.4.16?plugins=forms,container-queries"></script>
    <script id="tailwind-config">
      tailwind.config = {
        prefix: 'tw-',
        darkMode: "class",
        theme: { extend: {
          colors: { "primary": "#197fe6", "background-light": "#f6f7f8", "background-dark": "#111921" },
          fontFamily: { "display": ["Inter", "sans-serif"] },
          borderRadius: {"DEFAULT": "0.25rem", "lg": "0.5rem", "xl": "0.75rem", "full": "9999px"},
        } },
      }
    </script>

    <!-- compras.css ya no es solo de Compras: tiene la regla que oculta los
         avisos hasta el primer intento de guardado, el estilo de las
         pestanas y los ajustes de DataTables. Conviene renombrarla a app.css
         cuando esten migrados los demas modulos. -->
    <link rel="stylesheet" href="../../assets/css/compras.css?v=<?php echo @filemtime(__DIR__ . "/../../assets/css/compras.css"); ?>"/>
                                            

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
                                <h4 class="mb-sm-0">MARCAS</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">MARCAS</li>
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
/* Cabeceras de la grilla principal.

   Este bloque abria SU PROPIA conexion con sqlsrv_connect y escribia la
   consulta a dbo.campos a mano. Ahora la consulta vive en el modelo y usa la
   conexion compartida, igual que en Compras: una sola conexion por request y
   una sola copia de la consulta.

   Tambien se fueron los dos die(print_r(sqlsrv_errors(), true)): con la base
   caida volcaban en pantalla el detalle interno del driver -servidor,
   usuario, estado ODBC- a cualquiera que abriera la pagina.

   Y se saco el echo "<!DOCTYPE html>" ... "<head>" ... "<body>" que estaba
   aca en el medio: esta pagina YA tiene doctype, head y body desde la linea
   1, asi que eso era un SEGUNDO DOCUMENTO HTML anidado adentro del primero.
   El navegador lo ignora -por eso no se notaba- pero era HTML invalido. El
   <style> que iba adentro ya esta en assets/css/compras.css.

   Los titulos salen de campos.nomcampver, igual que en Compras: son datos de
   la base, no texto de esta vista. */
require_once(__DIR__ . "/../../modelos/Marcas.php");
$cabeceras = (new Marcas())->get_cabeceras('marca');
?>
<div style="overflow-x:auto;">
<table id="tabla_datos" name="marca" class="display nowrap" style="width:100%">
<thead>
<tr>
    <th class="col-sel"><input type="checkbox" class="check-todas" title="Marcar todas"></th>
<?php foreach ($cabeceras as $texto) { ?>
    <th><?php echo htmlspecialchars($texto, ENT_QUOTES, 'UTF-8'); ?> </th>
<?php } ?>
</tr>
</thead>
</table>
</div>






                                                  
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
    <?php require_once("./formulario_marcas.php"); ?>
    <!-- Clases reutilizables: Listar.js (initTablaDatos) y Filtro.js
         (initFiltroTabla). Ambas deben cargarse ANTES de funciones_marcas.js
         y filtro_marcas.js. -->
    <?php
        /* Cache busting: sin esto el navegador sigue sirviendo la version
           vieja de los .js aunque el archivo ya cambio en disco. */
        $v_listar  = @filemtime(__DIR__ . "/../Clases/Listar.js");
        $v_clsfilt = @filemtime(__DIR__ . "/../Clases/Filtro.js");
        $v_func    = @filemtime(__DIR__ . "/funciones_marcas.js");
        $v_filtro  = @filemtime(__DIR__ . "/filtro_marcas.js");
    ?>
    <script src="../Clases/Listar.js?v=<?php echo $v_listar; ?>"></script>
    <script src="../Clases/Filtro.js?v=<?php echo $v_clsfilt; ?>"></script>
    <script src="funciones_marcas.js?v=<?php echo $v_func; ?>"></script>
    <script src="filtro_marcas.js?v=<?php echo $v_filtro; ?>"></script>
    <script src="../html/boton.js?v=<?php echo @filemtime(__DIR__ . '/../html/boton.js'); ?>"></script>
    <script src="../html/modulos.js?v=<?php echo @filemtime(__DIR__ . '/../html/modulos.js'); ?>"></script>
     

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>







