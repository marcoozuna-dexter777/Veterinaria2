<?php
/* Puerta de entrada de LIBROS FISCALES.

   El bloque de sesion va ANTES de cualquier salida: header() no puede
   redirigir si el navegador ya recibio HTML. */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");   // el login vive en la raiz
    exit;
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">

<head>
<title>Veterinaria | Libros Fiscales</title>
<?php require_once("../html/head.php"); ?>
<style>
  /* ====== POR QUE ESTA PANTALLA NO USA DataTables ======

     Es un informe, no una grilla de mantenimiento. No hay nada que editar ni
     que filtrar por columna, los periodos son mensuales -decenas de filas, no
     miles- y los totales los calcula SQL Server. Con DataTables habria que
     registrar la tabla en dbo.campos, pelear con el paginado para que los
     totales no mientan y arrastrar el plugin de exportacion. Una tabla a
     secas, con todas las filas a la vista, es exactamente lo que hace falta.

     La exportacion se arma en JavaScript con los datos que ya estan en
     memoria, asi que baja el libro COMPLETO y no la pagina que se ve. */

  #lf_wrap table { font-size: .82rem; }
  #lf_wrap td.num, #lf_wrap th.num { text-align: right; white-space: nowrap; }
  #lf_wrap tfoot td { font-weight: 600; border-top: 2px solid #adb5bd; }
  #lf_wrap tbody tr.anulada td { color: #adb5bd; }

  /* El numero tachado de una fila anulada tiene que leerse igual de bien que
     el resto: lo que esta tachado es el documento, no el dato. Y el tachado
     del padre no se puede quitar desde el hijo -text-decoration se hereda y
     no se cancela-, solo lo esquiva una caja inline-block. Es el mismo error
     que cometi tres veces en este proyecto. */
  #lf_wrap tbody tr.anulada .numero-doc { text-decoration: line-through; }
  #lf_wrap tbody tr.no-computa td { background: #fff8e1; }

  #lf_wrap .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.7rem 1rem; height:100%; }
  #lf_wrap .kpi small { display:block; color:#6b7280; }
  #lf_wrap .kpi b { font-size:1.15rem; }
  #lf_wrap .kpi.resultado b { font-size:1.6rem; }
  #lf_wrap .nota-pie { font-size:.78rem; color:#6b7280; }
</style>
</head>

<body>

    <div id="layout-wrapper">

<?php require_once("../html/header.php"); ?>

<?php require_once("../html/menu.php"); ?>

        <div class="main-content">

            <div class="page-content">
                <div class="container-fluid">

                    <div class="row">
                        <div class="col-12">
                            <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                                <h4 class="mb-sm-0">LIBROS FISCALES</h4>
                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">LIBROS FISCALES</li>
                                    </ol>
                                </div>
                            </div>
                        </div>
                    </div>

                    <div class="row">
                      <div class="col-12" id="lf_wrap">

                        <!-- ============ EL PERÍODO ============ -->
                        <div class="card mb-3">
                          <div class="card-body py-3">
                            <div class="row g-2 align-items-end">
                              <div class="col-auto">
                                <label class="form-label mb-1" for="lf_desde">Desde</label>
                                <input type="date" class="form-control" id="lf_desde">
                              </div>
                              <div class="col-auto">
                                <label class="form-label mb-1" for="lf_hasta">Hasta</label>
                                <input type="date" class="form-control" id="lf_hasta">
                              </div>
                              <div class="col-auto">
                                <button type="button" class="btn btn-primary" id="lf_btn_ver">Ver</button>
                              </div>
                              <div class="col-auto">
                                <button type="button" class="btn btn-light" id="lf_btn_mes_actual">Este mes</button>
                                <button type="button" class="btn btn-light" id="lf_btn_mes_anterior">Mes anterior</button>
                              </div>
                              <div class="col-auto ms-auto">
                                <button type="button" class="btn btn-success" id="lf_btn_csv">
                                  Descargar CSV
                                </button>
                                <div class="form-text">Se abre en Excel. Baja el libro completo.</div>
                              </div>
                            </div>
                          </div>
                        </div>

                        <div id="lf_aviso" class="alert d-none" role="alert"></div>

                        <!-- ============ LAS TRES PESTAÑAS ============ -->
                        <ul class="nav nav-tabs mb-0" role="tablist">
                          <li class="nav-item">
                            <a class="nav-link active" data-bs-toggle="tab" href="#lf_tab_ventas" role="tab">
                              Libro de ventas
                            </a>
                          </li>
                          <li class="nav-item">
                            <a class="nav-link" data-bs-toggle="tab" href="#lf_tab_compras" role="tab">
                              Libro de compras
                              <span class="badge bg-warning text-dark ms-1 d-none" id="lf_badge_compras"></span>
                            </a>
                          </li>
                          <li class="nav-item">
                            <a class="nav-link" data-bs-toggle="tab" href="#lf_tab_liq" role="tab">
                              Liquidación de IVA
                            </a>
                          </li>
                        </ul>

                        <div class="tab-content card border-top-0">
                          <div class="card-body">

                            <div class="tab-pane active" id="lf_tab_ventas" role="tabpanel">
                              <div id="lf_ventas_resumen" class="mb-2"></div>
                              <div class="table-responsive">
                                <table class="table table-sm table-hover" id="lf_tabla_ventas">
                                  <thead class="table-light"></thead>
                                  <tbody></tbody>
                                  <tfoot></tfoot>
                                </table>
                              </div>
                            </div>

                            <div class="tab-pane" id="lf_tab_compras" role="tabpanel">
                              <div id="lf_compras_resumen" class="mb-2"></div>
                              <div class="table-responsive">
                                <table class="table table-sm table-hover" id="lf_tabla_compras">
                                  <thead class="table-light"></thead>
                                  <tbody></tbody>
                                  <tfoot></tfoot>
                                </table>
                              </div>
                            </div>

                            <div class="tab-pane" id="lf_tab_liq" role="tabpanel">
                              <div id="lf_liquidacion">
                                <div class="text-muted">Elegí el período y apretá Ver.</div>
                              </div>
                            </div>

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
    <?php
    /* La fecha del archivo pegada a la URL: filemtime cambia sola al guardar,
       así que el navegador pide el .js de nuevo cuando cambió. */
    $v_func = @filemtime(__DIR__ . "/funciones_libros_fiscales.js");
    ?>
    <script src="funciones_libros_fiscales.js?v=<?php echo $v_func; ?>"></script>

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la pantalla se queda cargando para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>
