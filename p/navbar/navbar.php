<!doctype html>
<html
<body>
<style>
 /* Estilos base del menú */
.sidebar {
    width: 250px;
    background-color: #334267;
    color: #fff;
    padding: 20px;
    height: 100vh;
    overflow-y: auto;
}

.logo {
    font-size: 18px;
    font-weight: bold;
    margin-bottom: 20px;
}

.menu-item {
    position: relative;
}

.menu-item > a {
    color: #fff;
    text-decoration: none;
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 10px;
    font-size: 16px;
    cursor: pointer;
}

.menu-item > a:hover {
    background-color: #445a8b;
    border-radius: 5px;
}

/* Submenús ocultos por defecto */
.submenu {
    display: none;
    margin-left: 20px;
    padding-left: 10px;
    border-left: 1px solid #555;
}

.submenu .menu-item > a {
    font-size: 14px;
}

/* Clase para mostrar submenús desplegados */
.menu-item.open > .submenu {
    display: block;
}
.submenu {
    display: block;
    max-height: 0;
    overflow: hidden;
    transition: max-height 0.3s ease;
}

.menu-item.open > .submenu {
    max-height: 500px; /* Ajusta según tus necesidades */
}

</style>
<div id="navbar" class="sidebar">
    <div class="logo">Dark Logo Light Logo</div>
    <div id="menu"></div>
</div>
<script src='navbarjs.js'></script>
</body>
</html>