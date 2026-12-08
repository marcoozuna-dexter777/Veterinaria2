<?php
/* Puerta de entrada de CONFIGURACION DE GRILLAS (dbo.tabla + dbo.campos).

   Esta pantalla NO usa DataTables: no lista registros de negocio, lista la
   configuracion de las demas grillas. Por eso no incluye Listar.js ni
   Filtro.js ni el modal de filtros, y el bloque del medio es propio.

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
<title>Veterinaria | Configuración de grillas</title>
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

                    <!-- start page title -->
                    <div class="row">
                        <div class="col-12">
                            <div class="page-title-box d-sm-flex align-items-center justify-content-between bg-galaxy-transparent">
                                <h4 class="mb-sm-0">CONFIGURACIÓN DE GRILLAS</h4>

                                <div class="page-title-right">
                                    <ol class="breadcrumb m-0">
                                        <li class="breadcrumb-item"><a href="javascript: void(0);">Menú</a></li>
                                        <li class="breadcrumb-item active">CONFIGURACIÓN DE GRILLAS</li>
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
 <span class="text-muted">Qué columnas muestra cada grilla, en qué orden y con qué título. Una configuración mal cargada deja el listado vacío con cara de que se borraron los datos.</span>
 
                                </div>
                                <div class="card-header">

                                </div>
                                <div class="card-body">
 



                                    <div id="contenedorTabla">
<?php
/* Token anti-CSRF, compartido con los otros modulos. Esta pantalla escribe
   la configuracion de TODAS las grillas, asi que las escrituras van por POST
   y con token, igual que en Compras o Inventarios. */
if (!isset($_SESSION["csrf"])) { $_SESSION["csrf"] = bin2hex(random_bytes(32)); }
?>
<input type="hidden" id="csrf_campos" value="<?php echo $_SESSION["csrf"]; ?>"/>



<link rel="stylesheet" href="https://cdn.jsdelivr.net/npm/sweetalert2@11/dist/sweetalert2.min.css">
<script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>

