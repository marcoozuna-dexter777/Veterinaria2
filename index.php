<?php
    require_once("conexion/conexion.php");

    /* $error_login: el motivo por el que no entro, o null.

       Antes login() hacia exit() cuando fallaba, asi que la pagina salia en
       blanco y no habia forma de saber que habia pasado. Ahora devuelve el
       mensaje y el formulario lo muestra. */
    $error_login = null;

    if (isset($_POST["enviar"]) and $_POST["enviar"]=="si"){
        require_once("modelos/Usuario.php");
        $usuario = new Usuario();
        $error_login = $usuario->login();
    }
?>

<!doctype html>
<html lang="es" data-layout="vertical" data-topbar="light" data-sidebar="dark" data-sidebar-size="lg" data-sidebar-image="none" data-preloader="disable" data-theme="default" data-theme-colors="default">


<head>

    <meta charset="utf-8" />
    <title>Inicia sesión | Veterinaria</title>
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta content="Sistema de gestion para veterinaria" name="description" />
    <meta content="Veterinaria" name="author" />
    <!-- App favicon -->
    <link rel="shortcut icon" href="assets/images/favicon.ico">
     
    <!-- Layout config Js -->
    <script src="assets/js/layout.js"></script>
    <!-- Bootstrap Css -->
    <link href="assets/css/bootstrap.min.css" rel="stylesheet" type="text/css" />
    <!-- Icons Css -->
    <link href="assets/css/icons.min.css" rel="stylesheet" type="text/css" />
    <!-- App Css-->
    <link href="assets/css/app.min.css" rel="stylesheet" type="text/css" />
    <!-- custom Css-->
    <link href="assets/css/custom.min.css" rel="stylesheet" type="text/css" />

</head>

<body>

    <div class="auth-page-wrapper pt-5">

<!--        <div class="auth-one-bg-position auth-one-bg" id="auth-particles">
            <div class="bg-overlay"></div>-->

            <div class="shape">
                <svg xmlns="http://www.w3.org/2000/svg" version="1.1" xmlns:xlink="http://www.w3.org/1999/xlink" viewBox="0 0 1440 120">
                    <path d="M 0,36 C 144,53.6 432,123.2 720,124 C 1008,124.8 1296,56.8 1440,40L1440 140L0 140z"></path>
                </svg>
            </div>
        </div>


                <div class="row justify-content-center">
                    <div class="col-md-8 col-lg-6 col-xl-5">
                        <div class="card mt-4 card-bg-fill">

                            <div class="card-body p-4">
                                <div class="text-center mt-2">
                                    <h5 class="text-primary">¡Bienvenido!</h5>
                                    <p class="text-muted">Inicie sesión para ingresar a Veterinaria.</p>
                                </div>
                                <?php if ($error_login !== null) { ?>
                                    <div class="alert alert-danger mt-4 mb-0" role="alert">
                                        <?php echo htmlspecialchars($error_login, ENT_QUOTES, 'UTF-8'); ?>
                                    </div>
                                <?php } ?>

                                <div class="p-2 mt-4">
                                    <form action="" method="post" id="login_form">

                                        <div class="mb-3">
                                            <label for="username" class="form-label">Usuario</label>
                                            <input type="text" class="form-control" name="usuario" id="usuario" placeholder="Ingrese el usuario">
                                        </div>

                                        <div class="mb-3">
                                            <?php /* ACA HABIA UN LINK "¿Olvidó su contraseña?" que iba a
                                                     auth-pass-reset-basic.html, una pagina de la plantilla que
                                                     este sistema nunca tuvo: daba 404 al apretarlo.

                                                     Recuperar la contraseña por mail necesita un servidor de
                                                     correo configurado y una tabla de codigos de un solo uso, y
                                                     el sistema no tiene ninguna de las dos cosas. Hasta que las
                                                     tenga, al que se la olvida se la cambia un administrador
                                                     desde la pantalla Usuarios. Un link que no lleva a ningun
                                                     lado es peor que no tener link. */ ?>
                                            <label class="form-label" for="password-input">Contraseña</label>
                                            <div class="position-relative auth-pass-inputgroup mb-3">
                                                <input type="password" class="form-control pe-5 password-input" placeholder="Ingrese la contraseña" name="pass" id="pass">
                                                <button class="btn btn-link position-absolute end-0 top-0 text-decoration-none text-muted password-addon material-shadow-none" type="button"  id="password-addon">
                                                    <i class="ri-eye-fill align-middle"></i></button>
                                            </div>
                                        </div>

                                        <div class="form-check">
                                            <input class="form-check-input" type="checkbox" value="" id="auth-remember-check">
                                            <label class="form-check-label" for="auth-remember-check">Recuérdame</label>
                                        </div>

                                        <div class="mt-4">
                                            <input type="hidden" name="enviar" value="si">
                                            <button class="btn btn-success w-100" type="submit">Inicia sesión</button>
                                        </div>
                                    </form>
                                </div>
                            </div>
                            <!-- end card body -->
                        </div>
                        <!-- end card -->

                    </div>
                </div>

    <!-- end auth-page-wrapper -->

    <!-- JAVASCRIPT -->
    <script src="assets/libs/bootstrap/js/bootstrap.bundle.min.js"></script>
    <script src="assets/libs/simplebar/simplebar.min.js"></script>
    <script src="assets/libs/node-waves/waves.min.js"></script>
    <script src="assets/libs/feather-icons/feather.min.js"></script>
    <script src="assets/js/pages/plugins/lord-icon-2.1.0.js"></script>
    <script src="assets/js/plugins.js?v=<?php echo @filemtime(__DIR__ . '/assets/js/plugins.js'); ?>"></script>

    <!-- ACA HABIA DOS <script> DE "particles" (el fondo animado de puntitos
         de la plantilla). particles.app.js hace particlesJS("auth-particles"),
         pero el <div id="auth-particles"> esta comentado mas arriba en este
         mismo archivo, asi que recibia null y tiraba
         "Cannot read properties of null (reading 'getElementsByClassName')".
         Ademas bajaba la libreria particles.js entera para nada.
         Si algun dia se quiere el fondo animado: descomentar el div de arriba
         y volver a poner estas dos lineas. -->
    <!-- password-addon init -->
    <script src="assets/js/pages/password-addon.init.js"></script>
    <!-- ACA HABIA <script src="vistas/html/boton.js">. Ese archivo busca el
         boton hamburguesa del menu, que en la pantalla de login no existe,
         asi que tiraba "Cannot read properties of null (reading
         'addEventListener')". El login no tiene menu: no hace falta. -->
</body>


</html>