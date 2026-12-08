 <?php
require_once("../../modelos/Menu.php");
$menu = new Menu();
/* Obtener listado de acceso por ROL ID del Usuario */
$datos = $menu->get_menu_x_codusu($_SESSION["codusu"]);
?>       
<!-- ===========================================================================
     EL TERCER NIVEL DEL MENU

     Velzon trae estilo para dos niveles: el modulo y la pantalla. El grupo
     es nuevo, asi que necesita estas reglas.

     Todo cuelga de .app-menu a proposito. .nav-link y .nav-sm son clases de
     Bootstrap que usa media aplicacion; una regla suelta cambiaria formularios
     y pestañas que no tienen nada que ver con el menu.

     El grupo se dibuja mas chico y en mayusculas para que se lea como un
     rotulo y no como una pantalla mas: la diferencia entre "esto se puede
     abrir" y "esto agrupa" tiene que verse sin hacer clic.
     =========================================================================== -->
<style>
  .app-menu .menu-grupo{
      font-size:11.5px; text-transform:uppercase; letter-spacing:.04em;
      opacity:.75; padding-top:9px; padding-bottom:9px;
  }
  .app-menu .menu-grupo:hover{ opacity:1; }
  /* La flechita la pone Velzon con .menu-link; aca solo se la achica para
     que no pese mas que el texto del rotulo. */
  .app-menu .menu-grupo::after{ font-size:11px; }

  /* La guia vertical es lo que hace legible el tercer nivel: sin ella, una
     pantalla de adentro de un grupo y una que cuelga del modulo se ven
     igual y no se entiende por que una esta mas a la derecha. */
  .app-menu .menu-nivel-3{
      border-left:1px solid rgba(255,255,255,.14);
      margin-left:14px;
  }
  .app-menu .menu-nivel-3 .nav-link{
      padding-left:16px; font-size:12.5px;
  }
</style>

<?php
/* EL LOGO DE LA VETERINARIA.

   Si cargaron uno desde la pantalla de Configuracion, se usa ese. Si no,
   quedan los tres .png de la plantilla Velzon, que es lo que habia hasta el
   2026-12-08.

   El mismo archivo sirve para las cuatro ranuras -clara, oscura, grande y
   chica-. La plantilla tiene cuatro porque trae dos versiones del logo, una
   para fondo claro y otra para fondo oscuro; pedirle a Marco cuatro
   archivos para cambiar un logo seria pedirle de mas. Si algun dia el logo
   no se lee sobre el azul del menu, ahi se agrega la segunda version.

   imagenes_comunes.php ya lo trajo en header.php y lo tiene memorizado: el
   require_once de aca no dispara otra consulta. */
require_once(__DIR__ . "/imagenes_comunes.php");
$logo_empresa = url_logo_empresa();

/* height 17 y 22 son los de la plantilla, medidos para que el logo entre en
   la barra sin empujarla. Con un logo propio se da un poco mas de aire -28-
   porque el de Velzon es un wordmark bajito y ancho, y uno de veterinaria
   suele ser mas cuadrado; con 17 quedaria diminuto. El max-width corta el
   ancho para que un logo muy apaisado no desarme la barra. */
