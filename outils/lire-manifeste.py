#!/usr/bin/env python3
"""Lit le manifeste d'un paquet Android, tel qu'il est RÉELLEMENT empaqueté.

Un AAB ne range pas son manifeste en XML : base/manifest/AndroidManifest.xml
est un message protobuf `aapt.pb.XmlNode`. Les valeurs booléennes y sont
compilées, donc invisibles à `strings` — on voit bien le nom `allowBackup`,
jamais s'il vaut vrai ou faux.

D'où ce décodeur. Il évite de lire à la place du paquet un manifeste
intermédiaire d'AGP, qui décrit un autre build : c'est exactement l'erreur que
la consigne « lis le manifeste FUSIONNÉ, et non le source » met en garde contre,
en pire — un fichier qui a l'air juste et parle d'autre chose.

Un APK, lui, range son manifeste en XML binaire, qu'aapt2 sait afficher — mais
dans un format où les valeurs contiennent des espaces et où les attributs
portent l'URI complète du namespace. Ce script en fait la même sortie que pour
un AAB, pour que l'appelant n'ait qu'un format à lire.

Usage :
  lire-manifeste.py <AndroidManifest.xml extrait d'un AAB ou d'un APK>
  aapt2 dump xmltree app.apk --file AndroidManifest.xml | lire-manifeste.py --aapt2

Le format (protobuf d'AAB ou XML binaire d'APK) est reconnu automatiquement.
Le mode --aapt2 ne sert plus que de secours, si le décodage échouait.

Sortie : une ligne « élément <TAB> attribut <TAB> valeur » par attribut.
"""
import sys

ANDROID = "http://schemas.android.com/apk/res/android"


def varint(b, i):
    r = s = 0
    while True:
        x = b[i]
        i += 1
        r |= (x & 0x7F) << s
        if not x & 0x80:
            return r, i
        s += 7


def champs(b):
    """Découpe un message protobuf en (numéro_de_champ, valeur_brute)."""
    i, out = 0, []
    while i < len(b):
        cle, i = varint(b, i)
        num, typ = cle >> 3, cle & 7
        if typ == 0:
            v, i = varint(b, i)
            out.append((num, v))
        elif typ == 2:
            n, i = varint(b, i)
            out.append((num, b[i:i + n]))
            i += n
        elif typ == 5:
            out.append((num, b[i:i + 4]))
            i += 4
        elif typ == 1:
            out.append((num, b[i:i + 8]))
            i += 8
        else:
            break
    return out


def premier(msg, num):
    for n, v in champs(msg):
        if n == num:
            return v
    return None


def valeur_attribut(attr):
    """La valeur d'un XmlAttribute : texte brut, sinon primitive compilée."""
    txt = premier(attr, 3)            # XmlAttribute.value (string)
    if isinstance(txt, bytes) and txt:
        return txt.decode("utf-8", "replace")
    item = premier(attr, 5)           # XmlAttribute.compiled_item (Item)
    if not isinstance(item, bytes):
        return ""
    prim = premier(item, 7)           # Item.prim (Primitive)
    if isinstance(prim, bytes):
        for n, v in champs(prim):
            if n == 8:                # Primitive.boolean_value
                return "true" if v else "false"
            if n == 6:                # int_decimal_value
                return str(v)
            if n == 7:                # int_hexadecimal_value
                return hex(v)
    ref = premier(item, 1)            # Item.ref → référence de ressource
    if isinstance(ref, bytes):
        rid = premier(ref, 1)
        nom = premier(ref, 3)
        if isinstance(nom, bytes) and nom:
            return "@" + nom.decode("utf-8", "replace")
        return f"@0x{rid:08x}" if isinstance(rid, int) else "@ressource"
    return ""



# ─────────────────────────────────────────────────────────────────────────────
# XML binaire d'Android (APK)
#
# Un APK range son manifeste au format AXML. aapt2 sait l'afficher, mais il
# faut le trouver (le chercher dans le cache Gradle prenait 47 secondes) et il
# relit tout le zip (37 secondes sur un APK de 93 Mo). Le format est simple et
# stable : on le décode ici, sans dépendance et en une fraction de seconde.
# ─────────────────────────────────────────────────────────────────────────────

