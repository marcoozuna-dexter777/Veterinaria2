<?php
/* UN TOKEN CSRF PARA TODA LA PANTALLA.

   Lo necesita el JS compartido -vistas_grilla.js- que corre en las 50
   pantallas con grilla. Hasta ahora cada modulo tenia el suyo adentro de
   su propio formulario, con lo cual un script comun no sabia donde
   buscarlo: en Empleados estaba en #empleado_form, en Configuracion en
   #cfg_csrf, y en varias no habia ninguno.

   Es el MISMO token de la sesion que ya usan los formularios, no uno
   nuevo: $_SESSION["csrf"] se genera una vez y todos lo comparten. */
if (!isset($_SESSION["csrf"])) {
    $_SESSION["csrf"] = bin2hex(random_bytes(32));
}

/* La foto del usuario, el logo y las iniciales. Una sola consulta por
   carga, memorizada: menu.php incluye esto mismo y no la repite. */
require_once(__DIR__ . "/imagenes_comunes.php");
$foto_usuario = url_foto_usuario();
?>
<input type="hidden" id="csrf_global" value="<?php echo $_SESSION["csrf"]; ?>"/>
        <header id="page-topbar">
    <div class="layout-width">
        <div class="navbar-header">
            <div class="d-flex">
                <!-- LOGO -->
                <?php
                /* El mismo logo que el del menu lateral. Este bloque solo se
                   ve con el layout horizontal, pero si quedara con el .png de
                   la plantilla, cambiar de layout haria reaparecer el logo de
                   Velzon. */
                $logo_h = url_logo_empresa();
                function src_logo($logo, $porDefecto) {
                    return $logo !== null
                         ? htmlspecialchars($logo, ENT_QUOTES, 'UTF-8')
                         : $porDefecto;
                }
                ?>
                <div class="navbar-brand-box horizontal-logo">
                    <a href="../home/index.php" class="logo logo-dark">
                        <span class="logo-sm">
                            <img src="<?php echo src_logo($logo_h, '../../assets/images/logo-sm.png'); ?>" alt="" height="22" style="max-width:170px;object-fit:contain">
                        </span>
                        <span class="logo-lg">
                            <img src="<?php echo src_logo($logo_h, '../../assets/images/logo-dark.png'); ?>" alt="" height="<?php echo $logo_h !== null ? 28 : 17; ?>" style="max-width:170px;object-fit:contain">
                        </span>
                    </a>

                    <a href="../home/index.php" class="logo logo-light">
                        <span class="logo-sm">
                            <img src="<?php echo src_logo($logo_h, '../../assets/images/logo-sm.png'); ?>" alt="" height="22" style="max-width:170px;object-fit:contain">
                        </span>
                        <span class="logo-lg">
                            <img src="<?php echo src_logo($logo_h, '../../assets/images/logo-light.png'); ?>" alt="" height="<?php echo $logo_h !== null ? 28 : 17; ?>" style="max-width:170px;object-fit:contain">
                        </span>
                    </a>
                </div>

                <button type="button" class="btn btn-sm px-3 fs-16 header-item vertical-menu-btn topnav-hamburger material-shadow-none" id="topnav-hamburger-icon">
                    <span class="hamburger-icon">
                        <span></span>
                        <span></span>
                        <span></span>
                    </span>
                </button>

                <!-- App Search-->
    
            </div>

            <div class="d-flex align-items-center">

             

                

                

 <?php require_once("../html/notificaciones.php"); ?>
                <div class="ms-1 header-item d-none d-sm-flex">
                    <button type="button" class="btn btn-icon btn-topbar material-shadow-none btn-ghost-secondary rounded-circle" data-toggle="fullscreen">
                        <i class='bx bx-fullscreen fs-22'></i>
                    </button>
                </div>

                <div class="ms-1 header-item d-none d-sm-flex">
                    <button type="button" class="btn btn-icon btn-topbar material-shadow-none btn-ghost-secondary rounded-circle light-dark-mode">
                        <i class='bx bx-moon fs-22'></i>
                    </button>
                </div>

               

                <div class="dropdown ms-sm-3 header-item topbar-user">
                    <button type="button" class="btn material-shadow-none" id="page-header-user-dropdown" data-bs-toggle="dropdown" aria-haspopup="true" aria-expanded="false">
                        <span class="d-flex align-items-center">
                            <?php
                            /* LA FOTO, o las iniciales.

                               Hasta el 2026-12-08 esto era un <img> fijo a
                               avatar-1.jpg, que es la foto de una persona
                               cualquiera que viene con la plantilla Velzon:
                               todos los usuarios del sistema se veian con la
                               cara de un desconocido.

                               Cuando no hay foto NO se pone una silueta
                               gris: se dibuja un circulo con las iniciales,
                               que distingue un usuario de otro sin que nadie
                               tenga que subir nada. El color sale del codigo
                               de usuario, asi que es siempre el mismo.

                               Las dos variantes miden igual -36px- para que
                               la barra no se mueva segun quien entre. */
                            if ($foto_usuario !== null) { ?>
                                <img class="rounded-circle header-profile-user" id="avatar_topbar"
                                     src="<?php echo htmlspecialchars($foto_usuario, ENT_QUOTES, 'UTF-8'); ?>"
                                     alt="Mi foto">
                            <?php } else { ?>
                                <span class="rounded-circle header-profile-user d-inline-flex align-items-center justify-content-center text-white fw-semibold"
                                      id="avatar_topbar"
                                      style="background-color: <?php echo color_inicial_usuario(); ?>; font-size: .78rem; line-height: 1;"
                                      title="Todavía no cargaste una foto">
                                    <?php echo htmlspecialchars(iniciales_usuario(), ENT_QUOTES, 'UTF-8'); ?>
                                </span>
                            <?php } ?>
                            <span class="text-start ms-xl-2">
                                <span class="d-none d-xl-inline-block ms-1 fw-medium user-name-text"><?php echo $_SESSION["nomemp"]?> <?php echo $_SESSION["apeemp"]?></span>
                                <span class="d-none d-xl-block ms-1 fs-12 user-name-sub-text"><?php echo $_SESSION["nomrol"]?></span>
                            </span>
                        </span>
                    </button>
                    
                     <input type="hidden" name="codusux" id="codusux" value="<?php echo $_SESSION["codusu"]?>"/>
                    <div class="dropdown-menu dropdown-menu-end">
                        <!-- item-->
                        <h6 class="dropdown-header">Bienvenido <?php echo $_SESSION["usuario"]?>!</h6>
                        <?php /* "Profile" (en ingles) iba a pages-profile.html y "Ayuda" a
                                 pages-faqs.html: dos paginas de la plantilla que no existen
                                 en este sistema, asi que los dos daban 404 al apretarlos.
                                 En su lugar va el cambio de contrasena -que antes no tenia
                                 ninguna pantalla- y el manual, que si existe. */ ?>
                        <a class="dropdown-item" href="#" id="abrir_cambio_foto"><i class="mdi mdi-camera-outline text-muted fs-16 align-middle me-1"></i> <span class="align-middle">Cambiar mi foto</span></a>
                        <a class="dropdown-item" href="#" id="abrir_cambio_contrasena"><i class="mdi mdi-key-outline text-muted fs-16 align-middle me-1"></i> <span class="align-middle">Cambiar mi contraseña</span></a>
                        <a class="dropdown-item" href="../../Manual_Veterinaria.pdf" target="_blank" rel="noopener"><i class="mdi mdi-lifebuoy text-muted fs-16 align-middle me-1"></i> <span class="align-middle">Manual del sistema</span></a>
                        <div class="dropdown-divider"></div>
                       <a class="dropdown-item" href="../html/logout.php"><i class="mdi mdi-logout text-muted fs-16 align-middle me-1"></i> <span class="align-middle" data-key="t-logout">Cerrar Sesión</span></a>
                    </div>
                </div>
            </div>
        </div>
    </div>
</header>

<?php
/* El modal va aca, fuera de <header>: adentro de la barra superior, que esta
   posicionada, Bootstrap lo recorta. Al estar en header.php lo tienen las 49
   pantallas sin tocar ninguna. El javascript que lo atiende se carga en
   js.php, que va al final del body, cuando jQuery ya existe. */
require_once("../html/cambiar_contrasena.php");
require_once("../html/cambiar_foto.php");
?>

