# Tracción · Tienda de zapatillas

Tienda online de ejemplo hecha con **Bootstrap 5, HTML, CSS y JavaScript vanilla**, conectada a **Supabase**.

Demo: https://edumoramora.github.io/traccion-tienda/

## Qué incluye

- Portada tipo póster con la zapatilla dibujada en SVG y cambio de color en vivo.
- Megamenú, categorías, carrusel de novedades con scroll-snap y banda de outlet.
- Catálogo con filtros combinables (búsqueda, género, deporte, marca, precio, talla, color, ofertas, novedades y favoritos), contadores por filtro, chips activos y orden.
- Vista rápida en modal con selección de color y talla.
- Cesta en panel lateral con cantidades, deshacer y barra de envío gratis.
- Notificaciones apiladas al estilo Sonner (hover para expandir, deslizar para cerrar).
- Animaciones según los criterios de Emil Kowalski: solo `transform`/`opacity`, ease-out, duraciones cortas, `prefers-reduced-motion` respetado.

## Supabase

`supabase_schema.sql` crea:

| Objeto | Para qué |
|---|---|
| `products` | Catálogo (lectura pública) |
| `newsletter_subscribers` | Correos del newsletter (solo inserción pública) |
| `orders`, `order_items` | Pedidos (sin acceso directo desde el navegador) |
| `place_order(email, items)` | Registra el pedido recalculando precios y envío en el servidor |

Todas las tablas tienen RLS. En `index.html` solo va la clave **publishable**, que es pública por diseño; la clave secreta nunca debe ir en el front.

Si Supabase no responde, la web usa una copia local del catálogo.

## Ejecutar en local

Abre `index.html` en el navegador. No necesita servidor ni compilación.

> Proyecto de práctica: marcas, productos y precios son ficticios y los pedidos no generan ningún cobro.
