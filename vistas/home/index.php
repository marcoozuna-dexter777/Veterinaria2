<?php require_once("../../conexion/conexion.php");?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


<head>

  <meta charset="utf-8" />
    <title>Inicio | Veterinaria</title>
 <?php require_once("../html/head.php"); ?>
        <link href="../../assets/libs/jsvectormap/css/jsvectormap.min.css" rel="stylesheet" type="text/css" />

    <!--Swiper slider css-->
    <link href="../../assets/libs/swiper/swiper-bundle.min.css" rel="stylesheet" type="text/css" />
</head>

<body>

    <!-- Begin page -->
    <div id="layout-wrapper">

 <?php require_once("../html/header.php"); ?>

<?php /* ACA ESTABA "removeNotificationModal", un modal de la plantilla, en
         ingles ("Are you sure ?", "Yes, Delete It!"), para borrar una
         notificacion de ejemplo. Esta pantalla era la unica que lo tenia y
         nada lo abria nunca. El sistema tiene sus propias notificaciones en
         vistas/html/notificaciones.php. */ ?>
        <!-- ========== App Menu ========== -->
<?php require_once("../html/menu.php"); ?>
        <!-- Left Sidebar End -->
        <!-- Vertical Overlay-->
        <div class="vertical-overlay"></div>

        <!-- ============================================================== -->
        <!-- Start right Content here -->
        <!-- ============================================================== -->
        <div class="main-content">

   
                    </div>

    
            <!-- End Page-content -->


     
    <!-- END layout-wrapper -->



    <!--start back-to-top-->
 
    <!--end back-to-top-->

    <!--preloader-->


    <!-- Theme Settings -->
  
       <?php require_once("../html/footer.php"); ?>
    

    <!-- JAVASCRIPT -->
   <?php require_once("../html/js.php"); ?>
</body>


</html>