# oslotraffic

Analisi del dataset TRAFFIC, cioe 500 ore di misura della qualita dell'aria alla
stazione di Alnabru (Oslo): logaritmo del PM10, logaritmo delle auto passate,
temperatura a 2 metri, velocita e direzione del vento, gradiente di temperatura
fra 25 e 2 metri, ora del giorno e numero del giorno.

Il quaderno `analisi_definitiva.ipynb` ripercorre i punti della consegna
(importazione e variabili derivate, analisi descrittiva, variabile anno, classi
di PM10 e di temperatura con profili riga e colonna e analisi per livelli,
regressione delle due variabili di temperatura per stagione) e aggiunge la
regressione del PM10 sul vento, l'analisi dei cluster e la PCA.

Per eseguirlo basta tenere `TRAFFIC.txt` nella stessa cartella del quaderno; le
librerie usate sono numpy, pandas, matplotlib, scipy, statsmodels e
scikit-learn.
