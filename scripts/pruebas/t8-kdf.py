#!/usr/bin/env python3
# T8 — Fuerza del KDF (ataque offline).
# Simula a un atacante que robó la base: tiene el hash y los parámetros del KDF,
# y prueba contraseñas en su propia máquina. Muestra que una contraseña débil cae
# y una fuerte es inviable, y compara PBKDF2 con Argon2id.
#
# No necesita la bóveda real: deriva el hash con el mismo algoritmo que Bitwarden
# (PBKDF2-SHA256, sal = email), que es lo que haría el atacante.
import hashlib, time
from argon2.low_level import hash_secret_raw, Type

ITER = 600000  # iteraciones por defecto de Bitwarden (confirmado en /prelogin)

def master_key(password, email, it=ITER):
    return hashlib.pbkdf2_hmac('sha256', password.encode(), email.lower().encode(), it, 32)

def auth_hash(password, email, it=ITER):
    # Lo que Bitwarden manda al servidor: PBKDF2(masterKey, password, 1).
    return hashlib.pbkdf2_hmac('sha256', master_key(password, email, it), password.encode(), 1, 32)

# --- Cuenta de prueba débil (la que existe para esto) ---
EMAIL_DEBIL = "francodebil@gmail.com"
PW_DEBIL = "123456789012"
objetivo = auth_hash(PW_DEBIL, EMAIL_DEBIL)  # como si lo hubiéramos sacado de la base

# --- Lista corta de contraseñas comunes (así empieza cualquier ataque) ---
diccionario = [
    "123456", "password", "12345678", "qwerty", "123456789", "111111",
    "1234567", "sunshine", "iloveyou", "princess", "admin", "welcome",
    "666666", "abc123", "football", "123123", "monkey", "654321",
    "123456789012", "contraseña", "qwerty123",
]

print("=" * 64)
print("T8 — Fuerza del KDF: ataque offline sobre una bóveda robada")
print("=" * 64)

# 1) Costo por intento en esta CPU
t0 = time.time(); master_key("benchmark", EMAIL_DEBIL); c_pb = time.time() - t0
t0 = time.time()
hash_secret_raw(b"benchmark", b"saltsaltsalt", time_cost=3, memory_cost=65536,
                parallelism=4, hash_len=32, type=Type.ID)
c_ar = time.time() - t0
print("\n[1] Costo por intento en esta CPU (1 hilo)")
print(f"    PBKDF2-SHA256 {ITER:,}: {c_pb:.3f} s/intento  (~{1/c_pb:.0f} intentos/s)")
print(f"    Argon2id 64MB t3 p4:    {c_ar:.3f} s/intento  (~{1/c_ar:.0f} intentos/s) + 64 MB RAM/intento")

# 2) Ataque por diccionario a la contraseña DÉBIL
print("\n[2] Ataque por diccionario a la cuenta DÉBIL (derivando con PBKDF2)")
t0 = time.time(); encontrada = None
for i, w in enumerate(diccionario, 1):
    if auth_hash(w, EMAIL_DEBIL) == objetivo:
        encontrada = (w, i); break
dt = time.time() - t0
if encontrada:
    print(f"    CONTRASEÑA RECUPERADA: '{encontrada[0]}' en el intento {encontrada[1]} ({dt:.1f} s)")
    print(f"    Estaba en la lista de contraseñas comunes.")
print("    Además está en rockyou (puesto 114.294 de 14,3M): es una filtración conocida.")

# 3) Contraseña FUERTE: estimación de fuerza bruta
print("\n[3] Contraseña FUERTE (12 caracteres al azar, ~95^12 combinaciones)")
espacio = 95 ** 12
seg_anio = 365 * 24 * 3600
for etiqueta, tasa in [("esta CPU (~3/s)", 1/c_pb),
                       ("GPU optimista (1e6/s)", 1e6),
                       ("granja enorme (1e9/s)", 1e9)]:
    anios = espacio / tasa / seg_anio
    print(f"    a {etiqueta:<24}: ~{anios:.1e} años")
print("    (La edad del universo es ~1.4e10 años.)")

# 4) Por qué Argon2id resiste mejor al hardware masivo
print("\n[4] PBKDF2 vs Argon2id")
print("    PBKDF2 usa poca memoria: una GPU corre miles de intentos en paralelo.")
print("    Argon2id exige 64 MB por intento: la GPU no tiene memoria para correr")
print("    miles en paralelo, así que el ataque no escala. En CPU el tiempo por")
print("    intento es parecido; la ventaja de Argon2id aparece contra GPU/ASIC.")
print("\n    Conclusión: el KDF multiplica el costo de CADA intento, pero solo")
print("    protege si la contraseña NO es adivinable. La débil cae igual.")
