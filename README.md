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
scikit-learn. Gli output salvati vengono da una sola esecuzione lineare (i
contatori vanno da 1 a 48) e il file `TRAFFIC.docx` della consegna non e
versionato: il quaderno lo cita, non lo incorpora.
