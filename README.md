# oslotraffic

Analisi del dataset TRAFFIC, cioe 500 ore di misura della qualita dell'aria alla
stazione di Alnabru (Oslo): logaritmo del PM10, logaritmo delle auto passate,
temperatura a 2 metri, velocita e direzione del vento, gradiente di temperatura
fra 25 e 2 metri, ora del giorno e numero del giorno.

Il quaderno `analisi_definitiva.ipynb` ripercorre i punti della consegna
(importazione e variabili derivate, analisi descrittiva, variabile anno, classi
di PM10 e di temperatura con profili riga e colonna e analisi per livelli,
regressione delle due variabili di temperatura per stagione) e poi aggiunge:

- la regressione del PM10 sulla velocita del vento;
- l'analisi dei cluster con il metodo di Ward, con la scelta di k, la
  correlazione cofenetica dei metodi di collegamento, la silhouette per k da 2 a
  6, la stabilita misurata con ricampionamento bootstrap (indice ARI) e la
  validazione su variabili non usate per il clustering;
- la PCA, con il confronto dei criteri di ritenzione (Kaiser, asta spezzata,
  parallel analysis di Horn, MAP di Velicer, test di Bartlett), l'indice KMO con
  gli MSA per variabile, la regola dell'80 per cento della varianza, il confronto
  dei piani due a due e la lettura delle prime cinque componenti, con la
  comunalita di ogni variabile sia a tre sia a cinque componenti;
- la direzione del vento e l'ora del giorno tradotte in parole: la rosa dei venti a
  16 settori con il PM10 mediano per settore, il controllo che i gradi non siano
  quantizzati, e una tabella che legge ogni componente principale in termini di
  orario ("verso le 14:45") e di direzione ("vento da nord-est, 44 gradi");
- una regressione lineare multipla che dice quali variabili spostano il PM10 a
  parita delle altre, con beta standardizzati e VIF;
- l'effetto del fine settimana, letto come controprova del ruolo del traffico;
- l'interazione fra traffico e vento, cioe come il vento cambia l'effetto delle
  auto sul PM10;
- i controlli di robustezza del modello (errori standard HC3, HAC e raggruppati
  per giorno, Breusch-Pagan, Durbin-Watson e Breusch-Godfrey, Jarque-Bera,
  distanza di Cook, prova RESET, confronto dei modelli con AIC, BIC e prove F
  annidate);
- il benchmark algebrico della regressione del punto 5: siccome il gradiente e
  T(25 m) - T(2 m), la temperatura a 25 m si ricava esattamente, e la pendenza
  osservata si confronta con quella che la sola struttura di covarianza impone,
  (rho k - 1) / (k^2 + 1 - 2 rho k);
- una sezione sui limiti del campione (campione troncato al semestre novembre -
  maggio con la probabilita di un campione casuale, nessun confronto con i limiti
  di legge, copertura, anno e stagione confusi, dipendenza fra le ore, censura,
  armoniche standardizzate separatamente).

Ogni figura e preceduta da una cella di testo che dichiara cosa c'e in ascissa e
cosa in ordinata, le celle di calcolo sono separate da quelle dei grafici e ogni
sezione si chiude con le conclusioni.

Il quaderno si apre con la provenienza dei dati: enuncia la consegna al proprio
interno, registra l'impronta md5 e sha256 di `TRAFFIC.txt` e dichiara che la
consegna copre ottobre 2001 - agosto 2003 mentre il campione copre solo il
semestre novembre 2001 - maggio 2003.

Per eseguirlo basta tenere `TRAFFIC.txt` nella stessa cartella del quaderno; le
librerie usate sono numpy, pandas, matplotlib, scipy, statsmodels e
scikit-learn.

## Programma SAS (`analisi_traffic.sas`)

Tutti i punti della consegna e le sezioni 6-13 del quaderno stanno in un unico
programma SAS 9.4, che produce un report HTML (`analisi_traffic.html`) con tabelle e
grafici. Il file e diviso in quattro parti, nell ordine del quaderno: punti 1-5,
sezione 6, sezioni 7 e 8, sezioni 9-13.