import struct

AXML_MAGIQUE = 0x00080003
CHUNK_POOL, CHUNK_DEBUT_ELEMENT = 0x0001, 0x0102


def _pool(donnees, debut):
    """Décode un ResStringPool et renvoie la liste des chaînes."""
    taille = struct.unpack_from("<I", donnees, debut + 4)[0]
    nb, _styles, drapeaux, debut_chaines, _ = struct.unpack_from("<5I", donnees, debut + 8)
    utf8 = bool(drapeaux & (1 << 8))
    offsets = struct.unpack_from(f"<{nb}I", donnees, debut + 28)
    base = debut + debut_chaines
    out = []
    for off in offsets:
        i = base + off
        if i >= debut + taille:
            out.append("")
            continue
        if utf8:
            # Deux longueurs préfixées (caractères, puis octets), chacune sur
            # 1 ou 2 octets selon son bit de poids fort.
            n_car = donnees[i]
            i += 2 if n_car & 0x80 else 1
            n_oct = donnees[i]
            if n_oct & 0x80:
                n_oct = ((n_oct & 0x7F) << 8) | donnees[i + 1]
                i += 2
            else:
                i += 1
            out.append(donnees[i:i + n_oct].decode("utf-8", "replace"))
        else:
            n = struct.unpack_from("<H", donnees, i)[0]
            if n & 0x8000:
                n = ((n & 0x7FFF) << 16) | struct.unpack_from("<H", donnees, i + 2)[0]
                i += 4
            else:
                i += 2
            out.append(donnees[i:i + n * 2].decode("utf-16-le", "replace"))
    return out


def _valeur_typee(type_donnee, donnee, chaines, brut):
    if type_donnee == 0x03:                       # STRING
        return chaines[donnee] if 0 <= donnee < len(chaines) else ""
    if type_donnee == 0x12:                       # INT_BOOLEAN
        return "true" if donnee else "false"
    if type_donnee == 0x10:                       # INT_DEC
        return str(struct.unpack("<i", struct.pack("<I", donnee))[0])
    if type_donnee == 0x11:                       # INT_HEX
        return hex(donnee)
    if type_donnee == 0x01:                       # REFERENCE
        return f"@0x{donnee:08x}"
    if brut is not None and 0 <= brut < len(chaines):
        return chaines[brut]
    return str(donnee)


def lire_axml(donnees):
    """Décode un manifeste AXML en lignes « élément TAB attribut TAB valeur »."""
    if struct.unpack_from("<I", donnees, 0)[0] != AXML_MAGIQUE:
        return []
    chaines, lignes = [], []
    i = 8
    while i + 8 <= len(donnees):
        type_chunk, _entete, taille = struct.unpack_from("<HHI", donnees, i)
        if taille == 0:
            break
        if type_chunk == CHUNK_POOL:
            chaines = _pool(donnees, i)
        elif type_chunk == CHUNK_DEBUT_ELEMENT:
            nom_idx = struct.unpack_from("<I", donnees, i + 20)[0]
            element = chaines[nom_idx] if 0 <= nom_idx < len(chaines) else "?"
            debut_attrs, _taille_attr, nb_attrs = struct.unpack_from("<HHH", donnees, i + 24)
            # `attributeStart` se compte depuis le début de l'extension du
            # nœud (ResXMLTree_attrExt), qui suit l'en-tête de 8 octets plus
            # lineNumber et comment : i + 16, et non i.
            base_attrs = i + 16 + debut_attrs
            for k in range(nb_attrs):
                a = base_attrs + k * 20
                ns_idx, nm_idx, brut_idx = struct.unpack_from("<3i", donnees, a)
                type_donnee = donnees[a + 15]
                donnee = struct.unpack_from("<I", donnees, a + 16)[0]
                nom = chaines[nm_idx] if 0 <= nm_idx < len(chaines) else "?"
                uri = chaines[ns_idx] if 0 <= ns_idx < len(chaines) else ""
                prefixe = "android:" if uri == ANDROID else ""
                brut = brut_idx if brut_idx >= 0 else None
                val = _valeur_typee(type_donnee, donnee, chaines, brut)
                lignes.append(f"{element}\t{prefixe}{nom}\t{val}")
        i += taille
    return lignes


