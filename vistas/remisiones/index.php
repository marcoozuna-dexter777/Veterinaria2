<?php
/* Puerta de entrada del modulo NOTAS DE REMISION (copia del esqueleto de Recepcion
   de Mercaderias).

   Lo que sigue es el comentario original del modulo Compras.

   Hasta ahora esta pagina se servia a cualquiera: no hay un solo isset() de
   sesion ni aca ni en los includes de vistas/html. Sin haber iniciado
   sesion se veia el menu, el listado de compras y el formulario entero con
   los combos ya cargados de proveedores, almacenes y depositos. Encima
   header.php imprime $_SESSION["nomemp"] y compania sin comprobar nada, asi
   que la pagina salia salpicada de warnings de PHP con rutas del servidor.

   Las escrituras ya estaban tapadas (controladores/compras.php devuelve 401
   sin sesion), pero la lectura no, y el formulario en si mismo es
   informacion del negocio: dice quienes son los proveedores.

   Este bloque va ANTES de cualquier salida, porque header() no puede
   redirigir si el navegador ya recibio HTML. Por eso tambien se quito la
   linea en blanco que estaba arriba del <?php: un solo salto de linea antes
   de la etiqueta ya cuenta como salida y rompia la redireccion.

   Nota de alcance: por ahora solo se protege Compras. Los demas modulos
   siguen abiertos; lo natural mas adelante es subir estas cuatro lineas a
   conexion/conexion.php o a un vistas/html/guard.php e incluirlo en todos. */
require_once("../../conexion/conexion.php");   // esto ya inicia la sesion

if (!isset($_SESSION["codusu"])) {
    header("Location: ../../index.php");   // el login vive en la raiz
    exit;
}
?>
<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


 
<head>
<title>Veterinaria | Notas de Remision</title>
 <?php require_once("../html/head.php"); ?>
    <!-- jsvectormap css -->
    <link href="../../assets/libs/jsvectormap/css/jsvectormap.min.css" rel="stylesheet" type="text/css" />

    <!--Swiper slider css-->
    <link href="../../assets/libs/swiper/swiper-bundle.min.css" rel="stylesheet" type="text/css" />
     <link rel="stylesheet" href="https://cdn.datatables.net/fixedcolumns/4.3.0/css/fixedColumns.dataTables.min.css">
<script src="https://cdn.datatables.net/fixedcolumns/4.3.0/js/dataTables.fixedColumns.min.js"></script>

    <!-- ============ Compras: Tailwind, fuentes y hoja propia ============
         Antes las cuatro cosas se cargaban desde formulario_compras.php, o
         sea desde el medio del <body>: el navegador se topaba con la
         libreria y con dos bloques <style> cuando ya habia empezado a
         pintar, y tenia que rehacer el calculo de estilos. Ademas
         formulario_compras.php es un fragmento que se incluye dentro de
         este archivo; cargar librerias no es su tarea.

         El orden de estas dos etiquetas importa:
           1) el <script> del CDN, que crea el objeto global `tailwind`;
           2) recien despues la config, que le asigna `tailwind.config`.
         Al reves, la config corre contra un `tailwind` que todavia no
         existe: ReferenceError, se pierden el prefijo tw-, el color
         "primary" y el resto del tema, y el modal aparece sin estilos.

         La version va fijada (3.4.16) a proposito. Sin numero la URL
         devuelve "la ultima", y el dia que Tailwind publique un cambio de
         comportamiento este formulario cambiaria solo, sin que nadie haya
         tocado el proyecto.

         PENDIENTE (deuda conocida): este CDN compila Tailwind en el
         navegador en CADA carga de pagina, leyendo el HTML y generando el
         CSS al vuelo. Sirve para desarrollar. Lo correcto para produccion
         es generar el CSS una sola vez con la CLI de Tailwind y servir ese
         archivo, sin script ni compilacion del lado del cliente.
         ================================================================= -->
    <link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800;900&amp;display=swap" rel="stylesheet"/>
    <link href="https://fonts.googleapis.com/css2?family=Material+Symbols+Outlined:wght,FILL@100..700,0..1&amp;display=swap" rel="stylesheet"/>
    <script src="https://cdn.tailwindcss.com/3.4.16?plugins=forms,container-queries"></script>
    <script id="tailwind-config">
      tailwind.config = {
        prefix: 'tw-',
        darkMode: "class",
        theme: {
          extend: {
            colors: {
              "primary": "#197fe6",
              "background-light": "#f6f7f8",
              "background-dark": "#111921",
            },
            fontFamily: {
              "display": ["Inter", "sans-serif"]
            },
            borderRadius: {"DEFAULT": "0.25rem", "lg": "0.5rem", "xl": "0.75rem", "full": "9999px"},
          },
        },
      }
    </script>

    <!-- Hoja propia de Compras. Va al final del <head>, despues de
         Bootstrap, para que las reglas de igual especificidad ganen por
         orden (.modal-dialog es el caso). ?v=filemtime es el mismo cache
         busting que ya usan los .js del final del archivo. -->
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