Per eseguirlo servono due file nella stessa cartella: `TRAFFIC.txt` e
`analisi_traffic.sas`. La macro variabile che conta e `%let cartella = /home/&sysuserid;`,
cioe la home dell'utente su un SAS in ambiente Unix come SAS OnDemand for Academics;
su Windows va cambiata in `%let cartella = C:\cartella;`. Se il percorso e sbagliato
il programma lo dice subito, perche un `DATA _NULL_` controlla che `TRAFFIC.txt`
esista e stampa un messaggio esplicito nel log, con il percorso cercato.

Il programma apre una destinazione `ODS HTML` e la chiude alla fine, quindi scrive un
report completo (`analisi_traffic.html`, con le immagini accanto) dentro `&cartella`:
si legge anche dopo, e si puo consegnare cosi com e. Non e la destinazione `ODS HTML5`
che l'ambiente tiene gia aperta: se il programma la chiudesse, SAS OnDemand risponde
`ERROR: Insufficient authorization to access .../sashtml.htm`, perche il file di
output di SAS Studio sta in una cartella del server applicativo dove non si puo
scrivere. Chiudendo solo la destinazione che ha aperto, il problema non si presenta.

Nel codice i commenti stanno in fondo alla riga che spiegano, tutti nella forma
`/* testo */` e mai nella forma `* testo;`. Due ragioni. La prima e che il carattere `*`
non e un commento dappertutto: in `PROC IML` e la moltiplicazione fra matrici, in `PROC SQL`
e un errore di sintassi, quindi la forma con l asterisco avrebbe costretto a due convenzioni
diverse nello stesso file. La seconda e che `* testo;` finisce con un punto e virgola, e
quel punto e virgola viene riletto come fine di istruzione: se un apice e sbilanciato da
qualche parte, i commenti con l asterisco trascinano l errore molto piu lontano di un
commento `/* */`, che viene tolto prima ancora di essere analizzato.

Nessun commento contiene apostrofi, per la ragione spiegata piu sotto: un apice
sbilanciato apre una stringa e si mangia le righe che seguono. Il file ne ha 802, sempre
in numero pari, e nessuna riga ne ha un numero dispari.

### Il preambolo italiano di SAS Studio

Se il log comincia con `NOTE: The quoted string currently being processed has become more
than 262 bytes long`, seguito da `NOTE 49-169` su ogni `title` e da centinaia di
`ERROR: The text expression length (65xxx) exceeds maximum length (65534)`, il programma
non e nemmeno arrivato al compilatore: il colpevole e la riga 67 del preambolo che SAS
Studio aggiunge da solo prima del codice, quella che in italiano dice
`%put %bquote(NOTE: le istruzioni ODS nell'ambiente di SAS Studio ...)`. L apostrofo di
`nell'ambiente` non e mascherato, apre una stringa che nessuno chiude, e `%bquote(` si
mangia il resto della sottomissione: l intero file finisce in un unica espressione di
testo, che a 65534 caratteri viene troncata. Tre prove nel log: il `%put` della riga 67
non stampa niente, non compare neanche una nota di un passo dati, e la prima lunghezza
tratta e 65960, cioe quasi esattamente la dimensione del file.

La prova piu netta e la riga 70 del log: SAS segnala `NOTE 49-169` su
`options ... missing='.';`, con il trattino che comincia subito dopo l apice di chiusura.
Quell avvertimento li non compare mai in una sessione sana, perche dopo `'.'` viene un
punto e virgola, non un identificatore. Compare solo se l apice che chiude la stringa non
e quello che sembra, cioe se gli apici del file sono accoppiati uno sfalsato rispetto a
come sono scritti.

Rimedio dentro il file, che e quello adottato: la prima riga del programma e un apice
seguito da un punto e virgola. Quell apice chiude la stringa che il preambolo lascia
aperta, e da li in poi tutti gli apici del file tornano ad accoppiarsi come sono scritti.
Costa una sola istruzione non valida all inizio, quindi una riga rossa nel log, e niente
altro.

