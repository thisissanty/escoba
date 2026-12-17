# Escoba

App gratuita y de código abierto para liberar espacio en una Mac. Muestra qué ocupa el disco, qué lo llenó en las últimas semanas y qué se puede borrar sin riesgo.

![Ícono de Escoba](Recursos/icono.png)

## Qué hace

- **Limpieza segura.** Cachés, registros y temporales que se regeneran solos, cada uno con una explicación en castellano llano. Avisa si la app dueña está abierta.
- **Qué creció.** Lo creado o modificado en los últimos 7, 30 o 90 días, agrupado en la carpeta que mejor explica cada salto.
- **Mapa del disco.** Cada bloque es una carpeta y su tamaño es lo que pesa. Clic para entrar.
- **Archivos grandes.** Todo lo que pesa más de 100 MB, por tamaño o por antigüedad.
- **Duplicados.** Copias idénticas, comparadas por contenido completo.
- **Aplicaciones.** Cuánto pesa cada una, cuándo se usó por última vez y qué carpetas de datos deja.

## Cómo cuida los archivos

- Analizar solo lee. Nada se borra sin tildarlo y confirmarlo en una lista final.
- Los archivos propios van a la Papelera. Solo lo regenerable se borra directo.
- Hay carpetas que la app nunca borra enteras (Documentos, Escritorio, Biblioteca, entre otras) y nunca toca nada fuera de la carpeta personal y de Aplicaciones.
- No se conecta a internet, no recopila datos y no deja procesos corriendo.

## Instalar

1. Descargar `Escoba-0.1.0.dmg` desde la página de versiones.
2. Arrastrar Escoba a Aplicaciones.
3. La primera vez, macOS avisa que no puede verificar al desarrollador, porque la app no está firmada con una cuenta paga de Apple. Abrir Configuración del Sistema, Privacidad y seguridad, y elegir «Abrir igualmente».

Requiere macOS 14 o posterior. Funciona en Apple Silicon y en Intel.

Para medir todas las carpetas conviene darle acceso total al disco: Configuración del Sistema, Privacidad y seguridad, Acceso total al disco.

## Compilar

Alcanza con las herramientas de línea de comandos de Xcode (`xcode-select --install`):

```bash
./empaquetar.sh
```

Deja `Escoba.app`, un `.zip` y un `.dmg` en `dist/`. Para probar el motor sin la interfaz:

```bash
dist/Escoba.app/Contents/MacOS/Escoba --scan ~
```

## Licencia

MIT.

## Junto con Plumero

Escoba mira el disco; [Plumero](https://github.com/thisissanty/plumero), la app hermana, mira la memoria y los procesos cuando la Mac anda lenta. Al pie de la barra lateral hay un enlace que la abre, o que lleva a su descarga si no está instalada.
