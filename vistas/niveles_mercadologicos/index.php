<?php
/* Puerta de entrada de NIVELES MERCADOLOGICOS.

   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML. */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");
    exit;
}

if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">

<head>
<title>Veterinaria | Niveles Mercadológicos</title>
<?php require_once("../html/head.php"); ?>

<link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/jstree/3.3.12/themes/default/style.min.css"/>

<style>
  /* El arbol.

     Alto fijo con scroll propio: con un catalogo grande, dejarlo crecer
     empuja los botones fuera de la pantalla y hay que bajar hasta el final
     para apretar "Nuevo". */
  #arbol_niveles { max-height: 62vh; overflow: auto; padding: .5rem .25rem; }

  /* El chip que dice de que nivel es cada nodo. En cinco escalones, a
     simple vista no se distingue un conjunto de un grupo. */
  .nv-chip { display: inline-block; margin-left: .4rem; padding: 0 .4rem;
      font-size: .68rem; font-weight: 600; line-height: 1.5;
      color: #405189; background: #eef1f8; border-radius: 4px;
      text-transform: uppercase; letter-spacing: .03em; vertical-align: middle; }
  .nv-chip-baja { color: #b42318; background: #fee4e2; }

  /* Lo dado de baja se ve, en gris. Lo que se anula se tiene que poder ver:
     esconderlo deja al usuario sin forma de reactivarlo. */
  .nv-de-baja > .jstree-anchor { opacity: .55; text-decoration: line-through; }

  .nv-barra { display: flex; gap: .5rem; align-items: center; flex-wrap: wrap; }
  .nv-barra .form-control { max-width: 280px; }
  .nv-contador { font-size: .8rem; color: #667085; }
</style>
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
                                <h4 class="mb-sm-0">NIVELES MERCADOLÓGICOS</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">NIVELES MERCADOLÓGICOS</li>
                                    </ol>
                                </div>

                            </div>
                        </div>
                    </div>
                    <!-- end page title -->

                    <div class="row">
                        <div class="col-12">

                            <div class="card">
                                <div class="card-header">
                                    <div class="nv-barra">
                                        <button type="button" class="btn btn-primary" id="btnnuevo">
                                            <i class="ri-add-line align-bottom me-1"></i> Nuevo
                                        </button>
                                        <button type="button" class="btn btn-light" id="btneditar">
                                            <i class="ri-pencil-line align-bottom me-1"></i> Editar
                                        </button>

                                        <input type="text" class="form-control" id="nv_buscar"
                                               placeholder="Buscar en el árbol…"/>

                                        <button type="button" class="btn btn-light btn-sm" id="nv_expandir">Expandir todo</button>
                                        <button type="button" class="btn btn-light btn-sm" id="nv_contraer">Contraer todo</button>

                                        <span class="nv-contador ms-auto">
                                            <span id="nv_total">0</span> niveles
                                        </span>
                                    </div>
                                </div>

                                <div class="card-body">
                                    <p class="text-muted small mb-3">
                                        Familia → Categoría → Conjunto → Grupo → Sub. Es la clasificación
                                        que después se le asigna a cada producto.
                                        Doble clic en un nivel para editarlo.
                                    </p>

                                    <div id="arbol_niveles"></div>
                                </div>
                            </div>

                        </div>
                    </div>

                </div>
                <!-- container-fluid -->
            </div>
            <!-- End Page-content -->

<?php require_once("../html/footer.php"); ?>
    </div>

    <?php require_once("../html/js.php"); ?>

    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
    <script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>
    <script src="https://cdnjs.cloudflare.com/ajax/libs/jstree/3.3.12/jstree.min.js"></script>

    <?php require_once("./formulario_nivel.php"); ?>

    <?php
    /* El ?v= con la fecha del archivo es lo que evita tener que explicarle a
       nadie que haga Ctrl+F5: cuando el archivo cambia, cambia la URL y el
       navegador lo vuelve a bajar solo. */
    $v_func   = @filemtime(__DIR__ . "/funciones_niveles.js");
    $v_defec  = @filemtime(__DIR__ . "/../html/estado_defecto.js");
    $v_boton  = @filemtime(__DIR__ . "/../html/boton.js");
    ?>
    <script src="../html/estado_defecto.js?v=<?php echo $v_defec; ?>"></script>
    <script src="funciones_niveles.js?v=<?php echo $v_func; ?>"></script>
    <script src="../html/boton.js?v=<?php echo $v_boton; ?>"></script>

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     el arbol se queda vacio para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>
</html>