def parcourir(noeud, lignes):
    el = premier(noeud, 1)            # XmlNode.element
    if not isinstance(el, bytes):
        return
    nom = premier(el, 3)
    nom = nom.decode("utf-8", "replace") if isinstance(nom, bytes) else "?"
    for n, v in champs(el):
        if n == 4 and isinstance(v, bytes):            # XmlElement.attribute
            uri = premier(v, 1)
            an = premier(v, 2)
            an = an.decode("utf-8", "replace") if isinstance(an, bytes) else "?"
            prefixe = "android:" if isinstance(uri, bytes) and uri.decode("utf-8", "replace") == ANDROID else ""
            lignes.append(f"{nom}\t{prefixe}{an}\t{valeur_attribut(v)}")
    for n, v in champs(el):
        if n == 5 and isinstance(v, bytes):            # XmlElement.child
            parcourir(v, lignes)


def lire_aapt2(flux):
    """Traduit la sortie texte d'`aapt2 dump xmltree` dans le même format.

    Les lignes ressemblent à :
        E: application (line=81)
            A: http://schemas.android.com/apk/res/android:debuggable(0x0101000f)=true
            A: android:label(0x01010001)="SaamBiz" (Raw: "SaamBiz")
    La valeur peut contenir des espaces (le suffixe « (Raw: …) »), d'où un
    découpage sur le premier « = » seulement, et non sur les espaces.
    """
    lignes, element = [], "?"
    for ligne in flux:
        nu = ligne.strip()
        if nu.startswith("E: "):
            element = nu[3:].split(" ", 1)[0]
        elif nu.startswith("A: "):
            corps = nu[3:]
            if "=" not in corps:
                continue
            gauche, valeur = corps.split("=", 1)
            # Retire l'identifiant de ressource : nom(0x0101000f) → nom
            if "(" in gauche:
                gauche = gauche[: gauche.index("(")]
            # L'attribut porte l'URI complète ; on la ramène au préfixe usuel.
            if gauche.startswith(ANDROID + ":"):
                attribut = "android:" + gauche[len(ANDROID) + 1 :]
            else:
                attribut = gauche
            valeur = valeur.strip()
            # « "SaamBiz" (Raw: "SaamBiz") » → SaamBiz
            if valeur.startswith('"'):
                fin = valeur.find('"', 1)
                valeur = valeur[1:fin] if fin > 0 else valeur.strip('"')
            # Booléens compilés par aapt2 : 0xffffffff = vrai, 0x0 = faux.
            elif valeur.startswith("(type 0x12)"):
                valeur = "false" if valeur.endswith("0x0") else "true"
            lignes.append(f"{element}\t{attribut}\t{valeur}")
    return lignes


def main():
    if len(sys.argv) == 2 and sys.argv[1] == "--aapt2":
        lignes = lire_aapt2(sys.stdin)
        for l in lignes:
            print(l)
        return 0 if lignes else 1
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    with open(sys.argv[1], "rb") as f:
        donnees = f.read()
    lignes = []
    # Le magique AXML distingue sans ambiguïté le manifeste d'un APK de celui,
    # en protobuf, d'un App Bundle.
    if len(donnees) >= 4 and struct.unpack_from("<I", donnees, 0)[0] == AXML_MAGIQUE:
        lignes = lire_axml(donnees)
    else:
        parcourir(donnees, lignes)
    if not lignes:
        print("✖ manifeste illisible (format inattendu)", file=sys.stderr)
        return 1
    for l in lignes:
        print(l)
    return 0


if __name__ == "__main__":
    sys.exit(main())