<style>
  /* El semaforo. El color NO es lo unico que distingue el estado: al lado
     va siempre la palabra. Con solo color, quien no distingue rojo de verde
     no puede usar la pantalla. */
  .gr-OK     { background:#dcfce7; color:#166534; }
  .gr-RIESGO { background:#fef3c7; color:#92400e; }
  .gr-ROTA   { background:#fee2e2; color:#991b1b; }

  #lista_tablas { max-height:60vh; overflow-y:auto; }
  #lista_tablas .item-tabla { cursor:pointer; border:0; border-bottom:1px solid #f1f5f9; }
  #lista_tablas .item-tabla.activa { background:#eff6ff; font-weight:600; }

  #tabla_campos td, #tabla_campos th { font-size:.85rem; vertical-align:middle; }
  #tabla_campos tbody tr { cursor:default; }
  #tabla_campos tbody tr.arrastrando { opacity:.4; }
  #tabla_campos tbody tr.encima { border-top:2px solid #2563eb; }
  #tabla_campos .agarre { cursor:grab; color:#94a3b8; user-select:none; width:2rem; text-align:center; }
  #tabla_campos .agarre:active { cursor:grabbing; }
  #tabla_campos tr.apagada td:not(.agarre) { opacity:.45; }
  #tabla_campos .pos { width:2.5rem; text-align:right; color:#64748b; font-variant-numeric:tabular-nums; }
  #tabla_campos .expr { font-family:ui-monospace,Consolas,monospace; font-size:.78rem; color:#475569; }
  #tabla_campos input.titulo { width:100%; min-width:9rem; }
  #tabla_campos tr.primera { box-shadow: inset 3px 0 0 #2563eb; }

  #caja_join { font-family:ui-monospace,Consolas,monospace; font-size:.8rem; }
  .pista { font-size:.8rem; color:#64748b; }
</style>

<div class="row g-3">

  <!-- ========== IZQUIERDA: las grillas ========== -->
  <div class="col-lg-4">
    <div class="d-flex align-items-center mb-2">
      <h6 class="mb-0">Grillas del sistema</h6>
      <span class="badge bg-danger ms-2" id="badge_rotas" style="display:none"></span>
      <button type="button" class="btn btn-sm btn-link ms-auto p-0" id="btn_recargar">recargar</button>
    </div>

    <input type="search" class="form-control form-control-sm mb-2" id="buscar_tabla"
           placeholder="Buscar una grilla…">

    <div class="list-group" id="lista_tablas">
      <div class="list-group-item text-muted small">Cargando…</div>
    </div>

    <div class="mt-3" id="caja_reparar" style="display:none">
      <button type="button" class="btn btn-sm btn-danger w-100" id="btn_reparar_todo">
        Reparar todas las grillas rotas
      </button>
      <div class="pista mt-1">
        Numera el orden respetando las columnas y los títulos que ya tenés. No regenera nada.
      </div>
    </div>

    <hr>

    <h6 class="mb-2">Generar una grilla nueva</h6>
    <select class="form-select form-select-sm mb-2" id="tabla_nueva">
      <option value="">Tablas todavía sin configurar…</option>
    </select>
    <button type="button" class="btn btn-sm btn-outline-primary w-100" id="btn_registrar">
      Generar configuración
    </button>
    <div class="pista mt-1">
      Lee las columnas y las claves foráneas de la tabla y arma la grilla sola.
    </div>
  </div>

  <!-- ========== DERECHA: los campos de la grilla elegida ========== -->
  <div class="col-lg-8">

    <div id="sin_seleccion" class="text-muted">
      Elegí una grilla de la izquierda para ver y acomodar sus columnas.
    </div>

    <div id="panel_campos" style="display:none">

      <div class="d-flex align-items-center mb-2">
        <h5 class="mb-0" id="titulo_tabla">—</h5>
        <span class="badge ms-2" id="badge_estado"></span>
        <div class="ms-auto d-flex gap-2">
          <button type="button" class="btn btn-sm btn-soft-secondary" id="btn_probar">Probar la grilla</button>
          <button type="button" class="btn btn-sm btn-primary" id="btn_guardar">Guardar</button>
        </div>
      </div>

      <div id="detalle_diag" class="alert small py-2" style="display:none"></div>

      <div class="pista mb-2">
        Arrastrá una fila del <b>⠿</b> para cambiar el orden, o usá las flechas.
        <b>La primera fila es la que ordena la grilla</b>: tiene que quedar encendida.
        «En grilla» es si la columna se ve; «Elegible» es si se puede sacar desde Insertar Campos.
      </div>

      <div class="table-responsive">
        <table class="table table-sm table-hover align-middle" id="tabla_campos">
          <thead class="table-light">
            <tr>
              <th class="agarre"></th>
              <th class="pos">#</th>
              <th>Título en la grilla</th>
              <th>Expresión (SELECT)</th>
              <th>Campo</th>
              <th class="text-center">En grilla</th>
              <th class="text-center">Elegible</th>
              <th class="text-center">Filtro</th>
              <th></th>
            </tr>
          </thead>
          <tbody></tbody>
        </table>
      </div>

      <div class="mt-3">
        <label class="form-label mb-1" for="caja_join"><b>FROM de la grilla</b> (camposjoin)</label>
        <textarea class="form-control" id="caja_join" rows="4" spellcheck="false"></textarea>
        <div class="pista mt-1">
          Es el FROM completo con sus JOIN. Va en una sola fila de <code>dbo.campos</code>, y esta
          pantalla se encarga de eso. Ojo con el <code>INNER JOIN</code> sobre una columna que admite
          nulos: hace desaparecer filas sin avisar.
        </div>
      </div>

      <div id="resultado_prueba" class="mt-3" style="display:none"></div>
    </div>
  </div>
</div>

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
    <?php /* Esta pantalla no usa el modal de filtros ni DataTables. */ ?>
    <?php $v_func = @filemtime(__DIR__ . "/funciones_campos.js"); ?>
    <script src="funciones_campos.js?v=<?php echo $v_func; ?>"></script>
    <script src="../html/boton.js?v=<?php echo @filemtime(__DIR__ . '/../html/boton.js'); ?>"></script>
       <script src="../html/modulos.js?v=<?php echo @filemtime(__DIR__ . '/../html/modulos.js'); ?>"></script>
<div id="scrollBarFixed">
    <div id="scrollBarInner"></div>
</div>
    

<!-- AVISO DE SESION VENCIDA. Un solo manejador de error de ajax para toda la
     pantalla: sin esto, con la sesion caida los controladores contestan 401 y
     la grilla se queda en "Procesando..." para siempre sin decir por que. -->
<script src="../html/sesion_vencida.js?v=<?php echo @filemtime(__DIR__ . '/../html/sesion_vencida.js'); ?>"></script>
</body>

</html>

