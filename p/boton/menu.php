 <?php
require_once("../../modelos/Menu.php");
$menu = new Menu();
/* Obtener listado de acceso por ROL ID del Usuario */
$datos = $menu->get_menu_x_codusu($_SESSION["codusu"]);
?>       
<div class="app-menu navbar-menu">
            <!-- LOGO -->
            <div class="navbar-brand-box">
                <!-- Dark Logo-->
                <a href="index.html" class="logo logo-dark">
                    <span class="logo-sm">
                        <img src="../../assets/images/logo-sm.png" alt="" height="22">
                    </span>
                    <span class="logo-lg">
                        <img src="../../assets/images/logo-dark.png" alt="" height="17">
                    </span>
                </a>
                <!-- Light Logo-->
                <a href="index.html" class="logo logo-light">
                    <span class="logo-sm">
                        <img src="../../assets/images/logo-sm.png" alt="" height="22">
                    </span>
                    <span class="logo-lg">
                        <img src="../../assets/images/logo-light.png" alt="" height="17">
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
                // Agrupar por módulo principal
                $modulos = [];
                foreach ($datos as $row) {
                    $modulos[$row["nommod"]][] = [
                        "submodulo" => $row["nomsubmod"],
                        "url" => $row["url_menu"] ?? "#"
                    ];
                }

                // Generar el menú
                foreach ($modulos as $modulo => $submodulos) {
                    $id_collapse = str_replace(' ', '-', strtolower($modulo)); // ID único para cada módulo
                    ?>
                    <li class="nav-item">
                        <a class="nav-link menu-link" href="#<?php echo $id_collapse; ?>" data-bs-toggle="collapse" role="button" aria-expanded="false" aria-controls="<?php echo $id_collapse; ?>">
                            <i class="ri-honour-line"></i>
                            <span><?php echo $modulo; ?></span>
                        </a>
                        <div class="collapse" id="<?php echo $id_collapse; ?>">
                            <ul class="nav nav-sm flex-column">
                                <?php foreach ($submodulos as $submodulo) { ?>
                                    <li class="nav-item">
                                        <a href="<?php echo htmlspecialchars($submodulo['url']); ?>" class="nav-link">
                                            <?php echo htmlspecialchars($submodulo['submodulo']); ?>
                                        </a>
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