Attenzione: quella riga rende il file adatto a un SAS Studio con interfaccia italiana.
Se un giorno la riga 67 del log diventa inglese (`NOTE: ODS statements in the SAS Studio
environment may disable some output features.`), la riga va tolta, perche senza la stringa
aperta dal preambolo sarebbe lei ad aprirne una. Per questo il file ha 803 apostrofi,
numero dispari: e voluto.

Nel kernel SAS del browser, dopo aver caricato i due file nella home, basta una
cella:

```sas
%include "/home/nomeutente/analisi_traffic.sas";
```

I quartili usano `PCTLDEF=5`, che in SAS e il valore predefinito, quindi coincidono
con quelli del quaderno.

Cosa contiene:

- **punto 1**: lettura del file con `INFILE DLM='09'x DSD` e conversione esplicita
  della virgola decimale, controllo di righe e valori mancanti, controllo
  dell'ordinamento per giorno e ora, variabili derivate (data, anno, mese, stagione,
  armoniche di direzione e ora, PM10 e auto sulla scala originale, episodio);
- **punto 2**: `PROC MEANS` con tutti i quartili, medie geometriche, matrice di
  correlazione con `PROC CORR`, direzione media circolare e test di Rayleigh,
  `PROC UNIVARIATE` con test di normalita, istogrammi e nuvola PM10-vento;
- **la direzione del vento in parole**, prima di usarla come variabile: controllo che
  i gradi siano una misura fine e non un valore arrotondato, i tre gradi piu
  frequenti, e la tabella dei 16 settori della rosa a 16 punte con ore, vento medio e
  PM10 mediano, con il grafico a barre nell ordine della rosa che mostra le due
  famiglie di vento;
- **punto 3**: anno ricavato dal contatore dei giorni, `PROC FREQ` di anno e mese,
  medie per anno, boxplot per anno;
- **punto 4**: quattro classi di rango con i pari al rango medio, tabelle a incrocio
  con chi-quadro, valori attesi, residui di Pearson e residui aggiustati calcolati
  nella formula corretta, profili di riga e di colonna, analisi descrittiva per
  livello, ANOVA con eta quadro, Kruskal-Wallis;
- **punto 5**: regressione di `temp2m` su `dt_temp` per stagione con
  `PROC REG / CLB`, la tabella compatta con n, intercetta, pendenza, errore
  standard, t, p, IC 95 per cento e R quadro, il benchmark algebrico della
  temperatura a 25 m, la regressione interpretabile `temp2m` su `t25`, la prova F
  sull'uguaglianza delle pendenze e la diagnostica dei residui;
- **appendice**: lo scarto massimo del PM10 dal numero intero e il primo quartile
  delle auto sotto tre convenzioni, cioe `PCTLDEF=5` (la predefinita), `PCTLDEF=3` e
  la regola lineare di numpy ricostruita a mano dai valori ordinati, per mostrare che
  il quartile dipende dalla convenzione mentre la mediana no. Gli altri numeri
  dell'appendice del quaderno, cioe finestra, giorni distinti e copertura, sono nella
  sezione 13.

I numeri da ritrovare nel log, per verificare che il programma giri sui dati
giusti: 500 ore; classi del gradiente 141, 108, 124 e 127; chi-quadro 26,14
(temperatura), 57,80 (gradiente) e 39,19 (vento), con V di Cramer 0,132, 0,196 e
0,162; celle oltre la soglia di Bonferroni 1, 4 e 2; eta quadro della ANOVA delle
auto 0,120; Rayleigh Z = 31,72; pendenze stagionali +0,750 (Autunno), -0,677
(Inverno) e -2,409 (Primavera), con R quadro 0,039, 0,010 e 0,282; 354 gradi
distinti con l'8 per cento di multipli di dieci; 229 ore (45,8 per cento) da
nord-est, est-nord-est ed est e 141 (28,2 per cento) da sud-sud-ovest, sud-ovest e
ovest-sud-ovest, con il settore nord-ovest vuoto; primo quartile delle auto 521,999
con `PCTLDEF=5`, 518,998 con `PCTLDEF=3` e 523,500 con la regola di numpy, mentre la
mediana resta 1851,497 in tutte e tre; scarto massimo del PM10 dal numero intero
0,0011.

