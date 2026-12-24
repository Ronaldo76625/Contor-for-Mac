# Mando TV para Mac

Controla el vídeo que ves en la Mac desde el navegador de tu teléfono. El mando tiene pausa, reproducción, saltos en ambos sentidos, silencio y una barra horizontal de volumen.

## Instala y conecta

1. Descarga el **DMG universal** desde [Releases](https://github.com/Ronaldo76625/Contor-for-Mac/releases). Si elegiste el ZIP, descomprímelo primero.
2. Abre el DMG, arrastra **Mando TV** a **Aplicaciones** y abre la copia instalada.
3. Conecta la Mac y el móvil a la misma red doméstica. Acepta el permiso de red local si macOS lo solicita.
4. Escanea el QR con el móvil. También puedes abrir la dirección que muestra la Mac y escribir el código de seis cifras.
5. Inicia un vídeo en la Mac. Para usar los atajos del navegador, elige el navegador en Mando TV, pulsa **Autorizar**, completa el permiso en Ajustes y vuelve a hacer clic en el vídeo.

El icono del mando está en la barra de menús. Desde ahí puedes volver a mostrar el QR, renovar el código para desconectar los móviles o cerrar la app. El mando se apaga al cabo de seis horas. Puedes cerrar la ventana del QR sin detenerlo.

### Primera apertura

Esta compilación tiene firma local y carece de notarización de Apple. Si macOS impide abrirla, verifica el origen y el archivo. Si confías en la copia, intenta abrirla y ve a **Ajustes del Sistema → Privacidad y seguridad → Abrir de todos modos**. Consulta la [guía de Apple](https://support.apple.com/es-mx/guide/mac-help/mh40616/mac).

## Compatibilidad

- Binario universal para Apple Silicon e Intel, compilado con destino mínimo macOS 11. La prueba de Intel se realizó con Rosetta. El comportamiento depende del sistema, del navegador y de las funciones que expone cada reproductor.
- Detección de Safari, DuckDuckGo, Chrome, Chromium, Edge, Firefox, Brave, Arc, Opera, Vivaldi y Zen.
- Perfiles web de YouTube, Disney+, Netflix, HBO Max, Prime Video, Apple TV y Vimeo. Los atajos actúan en el navegador que está al frente y requieren que el foco esté en el vídeo. Consulta los atajos de [YouTube](https://support.google.com/youtube/answer/7631406?hl=es), [Disney+](https://help.disneyplus.com/en-GB/article/disneyplus-en-bh-accessibility) y [Netflix](https://help.netflix.com/en/node/24855).
- Otras apps multimedia pueden responder si aparecen en **En reproducción** de macOS. Los controles dependen de las funciones disponibles. El mando muestra saltos de 15 segundos cuando hay posición y búsqueda, y usa los atajos del sitio como alternativa. Algunos directos, anuncios y vídeos incrustados limitan estas funciones.
- En una salida ajustable se controla el volumen de la Mac. Con HDMI de volumen fijo se usan los atajos del reproductor web. Si el sitio oculta su nivel, la barra permite cambios relativos desde el centro. Para modificar el límite físico del televisor usa su propio mando.

## Privacidad

La conexión HTTP local requiere una red privada de confianza. El servidor se enlaza a una dirección IPv4 privada y acepta clientes de su subred. El QR y el código dan acceso a los controles y al título multimedia. No los compartas fuera de casa. Las credenciales se generan en memoria al iniciar la sesión. Si cambias de red, vuelve a escanear el QR.

En macOS 27.3 y posteriores el permiso de control se solicita para el navegador seleccionado. En sistemas anteriores Apple ofrece el permiso general de Accesibilidad. Los atajos de Mando TV están limitados a navegadores y sitios definidos en el código. Los controles multimedia del sistema funcionan sin ese permiso cuando están disponibles.

## Desarrollo

Para compilar se necesitan las herramientas de línea de comandos de Xcode y un SDK reciente. El usuario final solo instala la app. La biblioteca [MediaRemoteAdapter](vendor/README.md) se compila desde las fuentes incluidas, bajo licencia BSD de tres cláusulas. Usa el Perl de macOS si está disponible. Los atajos del navegador y el volumen del sistema son independientes de esa biblioteca.

```sh
./build.sh
./tests/run.sh
python3 -m venv build/packaging
build/packaging/bin/python -m pip install dmgbuild==1.6.7
./tools/package.sh
./tools/verify.sh
```

Para las pruebas móviles instala Node y ejecuta los comandos siguientes en una Mac con una dirección privada de red.

```sh
npm ci --prefix tests
tests/node_modules/.bin/playwright-core install chromium webkit
./tests/run.sh --ui
```

Las pruebas comprueban QR, perfiles, permisos de acceso al servidor, límites del PIN, controles simulados y tamaños de pantalla en WebKit y Chromium. No reproducen contenido de suscripción.

Para distribuir una build notarizada, configura `DEVELOPER_ID` con una identidad **Developer ID Application** y `NOTARY_PROFILE` con el nombre del perfil de notarytool del llavero antes de compilar y empaquetar. Los instaladores quedan en `dist/` junto con las sumas SHA-256.

### Preparar un borrador en GitHub

El flujo de GitHub Actions se ejecuta al subir a `main` las notas de una versión en `releases/v*.md` o al iniciarlo manualmente. Compila, prueba la app y verifica el contenido del DMG. Después crea un borrador con el DMG, el ZIP y sus sumas SHA-256. La publicación es manual. Si ya existe un release con esa etiqueta, se conserva sin cambios.