$estilo_logo = 'max-width:170px;object-fit:contain';
?>
<div class="app-menu navbar-menu">
            <!-- LOGO -->
            <div class="navbar-brand-box">
                <!-- Dark Logo-->
                <a href="../home/index.php" class="logo logo-dark">
                    <span class="logo-sm">
                        <img src="<?php echo $logo_empresa !== null ? htmlspecialchars($logo_empresa, ENT_QUOTES, 'UTF-8') : '../../assets/images/logo-sm.png'; ?>"
                             alt="" height="22" style="<?php echo $estilo_logo; ?>">
                    </span>
                    <span class="logo-lg">
                        <img src="<?php echo $logo_empresa !== null ? htmlspecialchars($logo_empresa, ENT_QUOTES, 'UTF-8') : '../../assets/images/logo-dark.png'; ?>"
                             alt="" height="<?php echo $logo_empresa !== null ? 28 : 17; ?>" style="<?php echo $estilo_logo; ?>">
                    </span>
                </a>
                <!-- Light Logo-->
                <a href="../home/index.php" class="logo logo-light">
                    <span class="logo-sm">
                        <img src="<?php echo $logo_empresa !== null ? htmlspecialchars($logo_empresa, ENT_QUOTES, 'UTF-8') : '../../assets/images/logo-sm.png'; ?>"
                             alt="" height="22" style="<?php echo $estilo_logo; ?>">
                    </span>
                    <span class="logo-lg">
                        <img src="<?php echo $logo_empresa !== null ? htmlspecialchars($logo_empresa, ENT_QUOTES, 'UTF-8') : '../../assets/images/logo-light.png'; ?>"
                             alt="" height="<?php echo $logo_empresa !== null ? 28 : 17; ?>" style="<?php echo $estilo_logo; ?>">
                    </span>
                </a>
                <button type="button" class="btn btn-sm p-0 fs-20 header-item float-end btn-vertical-sm-hover" id="vertical-hover">
                    <i class="ri-record-circle-line"></i>
                </button>
            </div>
    

            <div id="scrollbar">
                <div class="container-fluid">


                    <div id="two-column-menu">
                    </div>
                    <ul class="navbar-nav" id="navbar-nav">
     
                        <?php
                /* UNA ENTRADA SIN DESTINO NO SE DIBUJA.

                   Antes esto hacia  $row["url_menu"] ?? "#"  : si el
                   submodulo no tenia url_menu, la entrada salia igual en el
                   menu apuntando a "#", o sea que se podia hacer clic y no
                   pasaba nada.

                   Medido el 2026-11-01 en dbo.Submodulos: hay DOS asi.

                     codsubmod 4  - Productos - "Crear Producto"
                     codsubmod 3  - Usuarios  - "Eliminar Usuario"

                   Las dos son restos: crear un producto es el boton "Nuevo"
                   de adentro de la pantalla de Productos, y eliminar un
                   usuario es el "Dar de baja" del modal de Usuarios. No son
                   pantallas y nunca lo fueron.

                   Se saltean aca, del lado del menu, y no solo en la base: si
                   manana alguien agrega otro submodulo y se olvida la url, no
                   aparece una entrada muerta mas.

                   Las filas siguen en dbo.Submodulos con sus permisos: esto no
                   borra nada. Sacarlas de la base es aparte, con
                   conexion/menu_entradas_muertas.sql. */
                /* ====================================================
                   EL MENU TIENE TRES NIVELES: modulo > grupo > pantalla

                   El grupo es opcional. Una pantalla con grupo NULL cuelga
                   derecho del modulo, que es como estaban TODAS hasta el
                   2026-12-07.

                   Para que sirve: Contabilidad tenia 13 entradas en una sola
                   lista y Productos 5, cuando de esas 5 solo "Productos" se
                   abre todos los dias. El grupo separa lo que se usa a
                   diario de lo que se configura una vez y no se toca mas.

                   Los grupos se guardan en el orden en que APARECEN. Como
                   las filas ya vienen ordenadas por Submodulos.orden, un
                   grupo queda donde esta su primera pantalla. Si alguna vez
                   las pantallas de un grupo quedaran salteadas, se juntan
                   igual en la posicion de la primera, que es mejor que
                   dibujar el mismo grupo dos veces.
                   ==================================================== */
                $modulos = [];
                foreach ($datos as $row) {
                    $url = isset($row["url_menu"]) ? trim((string)$row["url_menu"]) : '';
                    if ($url === '' || $url === '#') { continue; }

                    $mod = $row["nommod"];
                    if (!isset($modulos[$mod])) {
                        $modulos[$mod] = array(
                            "icono" => isset($row["icono_modulo"]) && $row["icono_modulo"] !== ''
                                       ? $row["icono_modulo"] : 'ri-honour-line',
                            "sueltas" => array(),   /* cuelgan del modulo */
                            "grupos"  => array()    /* nombre => pantallas */
                        );
                    }

                    $pantalla = array("submodulo" => $row["nomsubmod"], "url" => $url);
                    $grupo = isset($row["grupo"]) ? trim((string)$row["grupo"]) : '';

                    if ($grupo === '') {
                        $modulos[$mod]["sueltas"][] = $pantalla;
                    } else {
                        $modulos[$mod]["grupos"][$grupo][] = $pantalla;
                    }
                }

                /* Si a un modulo le quedaron cero entradas utiles, tampoco
                   tiene sentido dibujar el modulo: seria un acordeon que se
                   abre y esta vacio. */
                $modulos = array_filter($modulos, function ($m) {
                    return count($m["sueltas"]) > 0 || count($m["grupos"]) > 0;
                });

                /* Un id de HTML no puede llevar espacios ni acentos.

                   El if_not_exists no es adorno: este archivo se incluye con
                   require_once desde cada pantalla, pero una sola inclusion
                   doble -un include suelto en algun lado- aborta PHP entero
                   con "cannot redeclare", y la pantalla queda en blanco. */
                if (!function_exists('id_menu')) {
                    function id_menu($texto) {
                        $t = strtolower(strtr($texto,
                            'áéíóúÁÉÍÓÚñÑüÜ', 'aeiouAEIOUnNuU'));
                        $t = preg_replace('/[^a-z0-9]+/', '-', $t);
                        return trim($t, '-');
                    }
                }

                foreach ($modulos as $modulo => $datos_mod) {
                    $id_collapse = id_menu($modulo);
                    ?>
                    <li class="nav-item">
                        <a class="nav-link menu-link" href="#<?php echo $id_collapse; ?>" data-bs-toggle="collapse" role="button" aria-expanded="false" aria-controls="<?php echo $id_collapse;?>">
                            <i class="<?php echo htmlspecialchars($datos_mod["icono"]); ?>"></i>
                            <span><?php echo htmlspecialchars($modulo); ?></span>
                        </a>
                        <div class="collapse" id="<?php echo $id_collapse; ?>">
                            <ul class="nav nav-sm flex-column">

                                <?php /* las que cuelgan derecho del modulo */ ?>
                                <?php foreach ($datos_mod["sueltas"] as $submodulo) { ?>
                                    <li class="nav-item">
                                        <a href="<?php echo htmlspecialchars($submodulo['url']); ?>" class="nav-link">
                                            <?php echo htmlspecialchars($submodulo['submodulo']); ?>
                                        </a>
                                    </li>
                                <?php } ?>

                                <?php /* y los grupos, al final, cada uno con su desplegable */ ?>
                                <?php foreach ($datos_mod["grupos"] as $nombre_grupo => $pantallas) {
                                    $id_grupo = $id_collapse . '-' . id_menu($nombre_grupo); ?>
                                    <li class="nav-item">
                                        <a class="nav-link menu-link menu-grupo" href="#<?php echo $id_grupo; ?>"
                                           data-bs-toggle="collapse" role="button" aria-expanded="false"
                                           aria-controls="<?php echo $id_grupo; ?>">
                                            <span><?php echo htmlspecialchars($nombre_grupo); ?></span>
                                        </a>
                                        <div class="collapse" id="<?php echo $id_grupo; ?>">
                                            <ul class="nav nav-sm flex-column menu-nivel-3">
                                                <?php foreach ($pantallas as $p) { ?>
                                                    <li class="nav-item">
                                                        <a href="<?php echo htmlspecialchars($p['url']); ?>" class="nav-link">
                                                            <?php echo htmlspecialchars($p['submodulo']); ?>
                                                        </a>
                                                    </li>
                                                <?php } ?>
                                            </ul>
                                        </div>
                                    </li>
                                <?php } ?>

                            </ul>
                        </div>
                    </li>
                    <?php
                }
                ?>

                    </ul>
                </div>
                <!-- Sidebar -->
            </div>

            <div class="sidebar-background"></div>
        </div>
