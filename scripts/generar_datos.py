import random, csv, json, re
from datetime import date, timedelta
random.seed(20261220)
OUT = "data"

def dv(n):
    s, m = 0, 2
    for d in reversed(str(n)):
        s += int(d) * m
        m = 2 if m == 7 else m + 1
    r = 11 - (s % 11)
    return "0" if r == 11 else ("K" if r == 10 else str(r))

def fmt_rut(n, style):
    d = dv(n)
    if d == "K" and random.random() < 0.5:
        d = "k"
    if style == 0:
        return f"{n:,}".replace(",", ".") + "-" + d
    if style == 1:
        return f"{n}-{d}"
    return f"{n}{d}"

def rand_style():
    r = random.random()
    return 0 if r < 0.6 else (1 if r < 0.9 else 2)

regions = [("Metropolitana",40),("Valparaíso",10),("Biobío",9),("Maule",6),("La Araucanía",5.5),("O'Higgins",5),
           ("Los Lagos",5),("Coquimbo",4.5),("Antofagasta",3.5),("Ñuble",2.8),("Los Ríos",2.2),("Tarapacá",2),
           ("Atacama",1.6),("Arica y Parinacota",1.3),("Magallanes",1),("Aysén",0.6)]
rnames = [r for r, _ in regions]; rw = [w for _, w in regions]

def raw_region(r):
    if r == "Metropolitana":
        return random.choices(["Metropolitana","RM","Región Metropolitana","metropolitana"],[50,20,20,10])[0]
    if r == "Valparaíso":
        return random.choices(["Valparaíso","Valparaiso","valparaiso"],[60,25,15])[0]
    return r

# ---------- beneficiarios ----------
N = 2500
ruts = random.sample(range(4_000_000, 22_000_000), N + 60)
benef = []
for i in range(N):
    sexo = "F" if random.random() < 0.55 else "M"
    elig = random.random() < 0.9
    if sexo == "F":
        meses = random.randint(120, 420) if elig else random.randint(36, 119)
        edad_min = 60
    else:
        meses = random.randint(240, 480) if elig else random.randint(60, 239)
        edad_min = 65
    nac = date(1941, 1, 1) + timedelta(days=random.randint(0, (date(2026 - edad_min, 1, 1) - date(1941, 1, 1)).days))
    pen_min = date(nac.year + edad_min, nac.month, 1)
    pen_ini = max(pen_min, date(2012, 1, 1))
    pen = pen_ini + timedelta(days=random.randint(0, max(0, (date(2026, 10, 31) - pen_ini).days)))
    region = random.choices(rnames, rw)[0]
    sx_raw = sexo
    u = random.random()
    if u < 0.03: sx_raw = "Femenino" if sexo == "F" else "Masculino"
    elif u < 0.05: sx_raw = sexo.lower()
    benef.append(dict(id_beneficiario=f"B{i+1:05d}", rut_num=ruts[i], rut=fmt_rut(ruts[i], rand_style()),
                      sexo=sexo, sexo_raw=sx_raw, fecha_nacimiento=nac.isoformat(), region=region,
                      region_raw=raw_region(region), meses_cotizados=meses, fecha_pension=pen.isoformat(), elegible=elig))

