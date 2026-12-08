<?php
/* Puerta de entrada de las CORRESPONDENCIAS CONTABLES.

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
<title>Veterinaria | Correspondencias contables</title>
<?php require_once("../html/head.php"); ?>
<style>
  #cc_tabla td { padding-top: .3rem; padding-bottom: .3rem; vertical-align: middle; }
  #cc_tabla .cc-que { font-weight: 500; }
  #cc_tabla .cc-desc { color: #6c757d; font-size: .8rem; }
  #cc_tabla select { font-size: .85rem; }
  .cc-sin   { background: #fff8f8; }
  .cc-tibio { background: #fffdf5; }
  .cc-mala  { background: #fff0f0; }
  .cc-grupo td { background: #eef1f5; font-weight: 600; font-size: .85rem;
                 text-transform: uppercase; letter-spacing: .03em; }
  #cc_semaforo .display-6 { font-size: 1.6rem; font-weight: 600; line-height: 1; }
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
                                <h4 class="mb-sm-0">CORRESPONDENCIAS CONTABLES</h4>
                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Contabilidad</a></li>
                                        <li class="breadcrumb-item active">CORRESPONDENCIAS</li>
                                    </ol>
                                </div>
                            </div>
                        </div>
                    </div>

                    <input type="hidden" id="cc_csrf" value="<?php echo $_SESSION["csrf"]; ?>"/>

                    <div id="cc_aviso" class="alert d-none" role="alert"></div>

                    <!-- ============ EL SEMAFORO ============ -->
                    <div class="card" id="cc_semaforo">
                        <div class="card-body">
                            <div class="row text-center gy-3">
                                <div class="col-6 col-md-3">
                                    <div class="display-6 text-danger" id="cc_n_invalidas">—</div>
                                    <div class="small text-muted">inválidas<br>
                                        <span class="text-muted" style="font-size:.75rem">la cuenta ya no sirve</span></div>
                                </div>
                                <div class="col-6 col-md-3">
                                    <div class="display-6 text-danger" id="cc_n_faltan">—</div>
                                    <div class="small text-muted">sin cuenta<br>
                                        <span class="text-muted" style="font-size:.75rem">de ésas, <span id="cc_n_oblig">—</span> imprescindibles</span></div>
                                </div>
                                <div class="col-6 col-md-3">
                                    <div class="display-6 text-warning" id="cc_n_tibias">—</div>
                                    <div class="small text-muted">sin confirmar<br>
                                        <span class="text-muted" style="font-size:.75rem">las propuso el script</span></div>
                                </div>
                                <div class="col-6 col-md-3">
                                    <div class="display-6 text-success" id="cc_n_ok">—</div>
                                    <div class="small text-muted">confirmadas</div>
                                </div>
                            </div>

                            <div class="alert mt-3 mb-0 d-none" id="cc_veredicto" role="alert"></div>
                        </div>
                    </div>

                    <!-- ============ LA LISTA ============ -->
                    <div class="card">
                        <div class="card-header d-flex flex-wrap align-items-center gap-2">
                            <h5 class="card-title mb-0 me-auto">Contra qué cuenta se imputa cada cosa</h5>

                            <select class="form-select form-select-sm" id="cc_filtro" style="max-width:210px">
                                <option value="PENDIENTES">Sólo lo que falta</option>
                                <option value="TODO">Todo</option>
                                <option value="SISTEMA">Cuentas del sistema</option>
                                <option value="TIPO_COBRO">Tipos de cobro</option>
                                <option value="TIPO_PAGO">Tipos de pago</option>
                                <option value="TIPO_PRODUCTO">Tipos de producto</option>
                                <option value="MOTIVO_AJUSTE">Motivos de ajuste</option>
                            </select>

                            <button type="button" class="btn btn-outline-secondary btn-sm" id="cc_confirmar_todo">
                                Confirmar las propuestas
                            </button>
                        </div>

                        <div class="card-body pt-2">
                            <p class="text-muted small">
                                Una cuenta mal elegida no falla: imputa mal en silencio, en todos los
                                asientos, hasta que alguien mira el balance meses después. Las que dicen
                                <strong>sin confirmar</strong> las propuso el script de instalación y
                                todavía no las miró nadie.
                            </p>

                            <div class="table-responsive">
                                <table class="table table-sm align-middle mb-0" id="cc_tabla">
                                    <thead>
                                        <tr>
                                            <th style="width:34%">Qué</th>
                                            <th style="width:46%">Cuenta</th>
                                            <th style="width:20%">Estado</th>
                                        </tr>
                                    </thead>
                                    <tbody id="cc_cuerpo">
                                        <tr><td colspan="3" class="text-muted">Cargando…</td></tr>
                                    </tbody>
                                </table>
                            </div>
                        </div>
                    </div>

                </div>
            </div>

<?php require_once("../html/footer.php"); ?>
    </div>
    <?php require_once("../html/js.php"); ?>
    <link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
    <script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>
    <script src="funciones_config_contable.js?v=<?php echo @filemtime(__DIR__ . '/funciones_config_contable.js'); ?>"></script>

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la pantalla se queda cargando para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>