Tre avvertenze. Le classi di rango sono costruite con i ranghi di `PROC RANK` e la
formula esplicita `floor((rango - 1) * 4 / n) + 1`, la stessa del quaderno: usando
`PROC RANK GROUPS=4` SAS applica la propria ripartizione e con i pareggi puo
spostare qualche osservazione.

I profili di riga e di colonna non si chiedono con `ROW` e `COL`: `PROC FREQ` non li
conosce e risponde `ERROR 22-322` con una lista di opzioni in cui compaiono solo
`NOROW`, `NOCOL`, `NOCUM` e `NOPERCENT`. Le percentuali di riga e di colonna sono in
realta gia attive per impostazione predefinita e quelle negative servono a toglierle:
per vedere solo loro si scrive `NOPERCENT`.

Le statistiche di `PROC MEANS` hanno nomi inglesi obbligatori (`N`, `MEAN`, `CSS`,
`STD`, `MEDIAN`): `output ... media=qualcosa` non e una variabile ma un nome di
statistica inesistente, e SAS si ferma.

### Sezione 6 e sezioni 9-13

Occupano la seconda e la quarta parte del programma, dopo la preparazione comune dei
dati: un solo `DATA` legge il file, ricava le variabili derivate e le rende
disponibili a tutte le parti.

| sezione del quaderno | come e tradotta |
|---|---|
| 6. regressione del PM10 sul vento | `PROC REG` con `CLB DW ACOV HCCMETHOD=3`, Breusch-Pagan ricostruito dalla regressione ausiliaria, robustezza senza le 8 ore censurate |
| 9. modello multiplo | `PROC REG` con `VIF STB`, quattro prove `TEST` annidate, `exp(b)` meno 1 ricavato da `OUTEST`, correlazioni semplici per il confronto |
| 10. fine settimana | indicatrice ricavata da `WEEKDAY`, `PROC NPAR1WAY`, modello con e senza indicatrice, sei indicatrici di mese, AIC e BIC ricostruiti sulla log-verosimiglianza |
| 11. interazione | variabili centrate con le medie del campione, prodotto, prova F, effetto del traffico secondo il vento |
| 12. robustezza | `PROC SURVEYREG` con `CLUSTER giorno` e prove di Wald, `SPEC` per il RESET, `DW`, `INFLUENCE`, Jarque-Bera dai momenti, autocorrelazione sulle sole ore consecutive |
| 13. limiti | copertura, mesi assenti, probabilita della restrizione calcolata sul calendario, censura ed episodi |

Numeri da ritrovare: chi quadro di Breusch-Pagan 8,91 con p 0,0028; AIC e BIC dei tre
modelli 1214,99 e 1252,92, 1182,85 e 1224,99, 1135,74 e 1203,18; Jarque-Bera 5,30 con
p 0,0708; effetto del traffico fra +3,4 per cento (vento 1) e +81,1 per cento (vento
9); raddoppiare le auto +18,2 per cento; probabilita della restrizione 10^-67 e
10^-109.

**Tre cose dichiarate come assenti, per non far finta che ci siano.** Gli errori
standard HAC alla Newey-West non hanno una procedura nativa in SAS 9.4 (`PROC REG`
offre HC0-HC3, `PROC SURVEYREG` gli errori a grappolo): nel programma c e la versione
a grappolo, che e anche la piu prudente. Il test di Breusch-Godfrey non e nativo: al
suo posto c e l'autocorrelazione fra le ore davvero consecutive, che il quaderno
considera comunque la misura piu onesta.

### Sezioni 7 e 8

Occupano la terza parte del programma. In testa al file ci sono `seme` per i
ricampionamenti e due contatori di repliche (`repliche_righe` e `repliche_giorni`,
entrambi a 100) che si possono alzare senza toccare il resto.

