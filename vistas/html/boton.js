/* ===========================================================================
   boton.js

   QUE LE PASABA. Hacia esto:

       var botonHamburguesa = document.getElementById('topnav-hamburger-icon');
       botonHamburguesa.addEventListener('click', function() { ... });

   sin comprobar que el boton exista. Si una pantalla no trae ese boton,
   getElementById devuelve null y la linea siguiente revienta con
   "Cannot read properties of null (reading 'addEventListener')", el mismo
   error que daba app.js. Hoy todas las pantallas incluyen header.php y el
   boton esta, asi que no se nota, pero alcanza con una pantalla sin cabecera
   para que vuelva a aparecer.

   ADEMAS: el cuerpo del manejador esta vacio. Todo lo que hacia quedo
   comentado en algun momento, asi que este archivo HOY NO HACE NADA. Se deja
   porque lo incluyen varias pantallas y sacarlo daria 404; queda protegido y
   listo para cuando se le quiera poner algo adentro.
   =========================================================================== */
document.addEventListener("DOMContentLoaded", function () {
    var botonHamburguesa = document.getElementById('topnav-hamburger-icon');
    if (!botonHamburguesa) { return; }   // <- la comprobacion que faltaba

    botonHamburguesa.addEventListener('click', function () {
        // Sin contenido por ahora.
    });
});
