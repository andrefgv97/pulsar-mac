"""Genera el ícono de Púlsar (Recursos/AppIcon.icns): una estrella de neutrones con sus dos haces dentro de un
cuadro redondeado de cristal oscuro con grano, borde de luz y estrellas. Necesita Pillow y numpy.

Uso:  python3 herramientas/generar_icono.py
"""
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

RAIZ = Path(__file__).resolve().parent.parent
L = 2048  # se dibuja al doble y se reduce


def mascara_squircle(lado, margen, radio):
    m = Image.new("L", (lado, lado), 0)
    ImageDraw.Draw(m).rounded_rectangle([margen, margen, lado - margen, lado - margen], radius=radio, fill=255)
    return m


def grano(lado, intensidad, semilla):
    rng = np.random.default_rng(semilla)
    ruido = rng.normal(0, intensidad, (lado, lado))
    return ruido


def icono():
    margen = int(L * 0.09)
    radio = int(L * 0.2)
    caja = mascara_squircle(L, margen, radio)

    # Fondo: cielo profundo con degradado radial y un poco de violeta.
    y, x = np.mgrid[0:L, 0:L].astype(float)
    cx, cy = L * 0.5, L * 0.52
    d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2) / (L * 0.55)
    base = np.zeros((L, L, 3))
    centro = np.array([28, 40, 82], float)
    borde = np.array([5, 7, 18], float)
    t = np.clip(d, 0, 1)[..., None]
    base = centro * (1 - t) + borde * t
    # Nebulosa violeta arriba a la izquierda.
    dn = np.sqrt((x - L * 0.3) ** 2 + (y - L * 0.28) ** 2) / (L * 0.35)
    base += np.clip(1 - dn, 0, 1)[..., None] ** 2 * np.array([70, 30, 110], float) * 0.6
    base += grano(L, 7, 3)[..., None]

    # Haces: dos conos opuestos.
    ang = math.radians(-35)
    def haz(color, angulo, fuerza):
        dx, dy = x - cx, y - cy
        a = np.arctan2(dy, dx)
        dif = np.abs((a - angulo + np.pi) % (2 * np.pi) - np.pi)
        r = np.sqrt(dx ** 2 + dy ** 2) / (L * 0.62)
        cono = np.clip(1 - dif / 0.3, 0, 1) ** 1.5 * np.clip(1 - r, 0, 1) ** 0.9
        return cono[..., None] * np.array(color, float) * fuerza
    base += haz([79, 227, 255], ang, 1.15)
    base += haz([255, 111, 216], ang + math.pi, 1.0)

    # Brillo de la estrella.
    r = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
    base += (np.exp(-(r / (L * 0.06)) ** 2) * 255)[..., None] * np.array([0.75, 0.95, 1.0])
    base += (np.exp(-(r / (L * 0.16)) ** 2) * 120)[..., None] * np.array([0.3, 0.85, 1.0])
    imagen = Image.fromarray(np.clip(base, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # Estrellas.
    dib = ImageDraw.Draw(imagen)
    rng = np.random.default_rng(7)
    for _ in range(90):
        sx, sy = rng.uniform(margen, L - margen, 2)
        sr = rng.uniform(2, 7)
        alfa = int(rng.uniform(90, 230))
        dib.ellipse([sx - sr, sy - sr, sx + sr, sy + sr], fill=(255, 255, 255, alfa))
    # Núcleo.
    nr = L * 0.03
    dib.ellipse([cx - nr, cy - nr, cx + nr, cy + nr], fill=(255, 255, 255, 255))

    # Anillo de órbita alrededor de la estrella.
    anillo = Image.new("RGBA", (L, L), (0, 0, 0, 0))
    da = ImageDraw.Draw(anillo)
    ar = L * 0.26
    da.ellipse([cx - ar, cy - ar * 0.38, cx + ar, cy + ar * 0.38], outline=(190, 235, 255, 150), width=int(L * 0.008))
    anillo = anillo.rotate(20, center=(cx, cy), resample=Image.BICUBIC)
    imagen = Image.alpha_composite(imagen, anillo)

    # Cristal: brillo arriba y borde de luz.
    # Brillo de cristal que se desvanece hacia abajo (sin cortes).
    alfa = np.clip(1 - (y - margen) / (L * 0.5), 0, 1) ** 2 * 34
    brillo = np.zeros((L, L, 4), np.uint8)
    brillo[..., :3] = 255
    brillo[..., 3] = alfa.astype(np.uint8)
    imagen = Image.alpha_composite(imagen, Image.fromarray(brillo, "RGBA"))
    borde = Image.new("RGBA", (L, L), (0, 0, 0, 0))
    ImageDraw.Draw(borde).rounded_rectangle([margen + 4, margen + 4, L - margen - 4, L - margen - 4], radius=radio - 4,
                                            outline=(200, 230, 255, 120), width=int(L * 0.008))
    imagen = Image.alpha_composite(imagen, borde)

    # Recorte y sombra.
    imagen.putalpha(caja)
    sombra = Image.new("RGBA", (L, L), (0, 0, 0, 0))
    ms = mascara_squircle(L, margen, radio).filter(ImageFilter.GaussianBlur(L * 0.02))
    sombra.putalpha(ms.point(lambda v: int(v * 0.5)))
    lienzo = Image.new("RGBA", (L, L), (0, 0, 0, 0))
    lienzo.alpha_composite(sombra, (0, int(L * 0.012)))
    lienzo.alpha_composite(imagen)
    final = lienzo.resize((1024, 1024), Image.LANCZOS)
    final.save(RAIZ / "herramientas" / "icono-1024.png")
    final.save(RAIZ / "Recursos" / "AppIcon.icns",
               sizes=[(16, 16), (32, 32), (64, 64), (128, 128), (256, 256), (512, 512), (1024, 1024)])
    print("Ícono listo")


if __name__ == "__main__":
    icono()
