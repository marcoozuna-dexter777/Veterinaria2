<?php
if ($_SERVER["REQUEST_METHOD"] == "POST") {
    // Recuperar los datos de la tabla enviados desde el formulario
    $tabla = $_POST['tabla'];

    // Aquí puedes procesar y guardar los datos según tus necesidades

    echo "Tabla recibida y procesada:";
    echo "<pre>";
    print_r($tabla);
    echo "</pre>";
}
?>
