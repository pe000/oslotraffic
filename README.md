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

## Programma SAS (`analisi_consegna.sas`)

I cinque punti della consegna sono tradotti in un programma SAS 9.4 autonomo, che
produce un report HTML (`consegna_sas.html`) con tabelle e grafici.

Per eseguirlo servono due file nella stessa cartella: `TRAFFIC.txt` e
`analisi_consegna.sas`. La prima assegnazione e `%let cartella = /home/&sysuserid;`,
cioe la home dell'utente su un SAS in ambiente Unix come SAS OnDemand for Academics;
su Windows va cambiata in `%let cartella = C:\cartella;`. Se il percorso e sbagliato
il programma lo dice subito, perche un `DATA _NULL_` controlla che `TRAFFIC.txt`
esista e stampa un messaggio esplicito nel log.

La seconda assegnazione e `%let destinazione = INLINE;`. Con `INLINE` le tabelle e i
grafici compaiono dentro il notebook, che e il comportamento giusto per il kernel
SAS di Jupyter; con `FILE` il programma scrive un report HTML
(`consegna_sas.html`) nella stessa cartella, come serve in SAS Studio o in SAS
Enterprise Guide.

Nel kernel SAS del browser, dopo aver caricato i due file nella home, basta una
cella:

```sas
%include "/home/nomeutente/analisi_consegna.sas";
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
  sull'uguaglianza delle pendenze e la diagnostica dei residui.

I numeri da ritrovare nel log, per verificare che il programma giri sui dati
giusti: 500 ore; classi del gradiente 141, 108, 124 e 127; chi-quadro 26,14
(temperatura), 57,80 (gradiente) e 39,19 (vento), con V di Cramer 0,132, 0,196 e
0,162; celle oltre la soglia di Bonferroni 1, 4 e 2; eta quadro della ANOVA delle
auto 0,120; Rayleigh Z = 31,72; pendenze stagionali +0,750 (Autunno), -0,677
(Inverno) e -2,409 (Primavera), con R quadro 0,039, 0,010 e 0,282.

Due avvertenze. Le classi di rango sono costruite con i ranghi di `PROC RANK` e la
formula esplicita `floor((rango - 1) * 4 / n) + 1`, la stessa del quaderno: usando
`PROC RANK GROUPS=4` SAS applica la propria ripartizione e con i pareggi puo
spostare qualche osservazione. Le sezioni 6-13 del quaderno non sono ancora in SAS:
cluster, PCA e modello multiplo sono il passo successivo, e due analisi
(silhouette e parallel analysis) non hanno un equivalente diretto in SAS 9.4. Gli output salvati vengono da una sola esecuzione lineare (i
contatori vanno da 1 a 48) e il file `TRAFFIC.docx` della consegna non e
versionato: il quaderno lo cita, non lo incorpora.