<style>
  .pista { font-size:.8rem; color:#64748b; }
  #tabla_rm td, #tabla_rm th { font-size:.86rem; vertical-align:middle; }

  /* El color acompana a la PALABRA: el estado dice EMITIDA, ENTREGADA,
     FACTURADA o ANULADA, y la columna de stock dice si ya salio con la venta
     o si salio con la remision. */
  .fila-pendiente { background:#fef9c3; }
  .txt-pendiente  { color:#b45309; font-weight:600; }
  .txt-ok         { color:#15803d; }
  .txt-mal        { color:#b91c1c; font-weight:600; }

  .kpi { border:1px solid #e5e7eb; border-radius:.5rem; padding:.7rem 1rem; }
  .kpi small { display:block; color:#6b7280; }
  .kpi b { font-size:1.3rem; }
</style>

                    <div class="row">
                        <div class="col-12">
                            <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                                <h4 class="mb-sm-0">NOTAS DE REMISIÓN</h4>
                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">REMISIONES</li>
                                    </ol>
                                </div>
                            </div>
                        </div>
                    </div>

<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
<script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>

                    <div class="row">
                      <div class="col-lg-12">
                        <div class="card">

                          <div class="card-header">
                            <div class="row g-2 align-items-end">
                              <div class="col-md-2">
                                <label class="form-label small mb-1" for="rm_estado">Estado</label>
                                <select class="form-select form-select-sm" id="rm_estado">
                                  <option value="TODOS">Todos</option>
                                  <option value="EMITIDA">Emitidas</option>
                                  <option value="ENTREGADA">Entregadas</option>
                                  <option value="FACTURADA">Facturadas</option>
                                </select>
                              </div>
                              <div class="col-md-2">
                                <label class="form-label small mb-1" for="rm_origen">Clase</label>
                                <select class="form-select form-select-sm" id="rm_origen">
                                  <option value="">Todas</option>
                                  <option value="DE_VENTA">De una venta</option>
                                  <option value="INDEPENDIENTE">Independientes</option>
                                </select>
                              </div>
                              <div class="col-md-2">
                                <label class="form-label small mb-1" for="rm_desde">Desde</label>
                                <input type="date" class="form-control form-control-sm" id="rm_desde">
                              </div>
                              <div class="col-md-2">
                                <label class="form-label small mb-1" for="rm_hasta">Hasta</label>
                                <input type="date" class="form-control form-control-sm" id="rm_hasta">
                              </div>
                              <div class="col-md-2">
                                <label class="form-label small mb-1" for="rm_texto">Buscar</label>
                                <input type="text" class="form-control form-control-sm" id="rm_texto"
                                       placeholder="Nº, cliente, chapa">
                              </div>
                              <div class="col-md-2 text-md-end">
                                <button type="button" class="btn btn-sm btn-soft-secondary" id="rm_ver">Actualizar</button>
                                <button type="button" class="btn btn-sm btn-success" id="rm_nueva">
                                  <i class="ri-add-line align-middle"></i> Emitir
                                </button>
                              </div>
                            </div>
                            <div class="mt-2"><span class="text-muted small">
                              La remisión <b>de una venta</b> solo documenta el traslado: el stock ya salió con la
                              venta. La <b>independiente</b> saca la mercadería ahora y se factura después.
                            </span></div>
                          </div>

                          <div class="card-body">

                            <div class="row g-2 mb-3">
                              <div class="col-md-4"><div class="kpi"><small>Remisiones en la lista</small><b id="k_rem">—</b></div></div>
                              <div class="col-md-4"><div class="kpi"><small>Sin facturar</small><b id="k_sinfact">—</b></div></div>
                              <div class="col-md-4"><div class="kpi"><small>Bultos en la lista</small><b id="k_bultos">—</b></div></div>
                            </div>

                            <div class="table-responsive">
                              <table class="table table-sm table-hover" id="tabla_rm">
                                <thead class="table-light">
                                  <tr>
                                    <th>Nº</th>
                                    <th>Fecha</th>
                                    <th>Clase</th>
                                    <th>Motivo</th>
                                    <th>Cliente</th>
                                    <th>Venta</th>
                                    <th class="text-end">Bultos</th>
                                    <th>Transporte</th>
                                    <th>Estado</th>
                                    <th>Stock</th>
                                    <th style="width:12rem"></th>
                                  </tr>
                                </thead>
                                <tbody></tbody>
                              </table>
                            </div>
                            <div class="pista mt-2" id="rm_pie">Cargando…</div>

                            <div class="pista mt-3">
                              Para facturar una remisión independiente, usá el botón <b>Facturar</b> de la fila: la
                              venta se registra sin descontar stock otra vez, porque la mercadería ya salió.
                            </div>
                          </div>
                        </div>
                      </div>
                    </div>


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
    <?php require_once("./formulario_remisiones.php"); ?>
    <?php
        /* Cache busting en desarrollo: sin esto el navegador sigue
           sirviendo la version vieja del .js aunque el archivo ya este
           modificado en disco, y los cambios "no funcionan". */
        $v_remisi = @filemtime(__DIR__ . "/funciones_remisiones.js");
    ?>
    <script src="funciones_remisiones.js?v=<?php echo $v_remisi; ?>"></script>
    <!-- Esta pantalla NO usa la grilla generica: el listado sale de una
         consulta propia del modulo. Por eso no se cargan Listar.js,
         Filtro.js, filtro_tabla ni filtro_modulos: serian scripts buscando
         un #tabla_datos que no existe. -->
<div id="scrollBarFixed">
    <div id="scrollBarInner"></div>
</div>
    

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>

