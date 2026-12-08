
<?php require_once("../../conexion/conexion.php");?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


 
<head>
<title>Veterinaria | PROVEEDOR</title>
 <?php require_once("../html/head.php"); ?>
    <!-- compras.css ya no es solo de Compras: tiene el nowrap de los titulos
         de columna, el resaltado de la fila marcada y el ancho de la columna
         de seleccion.

         Va aca, dentro del <head> real de la pagina. Ojo: mas abajo hay un
         echo "<head>"..."</head>" que pertenece a un SEGUNDO documento HTML
         anidado dentro de este -herencia del bloque que arma las cabeceras-;
         ese no es el head de la pagina. -->
    <link rel="stylesheet" href="../../assets/css/compras.css?v=<?php echo @filemtime(__DIR__ . "/../../assets/css/compras.css"); ?>"/>


    <!-- ============ Tailwind, fuentes y los iconos ============
         ESTO FALTABA, Y ES LO QUE HACIA QUE EL FORMULARIO SE VIERA MAL.

         El modal usa clases con prefijo tw- para todo: el ancho
         (tw-max-w-5xl), la grilla de campos (tw-grid tw-grid-cols-4), la
         columna de cada campo (tw-flex tw-flex-col) y los avisos de
         validacion (tw-peer, peer-invalid:tw-block). Sin el CDN de Tailwind
         esas clases NO EXISTEN, asi que el navegador las ignora una por una y
         el resultado es lo que se veia: el modal angosto de siempre, todos
         los campos apilados en una sola columna, la etiqueta pegada al lado
         del recuadro y los avisos rojos que nunca aparecen.

         Los <span class="material-symbols-outlined">description</span> de las
         pestanas son LIGADURAS: la fuente convierte la palabra "description"
         en el dibujo. Sin la fuente cargada no hay ligadura y queda la
         palabra escrita, que es el "descriptionInformación General" que se
         veia en la pestana.

         Marcas y Compras ya tenian este bloque; Proveedores, Impuestos y
         Monedas no. Por eso alla se veia bien y aca no.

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
                                <h4 class="mb-sm-0">PROVEEDORES</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">PROVEEDORES</li>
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

   Este bloque abria SU PROPIA conexion con conexion_sqlsrv() y escribia la
   consulta a dbo.campos a mano. Ahora la consulta vive en el procedimiento
   buscar_cabeceras y aca solo se llama al modelo, igual que en Compras y
   Marcas: una sola conexion por request y una sola copia de la consulta.

   Ademas la consulta que estaba aca NO tenia ORDER BY. Sin orden explicito
   SQL Server devuelve las filas en el orden que le conviene, y los titulos
   pueden salir en un orden distinto al de las celdas, que las ordena listar.
   Es exactamente lo que pasaba en Ciudad. buscar_cabeceras ordena por
   codcamp, igual que listar.

   Tambien se fueron los dos die(print_r(sqlsrv_errors(), true)): con la base
   caida volcaban en pantalla el detalle interno del driver -servidor,
   usuario, estado ODBC- a cualquiera que abriera la pagina.

   Y se saco el echo "<!DOCTYPE html>" ... "<head>" ... "<body>" que estaba en
   el medio: esta pagina YA tiene doctype, head y body desde la linea 1, asi
   que eso era un SEGUNDO DOCUMENTO HTML anidado adentro del primero. El
   navegador lo ignora -por eso no se notaba- pero era HTML invalido. El
   <style> que iba adentro ya esta en assets/css/compras.css; de ahi sale
   tambien el white-space:nowrap que evita que "CODIGO PROVEEDOR" se parta en
   dos renglones. */
require_once(__DIR__ . "/../../modelos/Proveedor.php");
$cabeceras = (new Proveedor())->get_cabeceras('PROVEEDORES');
?>
<div style="overflow-x:auto;">
<table id="tabla_datos" name="PROVEEDORES" class="display nowrap" style="width:100%">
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

<!-- Listar.js escribe aca el "Total de registros: N". Sin este div esa linea
     no aparece en ningun lado. -->
<div id="totalRegistros"></div>
<?php
/* Aca iban sqlsrv_free_stmt($stmt) y sqlsrv_close($conn), que cerraban la
   conexion suelta de arriba. Ya no hay conexion suelta que cerrar: la del
   modelo la administra conexion/conexion.php, una sola para todo el request.
   Dejarlos era un fatal esperando, porque $stmt y $conn ya no existen. */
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
    <?php require_once("./formulario_proveedor.php"); ?>
    <?php $v_listar = @filemtime(__DIR__ . "/../Clases/Listar.js");
      $v_filtro = @filemtime(__DIR__ . "/../Clases/Filtro.js"); ?>
<!-- Las dos clases reutilizables. Van ANTES de los scripts del modulo:
     funciones_*.js llama a initTablaDatos y filtro_*.js a initFiltroTabla.
     El ?v=filemtime es contra el cache del navegador. -->
<script src="../Clases/Listar.js?v=<?php echo $v_listar; ?>"></script>
<script src="../Clases/Filtro.js?v=<?php echo $v_filtro; ?>"></script>
<script src="funciones_proveedor.js?v=<?php echo @filemtime(__DIR__ . '/funciones_proveedor.js'); ?>"></script>
    <script src="filtro_proveedor.js?v=<?php echo @filemtime(__DIR__ . '/filtro_proveedor.js'); ?>"></script>
    <script src="../html/boton.js?v=<?php echo @filemtime(__DIR__ . '/../html/boton.js'); ?>"></script>
       <script src="../html/modulos.js?v=<?php echo @filemtime(__DIR__ . '/../html/modulos.js'); ?>"></script>
     

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>

