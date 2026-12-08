document.addEventListener("DOMContentLoaded", function() {
    // Inicializar la variable con el valor "NO"
    var miVariable = "NO";

    // Mostrar el valor inicial de la variable en el elemento span
    var valorVariable = document.getElementById('valorVariable');
    valorVariable.innerText = miVariable;

    // Obtener el botón tipo hamburguesa
    var botonHamburguesa = document.getElementById('topnav-hamburger-icon');

    // Añadir evento al botón para cambiar el valor de la variable
    botonHamburguesa.addEventListener('click', function() {
        // Alternar el valor de la variable entre "NO" y "SI"
        if (miVariable === "NO") {
            miVariable = "SI";
        } else {
            miVariable = "NO";
        }
        
        // Actualizar el texto en el elemento span
        valorVariable.innerText = miVariable;
    });
});