with open(f"{OUT}/beneficiarios.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["id_beneficiario","rut","sexo","fecha_nacimiento","region","meses_cotizados","fecha_pension"])
    for b in benef:
        w.writerow([b["id_beneficiario"], b["rut"], b["sexo_raw"], b["fecha_nacimiento"], b["region_raw"], b["meses_cotizados"], b["fecha_pension"]])

# ---------- UF (valores de práctica) ----------
uf = {}
v = 39700.0
for m in range(1, 13):
    uf[202600 + m] = round(v, 2)
    v *= 1.0028
with open(f"{OUT}/uf.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f); w.writerow(["periodo","valor_uf"])
    for p, val in uf.items():
        w.writerow([f"{p//100}-{p%100:02d}", f"{val:.2f}"])

def regla(meses):
    return min(meses // 12, 25)  # en décimas de UF

# ---------- pagos limpios ----------
pagadores = ["PAGADOR_1","PAGADOR_2","PAGADOR_3"]
rows = []
pid = 0
def new_id():
    global pid; pid += 1; return f"P{pid:07d}"

for b in benef:
    if not b["elegible"]:
        continue
    pen = date.fromisoformat(b["fecha_pension"])
    start = 1 if pen < date(2026, 1, 1) else pen.month + 1
    pag = random.choice(pagadores)
    medio = "DEPOSITO" if random.random() < 0.7 else "PRESENCIAL"
    for m in range(start, 13):
        per = 202600 + m
        t = regla(b["meses_cotizados"])
        f_pago = date(2026, m, random.randint(5, 15))
        base = dict(rut_num=b["rut_num"], periodo=per, fecha=f_pago, tenths=t, pagador=pag, medio=medio)
        if random.random() < 0.03:
            rows.append(dict(base, id=new_id(), estado="RECHAZADO", kind="clean"))
            rows.append(dict(base, id=new_id(), estado="PAGADO", fecha=f_pago + timedelta(days=random.randint(3, 7)), kind="clean"))
        else:
            rows.append(dict(base, id=new_id(), estado="PAGADO", kind="clean"))

clean_paid_idx = [i for i, r in enumerate(rows) if r["estado"] == "PAGADO"]
# grupos rut-periodo con un solo PAGADO y sin rechazo (para modificar sin crear conflictos)
from collections import Counter
cnt = Counter((r["rut_num"], r["periodo"]) for r in rows)
simple_idx = [i for i in clean_paid_idx if cnt[(rows[i]["rut_num"], rows[i]["periodo"])] == 1]
random.shuffle(simple_idx)
take = lambda k: [simple_idx.pop() for _ in range(k)]

# b) fecha o periodo inválido (modificaciones)
for i in take(15): rows[i]["fecha_raw"] = random.choice(["2026-02-30", "31/04/2026", "2026-13-05"]); rows[i]["kind"] = "FECHA_O_PERIODO_INVALIDO"
for i in take(10): rows[i]["periodo_raw"] = ""; rows[i]["kind"] = "FECHA_O_PERIODO_INVALIDO"
# c) monto inválido
for i in take(15): rows[i]["monto_raw"] = ""; rows[i]["kind"] = "MONTO_INVALIDO"
for i in take(15): rows[i]["monto_raw"] = "-" + f"{rows[i]['tenths']/10:.1f}"; rows[i]["kind"] = "MONTO_INVALIDO"
# f) monto fuera de regla
for i in take(35):
    rows[i]["tenths"] = rows[i]["tenths"] + random.choice([1, 2, 3, 5]); rows[i]["kind"] = "MONTO_FUERA_DE_REGLA"
# g) doble pago (agregados)
dobles = []
for i in take(45):
    r = rows[i]
    d = r["fecha"] + timedelta(days=random.randint(1, 5))
    dobles.append(dict(r, id=None, fecha=d, kind="DOBLE_PAGO"))
# a) duplicados exactos (copias de filas limpias)
dup_src = take(180)
# d) sin beneficiario
extra = []
for k in range(40):
    rn = ruts[N + (k % 60)]
    m = random.randint(1, 12)
    extra.append(dict(rut_num=rn, periodo=202600 + m, fecha=date(2026, m, random.randint(5, 15)), tenths=random.choice([12, 18, 25]),
                      pagador=random.choice(pagadores), medio="DEPOSITO", estado="PAGADO", kind="SIN_BENEFICIARIO"))
# e) no elegible: 10 personas x 3 meses
noeleg = [b for b in benef if not b["elegible"]]
for b in random.sample(noeleg, 10):
    for m in random.sample(range(1, 13), 3):
        extra.append(dict(rut_num=b["rut_num"], periodo=202600 + m, fecha=date(2026, m, random.randint(5, 15)), tenths=regla(b["meses_cotizados"]),
                          pagador=random.choice(pagadores), medio="DEPOSITO", estado="PAGADO", kind="NO_ELEGIBLE"))
for r in dobles + extra:
    r["id"] = new_id()
rows_all = rows + dobles + extra

# formato crudo
for r in rows_all:
    r.setdefault("rut_raw", fmt_rut(r["rut_num"], rand_style()))
    if "periodo_raw" not in r:
        p = r["periodo"]
        r["periodo_raw"] = f"{p//100}-{p%100:02d}" if random.random() < 0.95 else f"{p%100:02d}-{p//100}"
    if "fecha_raw" not in r:
        r["fecha_raw"] = r["fecha"].isoformat() if random.random() < 0.93 else r["fecha"].strftime("%d/%m/%Y")
    if "monto_raw" not in r:
        s = f"{r['tenths']/10:.1f}"
        r["monto_raw"] = s.replace(".", ",") if random.random() < 0.1 else s
    r["clp"] = round(r["tenths"] / 10 * uf[r["periodo"]])
    est = r["estado"]
    r["estado_raw"] = est.lower() if random.random() < 0.03 else est

out_rows = list(rows_all) + [rows[i] for i in dup_src]
random.shuffle(out_rows)
with open(f"{OUT}/pagos.csv", "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f)
    w.writerow(["id_pago","rut_beneficiario","periodo","fecha_pago","monto_uf","monto_clp","estado_pago","medio_pago","entidad_pagadora"])
    for r in out_rows:
        w.writerow([r["id"], r["rut_raw"], r["periodo_raw"], r["fecha_raw"], r["monto_raw"], r["clp"], r["estado_raw"], r["medio"], r["pagador"]])
print("beneficiarios", len(benef), "pagos filas", len(out_rows), "dup exactos", len(dup_src))
