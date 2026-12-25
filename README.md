# Space-J PS5 — eboot compilato da noi con GitHub Actions

Questo repository compila **Space-J per PS5 dai sorgenti**, con il porter
[Godot-PS5](https://github.com/tibelchior/Godot-PS5) e l'**SDK homebrew nativo**.
Niente SDK ufficiale Sony, niente eboot prebuilt: il motore Godot viene
compilato nel cloud GitHub e l'`eboot.bin` risultante è il nostro.

Dentro c'è già tutto:

- `space-j/` — il progetto Godot aggiornato (menu controller GIOCA/ESCI,
  stick sinistro muovi / destro guarda, salto X/touchpad, vibrazioni),
  con icona e wallpaper PS5 in `space-j/ps5/`.
- `.github/workflows/build-spacej-ps5.yml` — il workflow che fa la build.

## Cosa devi fare tu, Francesco

1. Vai su [github.com](https://github.com) e crea un **nuovo repository**
   (va bene privato, nome a scelta, es. `spacej-ps5-build`).
   **Non** aggiungere README, .gitignore o licenza dalla pagina di creazione:
   deve nascere vuoto.
2. Scompatta `spacej-github-actions.zip` sul Mac.
3. Carica **tutto il contenuto** della cartella scompattata nel repository.
   Due modi:
   - **Dal browser**: nella pagina del repo vuoto, "uploading an existing
     file", trascina dentro le cartelle `.github` e `space-j` e i file
     `README.md` e `.gitignore`. Attenzione: il browser a volte nasconde le
     cartelle che iniziano con il punto (`.github`): se non riesci a
     trascinarla, usa il terminale.
   - **Dal terminale** (consigliato, sicuro):
     ```bash
     cd cartella-scompattata
     git init
     git add .
     git commit -m "Space-J PS5 build"
     git branch -M main
     git remote add origin https://github.com/TUO-NOME/TUO-REPO.git
     git push -u origin main
     ```
4. Nel repository vai nella scheda **Actions**. Se GitHub chiede di abilitare
   i workflow, conferma ("I understand my workflows, enable them").
5. A sinistra scegli **"Build Space-J PS5 (eboot nostro)"**, poi
   **Run workflow** → **Run workflow**.
6. Aspetta. La prima volta la toolchain da sola può richiedere **1-2 ore**,
   poi setup, motore e titolo. Il job ha un limite di 6 ore.
   Puoi chiudere la pagina e tornare dopo: la build continua nel cloud.
7. Quando il run è verde, aprilo e in fondo, in **Artifacts**, scarica
   **`SpaceJ-PPSA99902-title`**: dentro c'è la cartella titolo `PPSA99902`
   con il nostro `eboot.bin` compilato dai sorgenti.
8. Con quella cartella crei il FPKG con **UltraPack** come hai fatto per
   Hello PS5, poi lo installi sulla PS5 con ElNino + Kstuff attivi
   (chiavetta o queue nexHEN).

## Limiti onesti, leggili prima

- **Prima build lunga**: toolchain 1-2 ore. I run successivi possono
  riusare la cache, ma la cache GitHub ha un limite totale di **10 GB**
  per repository e toolchain + sorgenti Godot potrebbero superarlo:
  in quel caso ogni run rifà tutto da zero.
- **Disco del runner**: il porter chiede "decine di GB". Il workflow libera
  spazio rimuovendo tool inutili, ma il disco GitHub resta limitato:
  la build potrebbe fallire per spazio esaurito.
- **x86-64 non testato dall'autore**: il porter è stato usato su Mac
  Apple Silicon; i runner GitHub sono x86-64. Lo script gestisce già
  la differenza di architettura, ma nessuno garantisce che vada tutto liscio.
- **Potrebbe fallire**, soprattutto la prima volta. Se succede: apri il run
  rosso, copia le ultime righe del log del passo fallito e mandamele.
  Non ricominciare a caso: dal log capiamo dove si è bloccato.
- Il risultato è una **cartella titolo**, non un `.pkg`: il FPKG lo crei
  tu con UltraPack, come per Hello.
- La GIF tunnel è di un autore terzo (Giphy): per uso personale sulla tua
  PS5 va bene, prima di una pubblicazione commerciale va sostituita o
  verificata nei diritti.

## Come funziona il workflow

1. Libera disco sul runner `ubuntu-latest`.
2. Clona `tibelchior/Godot-PS5`.
3. `build.sh` tiene toolchain e sorgenti in due volumi Docker
   (`godotps5-toolchain` e `godotps5-work`): il workflow li crea come
   bind-mount su `.cache/` così `actions/cache` può salvarli.
4. `./build.sh toolchain` → `./build.sh setup` →
   `./build.sh engine gdscript` →
   `./build.sh title space-j --id PPSA99902 --name "Space-J"`.
5. Carica `dist/PPSA99902` come artifact.