| sezione del quaderno | come e tradotta |
|---|---|
| 7. metodo e scelta di k | `PROC CLUSTER METHOD=WARD CCC PSEUDO` con la storia dei raggruppamenti, `PROC TREE NCLUSTERS=3`, profili medi per gruppo, Kruskal-Wallis e Mann-Whitney a due a due, incroci con stagione ed episodi, giorni distinti toccati da ogni gruppo |
| 7. silhouette | scritta a mano in `PROC IML` sulla matrice completa delle distanze euclidee in nove dimensioni, per k da 2 a 6 |
| 7. stabilita | `PROC SURVEYSELECT` con reimmissione sulle righe e senza reimmissione sull'80 per cento dei giorni, poi di nuovo Ward e average, e l'indice ARI calcolato in `PROC SQL` con la formula aggiustata |
| 8. estrazione | `PROC FACTOR METHOD=PRIN N=5 PRIORS=ONE MSA SCREE` come output ufficiale, e in `PROC IML` autovalori, carichi, KMO, MSA, MAP di Velicer e parallel analysis di Horn con 1000 repliche |
| 8. criteri | tabella unica con autovalori, varianza cumulata, asta spezzata, soglia della parallel analysis, Kaiser, numero di componenti tenute da ciascun criterio e test di Bartlett sulle componenti rimaste |
| 8. lettura | comunalita a tre e cinque componenti, quota di varianza del PM10 sui piani PC1-PC2 e PC1-PC3, tabella che legge ogni componente in orari e direzioni della rosa dei venti, punteggi, quota di varianza che sta fra i gruppi sui tre piani, biplot |

I carichi calcolati in `PROC IML` sono riportati con il segno che rende positivo il
carico di valore assoluto piu grande di ogni componente. E la convenzione di numpy
e di scikit-learn, quindi i numeri e le etichette coincidono con quelli del
quaderno; l'output di `PROC FACTOR` puo mostrare qualche componente con i segni
girati, che e lo stesso asse letto nel verso opposto.

Numeri da ritrovare: 500 ore e 273 giorni distinti; gruppi di 174, 112 e 214 ore;
silhouette media 0,175 con k = 2, 0,180 con k = 3 e 0,157 con k = 4, con 38 ore a
silhouette negativa; ARI medio intorno a 0,74 per Ward e 0,18 per average togliendo
il 20 per cento dei giorni, e intorno a 0,65 per il bootstrap sulle righe;
autovalori 2,595, 1,613, 1,326, 0,983 e 0,702 con varianza cumulata 28,83, 46,76,
61,49, 72,41 e 80,21 per cento; KMO 0,587 con MSA fra 0,359 e 0,757; carichi del
logaritmo del PM10 su PC1, PC2 e PC3 pari a 0,358, 0,223 e 0,655, con 0,178 sul
piano PC1-PC2 e 0,557 sul piano PC1-PC3; componenti tenute 3 per Kaiser, 3 per la
parallel analysis, 0 per l'asta spezzata e 1 per il MAP; prima componente leggibile
come le 14:45 con forza 0,83, seconda come vento da nord-est a 44 gradi con forza
1,06, terza debole su entrambi gli assi, quarta come le 08:24 con forza 0,82,
quinta debole; quota di varianza che sta fra i gruppi 60,59 per cento sul piano
PC1-PC2 e 41,58 per cento sul piano PC1-PC3.

**Cosa resta fuori, e perche.** La correlazione cofenetica non e
calcolata: `PROC CLUSTER` non la stampa e ricavarla richiederebbe di risalire i nomi
dei nodi dell'albero. Al suo posto ci sono i tre criteri nativi di SAS (CCC,
pseudo-F e pseudo-t quadro) e, soprattutto, la silhouette e la stabilita, che il
quaderno dichiara come la verifica che conta davvero. Il metodo di collegamento non
e messo in gara: e dichiarato a priori (Ward, perche lo scopo e una dissezione in
gruppi compatti), e il confronto con average serve solo a mostrare che uno dei due
regge il ricampionamento e l'altro no.

## Nota su output e file della consegna

Gli output salvati nel quaderno vengono da una sola esecuzione lineare (i
contatori vanno da 1 a 48) e il file `TRAFFIC.docx` della consegna non e
versionato: il quaderno lo cita, non lo incorpora.
