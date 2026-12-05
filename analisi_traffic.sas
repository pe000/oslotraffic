'; /* chiude l apice lasciato aperto dal preambolo italiano di SAS Studio, riga 67 del log.
      in SAS Studio in inglese quella riga non ha l apice e queste due righe vanno tolte */

options nodate nonumber ls=128 ps=66 missing='.'; /* opzioni di stampa */

%let cartella = /home/&sysuserid; /* cartella di lavoro, si adatta al nome utente */
%let seme = 20240101; /* seme comune a tutte le estrazioni casuali */
%let repliche_righe = 100; /* repliche quando si ricampionano le singole ore */
%let repliche_giorni = 100; /* repliche quando si ricampionano i giorni */

data _null_; /* controllo che il file dei dati esista */
    if fileexist("&cartella/TRAFFIC.txt") = 0 then
        put "ERRORE: TRAFFIC.txt non si trova in &cartella, cambiare la macro variabile cartella"; /* messaggio esplicito */
run;

filename traffic "&cartella/TRAFFIC.txt"; /* nome logico con cui il passo dati legge il file */

ods graphics on / width=16cm; /* grafici attivi, larghezza fissa per il report */
ods html path="&cartella" gpath="&cartella" file="analisi_traffic.html" style=htmlblue; /* report html nella cartella */

title1 'Analisi del dataset TRAFFIC';

title2 'Preparazione: lettura del file e variabili derivate';

data work.grezzo; /* lettura del file tabulato, da testo a numeri */
    infile traffic dlm='09'x dsd truncover lrecl=32767; /* tabulazioni, campi vuoti ammessi, righe lunghe fino a 32767 */
    length c1-c8 $32; /* otto colonne di testo da 32 byte */
    input c1-c8; /* lettura dei campi */
    array testo[8] $ c1-c8; /* gli stessi campi visti come testo */
    array numero[8] log_pm10 log_auto temp2m vento dt_temp dir ora giorno; /* i corrispondenti numerici da riempire */
    do k = 1 to 8; /* ciclo sugli otto campi, uno per uno */
        testo[k] = compress(testo[k], '0123456789,.-', 'k'); /* tiene solo cifre, virgola, punto e segno meno */
        numero[k] = input(tranwrd(testo[k], ',', '.'), best32.); /* virgola decimale in punto, poi conversione in numero */
    end;
    drop k c1-c8; /* via le variabili di servizio */
    if missing(log_pm10) and missing(giorno) then delete; /* scarta la riga vuota in fondo al file */
    id = _n_; /* numero d ordine della riga nel file */
run;

proc sort data=work.grezzo out=work.ordinato; /* ordine cronologico per giorno e ora */
    by giorno ora;
run;

data work.traffic; /* variabili derivate, il dataset su cui lavora tutto il resto */
    set work.ordinato; /* parte dal file riordinato */
    length stagione $9; /* lunghezza fissa per i nomi delle stagioni */
    data_mis = '01OCT2001'd + (giorno - 1); /* il giorno 1 corrisponde al primo ottobre 2001 */
    format data_mis date9.; /* stampa la data come 01OCT2001 e non come numero */
    anno = year(data_mis); /* anno, mese e stagione ricavati dalla data */
    mese = month(data_mis); /* mese da 1 a 12 */
    if mese in (12, 1, 2) then stagione = 'Inverno'; /* inverno dicembre, gennaio e febbraio */
    else if mese in (3, 4, 5) then stagione = 'Primavera';
    else if mese in (6, 7, 8) then stagione = 'Estate';
    else stagione = 'Autunno';
    seno = sin(dir * constant('pi') / 180); /* componente est ovest della direzione del vento */
    coseno = cos(dir * constant('pi') / 180); /* componente nord sud della direzione del vento */
    seno_ora = sin((ora - 1) * constant('pi') / 12); /* componente ciclica dell ora, periodo di 24 */
    coseno_ora = cos((ora - 1) * constant('pi') / 12); /* mezzanotte e mezzogiorno agli estremi */
    pm10 = exp(log_pm10); /* il file contiene logaritmi, si torna alla scala grezza */
    auto = exp(log_auto); /* idem per il numero di auto */
    scarto = abs(pm10 - round(pm10)); /* controllo che il PM10 del file sia gia intero */
    episodio = (pm10 > 100); /* ore sopra la soglia di 100 microgrammi */
    weekend = (weekday(data_mis) in (1, 7)); /* sabato e domenica */
    m2 = (mese = 2); /* indicatrici di mese per la sezione 10 */
    m3 = (mese = 3);
    m4 = (mese = 4);
    m5 = (mese = 5);
    m11 = (mese = 11);
    m12 = (mese = 12);
    punto = _n_; /* chiave per riattaccare i gruppi del clustering */
    label log_pm10 = 'logaritmo del PM10'
          log_auto = 'logaritmo delle auto passate'
          temp2m = 'temperatura a 2 m (gradi C)'
          vento = 'velocita del vento (metri al secondo)'
          dt_temp = 'gradiente 25 m - 2 m (gradi C)'
          dir = 'direzione di provenienza del vento (gradi)'
          ora = 'ora del giorno'
          giorno = 'numero del giorno dal 1 ottobre 2001'
          data_mis = 'data ricavata dal numero del giorno'
          stagione = 'stagione'
          seno = 'seno della direzione (vento da est +1, da ovest -1)'
          coseno = 'coseno della direzione (vento da nord +1, da sud -1)'
          seno_ora = 'seno dell ora (ore 6 +1, ore 18 -1)'
          coseno_ora = 'coseno dell ora (mezzanotte +1, mezzogiorno -1)'
          pm10 = 'PM10 (microgrammi per metro cubo)'
          auto = 'auto passate in un ora'
          scarto = 'scarto del PM10 dal numero intero'
          episodio = '1 se il PM10 supera 100'
          weekend = '1 nelle ore di fine settimana';
run;


proc means data=work.traffic noprint; /* somme dei quadrati e medie per gli R quadro calcolati a mano */
    var log_pm10 log_auto vento;
    output out=work.momenti(drop=_type_ _freq_)
        css=sst_pm sst_auto sst_vento mean=media_pm media_auto media_vento;
run;

proc sql noprint; /* estrae i momenti in macro variabili */
    select sst_pm, media_auto, media_vento into :sst_pm, :media_auto, :media_vento
    from work.momenti;
    select count(*) into :n_ore from work.traffic;
quit;

%macro indici(modello=, nome=, k=); /* AIC e BIC a partire dalla somma dei quadrati dei residui */

    proc reg data=work.traffic noprint; /* stima del modello arrivato come testo */
        model &modello;
        output out=work.residui_&nome r=residuo_&nome; /* residui per il calcolo della somma dei quadrati */
    run;
    quit;

    proc sql noprint; /* una riga di riassunto sui residui */
        select count(*), sum(residuo_&nome ** 2) into :quante, :somma
        from work.residui_&nome;
    quit;

    data work.ic_&nome; /* una riga per modello con gli indici */
        length modello $16;
        modello = "&nome";
        n_oss = &quante;
        k_parametri = &k;
        sse = &somma;
        aic = n_oss * (log(2 * constant('pi')) + log(sse / n_oss) + 1) + 2 * k_parametri; /* AIC gaussiano */
        bic = aic - 2 * k_parametri + k_parametri * log(n_oss); /* BIC come AIC piu il costo dei parametri */
        label n_oss = 'ore' k_parametri = 'parametri stimati'
              sse = 'somma dei quadrati dei residui' aic = 'AIC' bic = 'BIC';
    run;

%mend indici;

title1 'La risposta: cosa fa salire il PM10';

data work.per_traffico; /* classi di 500 auto all ora, l ultima aperta a 4000 e oltre */
    set work.traffic;
    classe_auto = min(8, floor(auto / 500));
run;

proc means data=work.per_traffico noprint;
    class classe_auto;
    var pm10;
    output out=work.traffico_medio mean=media lclm=inf uclm=sup n=ore;
run;

title2 'Figura 1: il PM10 medio per classi di traffico';
proc sgplot data=work.traffico_medio(where=(_type_ = 1));
    band x=classe_auto lower=inf upper=sup / transparency=0.6;
    series x=classe_auto y=media / markers;
    xaxis label='auto passate in un ora (classi di 500)';
    yaxis label='PM10 medio (microgrammi per metro cubo)';
run;

proc means data=work.traffic noprint;
    class ora weekend;
    var pm10;
    output out=work.profilo_ora mean=media lclm=inf uclm=sup n=ore;
run;

data work.profilo_ora; /* un nome leggibile al posto di zero e uno */
    set work.profilo_ora;
    length tipo_giorno $15;
    if weekend = 1 then tipo_giorno = 'fine settimana';
    else tipo_giorno = 'giorni feriali';
run;

proc sort data=work.profilo_ora; /* la banda vuole i dati ordinati per ora dentro ogni gruppo */
    by tipo_giorno ora;
run;

title2 'Figura 2: il PM10 medio nelle 24 ore, giorni feriali contro fine settimana';
proc sgplot data=work.profilo_ora(where=(_type_ = 3));
    band x=ora lower=inf upper=sup / group=tipo_giorno transparency=0.6;
    series x=ora y=media / group=tipo_giorno markers;
    xaxis label='ora del giorno' values=(1 to 24 by 2);
    yaxis label='PM10 medio (microgrammi per metro cubo)';
run;

data work.per_vento; /* classi di un metro al secondo, l ultima raccoglie da cinque in su */
    set work.traffic;
    classe_vento = min(5, floor(vento));
run;

proc means data=work.per_vento noprint;
    class classe_vento;
    var pm10;
    output out=work.vento_medio mean=media lclm=inf uclm=sup n=ore;
run;

title2 'Figura 3: il PM10 medio per classi di velocita del vento';
proc sgplot data=work.vento_medio(where=(_type_ = 1));
    band x=classe_vento lower=inf upper=sup / transparency=0.6;
    series x=classe_vento y=media / markers;
    xaxis label='velocita del vento in metri al secondo (classi di 1, 5 e oltre)' values=(0 to 5 by 1);
    yaxis label='PM10 medio (microgrammi per metro cubo)';
run;

proc reg data=work.traffic noprint outest=work.r2_fattori; /* un modello per fattore, R quadro da solo */
    traffico: model log_pm10 = log_auto / rsquare;
    vento: model log_pm10 = vento / rsquare;
    temperatura: model log_pm10 = temp2m / rsquare;
    gradiente: model log_pm10 = dt_temp / rsquare;
    ora: model log_pm10 = seno_ora coseno_ora / rsquare;
    direzione: model log_pm10 = seno coseno / rsquare;
    weekend: model log_pm10 = weekend / rsquare;
    stagione: model log_pm10 = m2 m3 m4 m5 m11 m12 / rsquare;
run;
quit;

data work.fattori; /* nomi leggibili e R quadro in per cento */
    set work.r2_fattori;
    length fattore $20;
    select (upcase(_MODEL_));
        when ('TRAFFICO') fattore = 'traffico';
        when ('VENTO') fattore = 'vento';
        when ('TEMPERATURA') fattore = 'temperatura';
        when ('GRADIENTE') fattore = 'gradiente termico';
        when ('ORA') fattore = 'ora del giorno';
        when ('DIREZIONE') fattore = 'direzione del vento';
        when ('WEEKEND') fattore = 'fine settimana';
        when ('STAGIONE') fattore = 'stagione';
        otherwise fattore = 'altro';
    end;
    r2 = 100 * _RSQ_;
    keep fattore r2;
run;

title2 'Figura 4: quanta varianza del PM10 spiega da solo ciascun fattore';
proc sgplot data=work.fattori;
    hbar fattore / response=r2 stat=sum datalabel categoryorder=respdesc;
    xaxis label='per cento della varianza del PM10 spiegato dalla sola variabile';
run;

title2 'In una riga: contano il traffico e l ora del giorno, poi la stagione, e il vento diluisce';

title1 'Parte 1: punti 1-5 della consegna';

title2 'Punto 1: righe lette, valori mancanti, minimo e massimo di ogni colonna';
proc means data=work.grezzo n nmiss min max mean maxdec=3; /* punto 1, controlli di sanita sulle colonne lette */
    var log_pm10 log_auto temp2m vento dt_temp dir ora giorno;
run;

data _null_; /* verifica che il riordino non abbia perso righe */
    set work.ordinato end=fine; /* end crea la variabile fine sull ultima riga */
    if id ne _n_ then spostate + 1; /* conta le righe che cambiano posizione */
    if fine then put 'NOTA: ore lette ' _n_ ', righe che cambiano posizione con l ordinamento per giorno e ora: ' spostate;
run;

title2 'Punto 1: prime righe con le variabili derivate';
proc print data=work.traffic(obs=6) noobs label; /* anteprima delle variabili derivate */
    var id giorno data_mis anno mese stagione log_pm10 pm10 log_auto auto episodio;
run;

title2 'Punto 2: analisi descrittiva delle colonne del file, quartili con PCTLDEF=5';
proc means data=work.traffic n nmiss mean std min q1 median q3 max skewness kurtosis maxdec=3; /* descrittive */
    var log_pm10 log_auto temp2m vento dt_temp dir ora giorno;
run;

title2 'Punto 2: PM10 e auto sulla scala originale, con i quartili';
proc means data=work.traffic n mean std min q1 median q3 max maxdec=1; /* le stesse misure sulla scala originale */
    var pm10 auto;
run;

proc means data=work.traffic noprint; /* medie dei logaritmi, servono per le medie geometriche */
    var log_pm10 log_auto;
    output out=work.medie_log(drop=_type_ _freq_) mean=media_log_pm10 media_log_auto;
run;

data work.geometriche; /* media geometrica come esponenziale della media dei logaritmi */
    set work.medie_log;
    pm10_geometrico = exp(media_log_pm10);
    auto_geometriche = exp(media_log_auto);
    label pm10_geometrico = 'media geometrica del PM10'
          auto_geometriche = 'media geometrica delle auto';
run;

title2 'Punto 2: le medie geometriche, cioe i valori tipici del PM10 e del traffico';
proc print data=work.geometriche noobs label;
    var pm10_geometrico auto_geometriche;
run;

title2 'Punto 2: matrice di correlazione di Pearson fra le cinque variabili lineari';
proc corr data=work.traffic pearson nosimple; /* correlazioni fra le variabili lineari */
    var log_pm10 log_auto temp2m vento dt_temp;
run;

proc means data=work.traffic noprint; /* medie di seno e coseno per la direzione media */
    var seno coseno;
    output out=work.circ(drop=_type_) mean=media_seno media_coseno;
run;

data work.circolare; /* direzione media circolare e test di Rayleigh */
    set work.circ;
    r_bar = sqrt(media_seno**2 + media_coseno**2); /* lunghezza del vettore risultante */
    mu = atan2(media_seno, media_coseno) * 180 / constant('pi'); /* angolo medio con la funzione a due argomenti */
    if mu < 0 then mu = mu + 360; /* angoli riportati fra 0 e 360 gradi */
    z_rayleigh = _freq_ * r_bar**2; /* statistica di Rayleigh */
    p_rayleigh = exp(-z_rayleigh); /* sotto 0,05 la direzione non e uniforme */
    label r_bar = 'lunghezza risultante (0 direzioni sparse, 1 una sola direzione)'
          mu = 'direzione media circolare (gradi di provenienza)'
          z_rayleigh = 'statistica di Rayleigh'
          p_rayleigh = 'p del test di Rayleigh';
run;

title2 'Punto 2: direzione del vento come angolo, direzione media e test di Rayleigh';
proc print data=work.circolare noobs label;
    var r_bar mu z_rayleigh p_rayleigh;
    format p_rayleigh pvalue8.4;
run;

title2 'Punto 2: forma della distribuzione del PM10, grezzo e in logaritmo';
proc univariate data=work.traffic normal; /* forma delle due distribuzioni, con la prova di normalita */
    var pm10 log_pm10;
    histogram pm10 / normal;
    histogram log_pm10 / normal;
run;

title2 'Punto 2: istogramma del PM10 con la curva normale sovrapposta';
proc sgplot data=work.traffic; /* istogramma del PM10 con la normale sovrapposta */
    histogram pm10 / binwidth=10; /* classi larghe dieci microgrammi */
    density pm10 / type=normal;
    xaxis label='PM10 (microgrammi per metro cubo)';
run;

title2 'Punto 2: PM10 contro velocita del vento';
proc sgplot data=work.traffic; /* nuvola di punti del PM10 contro il vento */
    scatter x=vento y=pm10 / markerattrs=(size=4);
    xaxis label='velocita del vento (metri al secondo)';
    yaxis label='PM10 (microgrammi per metro cubo)';
run;

title2 'Direzione del vento: la misura e fine o arrotondata a multipli di dieci?';
proc sql noprint; /* la direzione e fine o arrotondata a multipli di dieci */
    select count(*) into :n_tot from work.traffic;
    select count(distinct dir) into :n_dir from work.traffic; /* quanti gradi distinti compaiono */
    select sum(case when dir = int(dir) then 1 else 0 end) / count(*)
        into :quota_interi from work.traffic;
    select sum(case when mod(dir, 10) = 0 then 1 else 0 end) / count(*)
        into :quota_dieci from work.traffic;
    select min(dir), max(dir) into :dir_min, :dir_max from work.traffic; /* estremi osservati */
quit;

data work.diagnosi_dir; /* riassunto in una riga sola */
    valori_distinti = &n_dir;
    ore_totali = &n_tot;
    quota_interi = 100 * &quota_interi;
    quota_molteplici_dieci = 100 * &quota_dieci;
    minimo = &dir_min;
    massimo = &dir_max;
    label valori_distinti = 'gradi distinti nel file' ore_totali = 'ore nel file'
          quota_interi = 'quota di gradi interi (per cento)'
          quota_molteplici_dieci = 'quota di gradi multipli di dieci (per cento)'
          minimo = 'grado minimo' massimo = 'grado massimo';
run;

proc print data=work.diagnosi_dir noobs label;
    format quota_interi quota_molteplici_dieci 6.1;
run;

proc freq data=work.traffic noprint; /* frequenza di ogni grado di provenienza */
    tables dir / out=work.gradi_freq;
run;

proc sort data=work.gradi_freq; /* ordinati per frequenza decrescente */
    by descending count;
run;

title2 'Direzione del vento: i tre gradi piu frequenti, per escludere una direzione sola che comanda';
proc print data=work.gradi_freq(obs=3) noobs label; /* i tre gradi piu frequenti */
    var dir count percent;
    label dir = 'gradi di provenienza' count = 'ore' percent = 'quota (per cento)';
    format percent 6.1;
run;

data work.traffic; /* aggiunge il settore della rosa a sedici punte */
    set work.traffic;
    length settore $17;
    indice_dir = floor((dir + 11.25) / 22.5) + 1; /* 22,5 gradi per settore, nord al centro del primo */
    if indice_dir > 16 then indice_dir = 1; /* 360 gradi rientra nel primo settore */
    array rosa[16] $17 r1-r16 ('nord', 'nord-nord-est', 'nord-est', 'est-nord-est',
        'est', 'est-sud-est', 'sud-est', 'sud-sud-est', 'sud', 'sud-sud-ovest',
        'sud-ovest', 'ovest-sud-ovest', 'ovest', 'ovest-nord-ovest', 'nord-ovest',
        'nord-nord-ovest');
    settore = rosa[indice_dir];
    drop r1-r16 indice_dir;
    label settore = 'settore della rosa a 16 punte, da nord in senso orario';
run;

data work.rosa; /* tabella di appoggio con l ordine dei settori */
    length settore $17;
    input ordine settore $; /* due colonne */
    datalines;
1 nord
2 nord-nord-est
3 nord-est
4 est-nord-est
5 est
6 est-sud-est
7 sud-est
8 sud-sud-est
9 sud
10 sud-sud-ovest
11 sud-ovest
12 ovest-sud-ovest
13 ovest
14 ovest-nord-ovest
15 nord-ovest
16 nord-nord-ovest
;
run;

proc means data=work.traffic noprint; /* ore, vento e PM10 per settore */
    class settore;
    var vento pm10;
    output out=work.mom_settore n=ore_v ore_p mean=vento_medio pm10_medio
        median=med_v med_pm;
run;

proc sql noprint; /* riattacca i nomi dei settori nell ordine della rosa */
    create table work.per_settore as
    select a.ordine, a.settore, b.ore_v, 100 * b.ore_v / &n_tot as quota,
           b.vento_medio, b.pm10_medio, b.med_pm
    from work.rosa as a
        left join work.mom_settore(where=(_type_ = 1)) as b
        on a.settore = b.settore
    order by a.ordine;
quit;

title2 'Direzione del vento: ore, vento medio e PM10 per settore della rosa a 16 punte';
proc print data=work.per_settore noobs label;
    var ordine settore ore_v quota vento_medio pm10_medio med_pm;
    format quota 6.1 vento_medio pm10_medio med_pm 6.2;
run;

proc sql noprint; /* ore per famiglia di settori */
    select sum(case when settore in ('nord-est', 'est-nord-est', 'est') then 1 else 0 end)
        into :ore_ne from work.traffic;
    select sum(case when settore in ('sud-sud-ovest', 'sud-ovest', 'ovest-sud-ovest') then 1 else 0 end)
        into :ore_so from work.traffic;
    select sum(case when settore = 'nord-ovest' then 1 else 0 end)
        into :ore_no from work.traffic;
quit;

data work.famiglie; /* tre righe, una per famiglia */
    length famiglia $46;
    famiglia = 'da nord-est, est-nord-est ed est';
    ore = &ore_ne;
    quota = 100 * &ore_ne / &n_tot;
    output;
    famiglia = 'da sud-sud-ovest, sud-ovest e ovest-sud-ovest';
    ore = &ore_so;
    quota = 100 * &ore_so / &n_tot;
    output;
    famiglia = 'da nord-ovest';
    ore = &ore_no;
    quota = 100 * &ore_no / &n_tot;
    output;
    label famiglia = 'famiglia di settori' ore = 'ore' quota = 'quota (per cento)';
run;

title2 'Direzione del vento: due famiglie separate invece di una direzione dominante';
proc print data=work.famiglie noobs label;
    format quota 6.1;
run;

title2 'Direzione del vento: ore per settore, nell ordine della rosa a 16 punte';
proc sgplot data=work.per_settore; /* ore per settore, nell ordine della rosa */
    vbar settore / response=ore_v stat=sum datalabel;
    xaxis label='settore, da nord in senso orario'
          values=('nord' 'nord-nord-est' 'nord-est' 'est-nord-est' 'est' 'est-sud-est'
                  'sud-est' 'sud-sud-est' 'sud' 'sud-sud-ovest' 'sud-ovest'
                  'ovest-sud-ovest' 'ovest' 'ovest-nord-ovest' 'nord-ovest'
                  'nord-nord-ovest') fitpolicy=rotate;
    yaxis label='ore con vento da quel settore';
run;

title2 'Punto 3: la variabile anno ricavata dal numero del giorno';
proc freq data=work.traffic; /* punto 3, la variabile anno ricavata dal giorno */
    tables anno anno*mese / nopercent norow nocol;
run;

title2 'Punto 3: PM10 e traffico per anno';
proc means data=work.traffic n mean median min max maxdec=1; /* PM10 e traffico per anno */
    class anno;
    var pm10 log_pm10 auto;
run;

title2 'Punto 3: distribuzione del PM10 per anno';
proc sgplot data=work.traffic; /* scatole del PM10 per anno */
    vbox pm10 / category=anno;
    xaxis label='anno';
    yaxis label='PM10 (microgrammi per metro cubo)';
run;

title2 'Punto 4: ranghi con i pari al rango medio, per costruire le quattro classi';
proc rank data=work.traffic out=work.ranghi ties=mean; /* punto 4, ranghi con i pari al rango medio */
    var temp2m dt_temp vento log_pm10;
    ranks r_temp r_grad r_vento r_pm;
run;

data work.classi; /* dai ranghi alle quattro classi di uguale numerosita */
    set work.ranghi nobs=n_ore;
    classe_temp = floor((r_temp - 1) * 4 / n_ore) + 1;
    classe_grad = floor((r_grad - 1) * 4 / n_ore) + 1;
    classe_vento = floor((r_vento - 1) * 4 / n_ore) + 1;
    classe_pm = floor((r_pm - 1) * 4 / n_ore) + 1;
    drop r_temp r_grad r_vento r_pm;
    label classe_temp = 'classe di temperatura a 2 m (1 la piu fredda)'
          classe_grad = 'classe di gradiente (1 il piu negativo)'
          classe_vento = 'classe di vento (1 il piu debole)'
          classe_pm = 'classe di PM10 (1 la piu bassa)';
run;

title2 'Punto 4: numerosita delle quattro classi, attesa 141, 108, 124 e 127 per il gradiente';
proc freq data=work.classi; /* numerosita delle quattro classi */
    tables classe_temp classe_grad classe_vento classe_pm / nocum;
run;

%macro crosstab(classe=, nome=); /* tabelle di contingenza con chi quadro e residui */

    title2 "Punto 4: &nome contro le quattro classi di PM10, chi-quadro, attesi e residui";
    proc freq data=work.classi; /* chi quadro con attesi e residui */
        tables &classe * classe_pm / chisq expected deviation cellchi2 nopercent norow nocol;
    run;

    title2 "Punto 4: profili di riga e di colonna, &nome contro PM10";
    proc freq data=work.classi;
        tables &classe * classe_pm / nopercent;
    run;

    proc freq data=work.classi noprint; /* conteggi in un dataset per rifare gli attesi a mano */
        tables &classe * classe_pm / out=work.ct_&classe nopercent norow nocol;
    run;

    proc sql noprint; /* totale complessivo della tabella */
        create table work.tot_&classe as
        select sum(count) as n from work.ct_&classe;
        create table work.res_&classe as
        select a.&classe, a.classe_pm, a.count,
               b.tot_riga, c.tot_col, d.n,
               b.tot_riga * c.tot_col / d.n as attese,
               (a.count - b.tot_riga * c.tot_col / d.n) /
                   sqrt(b.tot_riga * c.tot_col / d.n) as pearson,
               (a.count - b.tot_riga * c.tot_col / d.n) /
                   sqrt(b.tot_riga * c.tot_col / d.n *
                        (1 - b.tot_riga / d.n) * (1 - c.tot_col / d.n)) as adjres
        from work.ct_&classe as a
        left join (select &classe, sum(count) as tot_riga from work.ct_&classe group by &classe) as b
            on a.&classe = b.&classe
        left join (select classe_pm, sum(count) as tot_col from work.ct_&classe group by classe_pm) as c
            on a.classe_pm = c.classe_pm
        cross join work.tot_&classe as d;
    quit;

    data work.res2_&classe; /* flag sui residui oltre la soglia di Bonferroni */
        set work.res_&classe;
        oltre_soglia = (abs(adjres) > probit(1 - 0.05 / 96)); /* 0,05 diviso 96 confronti */
        label count = 'ore osservate' attese = 'ore attese sotto indipendenza'
              pearson = 'residuo di Pearson' adjres = 'residuo aggiustato'
              oltre_soglia = '1 se supera la soglia di Bonferroni';
    run;

    title2 "Punto 4: &nome, residuo di Pearson e residuo aggiustato";
    proc print data=work.res2_&classe noobs label;
        var &classe classe_pm count attese pearson adjres oltre_soglia;
    run;

%mend crosstab;

%crosstab(classe=classe_temp, nome=temperatura);
%crosstab(classe=classe_grad, nome=gradiente);
%crosstab(classe=classe_vento, nome=vento);

title2 'Punto 4: analisi descrittiva rispetto ai livelli della classe di PM10';
proc means data=work.classi n mean std min q1 median q3 max maxdec=2; /* descrittive per classe di PM10 */
    class classe_pm;
    var temp2m dt_temp vento ora log_auto auto pm10;
run;

title2 'Punto 4: analisi descrittiva rispetto ai livelli della classe di temperatura';
proc means data=work.classi n mean std min q1 median q3 max maxdec=2;
    class classe_temp;
    var log_pm10 pm10 dt_temp vento log_auto auto;
run;

title2 'Punto 4: analisi descrittiva rispetto ai livelli della classe di gradiente';
proc means data=work.classi n mean std min q1 median q3 max maxdec=2;
    class classe_grad;
    var log_pm10 pm10 temp2m vento log_auto auto;
run;

title2 'Punto 4: analisi della varianza delle auto fra le quattro classi di PM10';
proc glm data=work.classi; /* analisi della varianza delle auto fra le classi */
    class classe_pm;
    model auto = classe_pm;
run;
quit;

proc means data=work.classi noprint; /* medie e somme dei quadrati per gruppo */
    class classe_pm;
    var auto;
    output out=work.aov_auto n=quante mean=media css=css;
run;

proc sql noprint; /* totale e media generale delle auto */
    select css into :sst_auto from work.aov_auto where _type_ = 0;
    select media into :media_auto from work.aov_auto where _type_ = 0;
quit;

data work.eta_auto; /* eta quadro ricavato dalla scomposizione */
    set work.aov_auto(where=(_type_ = 1)) end=fine;
    retain ssb 0;
    ssb = ssb + quante * (media - &media_auto)**2; /* somma dei quadrati fra i gruppi */
    if fine then do;
        eta2 = ssb / &sst_auto;
        gl_fra = _n_ - 1;
        label ssb = 'somma dei quadrati fra i gruppi' eta2 = 'eta quadro della ANOVA'
              gl_fra = 'gradi di liberta al numeratore';
        output;
    end;
run;

title2 'Punto 4: eta quadro dell analisi della varianza delle auto';
proc print data=work.eta_auto noobs label;
    var ssb gl_fra eta2;
run;

title2 'Punto 4: Kruskal-Wallis delle auto fra le quattro classi di PM10';
proc npar1way data=work.classi wilcoxon; /* alternativa non parametrica alla analisi della varianza */
    class classe_pm;
    var auto;
run;

title2 'Punto 4: PM10 grezzo fra le quattro classi di temperatura';
proc glm data=work.classi; /* PM10 grezzo fra le classi di temperatura */
    class classe_temp;
    model pm10 = classe_temp;
run;
quit;

data work.stagioni; /* elenco delle stagioni nell ordine dell anno */
    length stagione $9;
    input stagione $;
    datalines;
Inverno
Primavera
Estate
Autunno
;
run;

proc sql noprint; /* ore per stagione, comprese quelle senza dati */
    create table work.ore_stagione as
    select a.stagione, count(b.stagione) as ore
    from work.stagioni as a
        left join work.traffic as b on a.stagione = b.stagione
    group by a.stagione;
quit;

title2 'Punto 5: quante ore per stagione, comprese le stagioni senza osservazioni';
proc print data=work.ore_stagione noobs label;
    label ore = 'ore osservate' stagione = 'stagione';
run;

proc sort data=work.traffic out=work.per_stagione; /* un blocco per stagione */
    by stagione;
run;

title2 'Punto 5: regressione lineare di temp2m su dt_temp, una per stagione';
proc reg data=work.per_stagione; /* punto 5, una regressione per stagione */
    by stagione;
    model temp2m = dt_temp / clb;
run;
quit;

proc means data=work.per_stagione noprint; /* momenti della variabile dipendente */
    by stagione;
    var temp2m;
    output out=work.mom_y(drop=_type_ _freq_) n=n mean=media_y css=syy;
run;

proc means data=work.per_stagione noprint; /* momenti della variabile esplicativa */
    by stagione;
    var dt_temp;
    output out=work.mom_x(drop=_type_ _freq_) mean=media_x css=sxx;
run;

proc sql noprint; /* codevianza per stagione */
    create table work.r5 as
    select a.stagione,
           sum((a.temp2m - b.media_y) * (a.dt_temp - c.media_x)) as sxy
    from work.per_stagione as a
        left join work.mom_y as b on a.stagione = b.stagione
        left join work.mom_x as c on a.stagione = c.stagione
    group by a.stagione;
quit;

proc sort data=work.r5;
    by stagione;
run;

data work.tabella5; /* stime, errori standard, intervalli e R quadro a mano */
    merge work.mom_y work.mom_x work.r5;
    by stagione;
    pendenza = sxy / sxx; /* pendenza dei minimi quadrati */
    intercetta = media_y - pendenza * media_x;
    sse = syy - pendenza * sxy;
    mse = sse / (n - 2);
    errore = sqrt(mse / sxx);
    t_stud = pendenza / errore;
    p_valore = 2 * (1 - probt(abs(t_stud), n - 2)); /* p a due code con n meno 2 gradi di liberta */
    t_critico = tinv(0.975, n - 2);
    ic_inf = pendenza - t_critico * errore;
    ic_sup = pendenza + t_critico * errore;
    r2 = 1 - sse / syy;
    label intercetta = 'intercetta' pendenza = 'pendenza su dt_temp'
          errore = 'errore standard della pendenza' t_stud = 't'
          p_valore = 'p' ic_inf = 'IC 95 inferiore' ic_sup = 'IC 95 superiore'
          r2 = 'R quadro';
run;

title2 'Punto 5: la tabella compatta della regressione, stagione per stagione';
proc print data=work.tabella5 noobs label;
    var n intercetta pendenza errore t_stud p_valore ic_inf ic_sup r2;
    format p_valore pvalue8.4;
run;

data work.per_stagione; /* temperatura a 25 metri ricavata dal gradiente */
    set work.per_stagione;
    t25 = temp2m + dt_temp;
    label t25 = 'temperatura a 25 m ricavata: temp2m + dt_temp';
run;

proc means data=work.per_stagione noprint; /* medie e deviazioni standard delle due temperature */
    by stagione;
    var temp2m t25;
    output out=work.b_mom(drop=_type_ _freq_) mean=med_y med_25 std=sd_y sd_25;
run;

proc sql noprint; /* correlazione fra le due temperature, per stagione */
    create table work.b_r as
    select a.stagione,
           sum((a.temp2m - b.med_y) * (a.t25 - b.med_25)) /
               sqrt(sum((a.temp2m - b.med_y)**2) * sum((a.t25 - b.med_25)**2)) as rho
    from work.per_stagione as a
        left join work.b_mom as b on a.stagione = b.stagione
    group by a.stagione;
quit;

proc sort data=work.b_r;
    by stagione;
run;

data work.benchmark; /* pendenza imposta dall algebra delle due temperature */
    merge work.b_mom work.b_r;
    by stagione;
    k = sd_25 / sd_y; /* rapporto fra le deviazioni standard */
    atteso = (rho * k - 1) / (k**2 + 1 - 2 * rho * k); /* pendenza teorica secondo la struttura di covarianza */
    r2_atteso = ((rho * k - 1)**2) / (k**2 + 1 - 2 * rho * k);
    label rho = 'correlazione fra T2 e T25' k = 'rapporto fra le deviazioni standard'
          atteso = 'pendenza imposta dalla struttura di covarianza'
          r2_atteso = 'R quadro atteso dalla struttura di covarianza';
run;

data work.benchmark; /* aggiunge la pendenza stimata per il confronto */
    merge work.benchmark work.tabella5(keep=stagione pendenza r2);
    by stagione;
run;

title2 'Punto 5: la pendenza osservata e quella imposta dall algebra delle due temperature';
proc print data=work.benchmark noobs label;
    var stagione rho k atteso pendenza r2_atteso r2;
run;

title2 'Punto 5: la regressione interpretabile, temp2m sulla temperatura a 25 m';
proc reg data=work.per_stagione; /* regressione interpretabile, T2 su T25 */
    by stagione;
    model temp2m = t25 / clb;
run;
quit;

title2 'Punto 5: le pendenze sono diverse fra le stagioni? Prova F sull interazione';
proc glm data=work.per_stagione; /* le pendenze cambiano con la stagione */
    class stagione;
    model temp2m = stagione dt_temp stagione*dt_temp / solution;
run;
quit;

title2 'Punto 5: temp2m contro gradiente, una retta per stagione';
proc sgplot data=work.per_stagione; /* una retta per stagione */
    scatter x=dt_temp y=temp2m / group=stagione markerattrs=(size=4);
    reg x=dt_temp y=temp2m / group=stagione;
    xaxis label='gradiente 25 m - 2 m (gradi C)';
    yaxis label='temperatura a 2 m (gradi C)';
run;

title2 'Punto 5: diagnostica dei residui, stagione per stagione';
proc reg data=work.per_stagione; /* diagnostica dei residui, stagione per stagione */
    by stagione;
    model temp2m = dt_temp / dw influence;
    plot rstudent.*predicted.;
run;
quit;

title2 'Appendice: scarto del PM10 dal numero intero e quartile delle auto secondo la convenzione';
proc sql noprint; /* scarto massimo del PM10 dal numero intero */
    select max(abs(pm10 - round(pm10))) into :scarto_max from work.traffic;
quit;

proc means data=work.traffic noprint pctldef=5; /* primo quartile con la convenzione predefinita */
    var auto;
    output out=work.q1_5(drop=_type_ _freq_) q1=q1_pctldef5;
run;

proc means data=work.traffic noprint pctldef=3; /* la stessa cosa con la convenzione del valore puntuale */
    var auto;
    output out=work.q1_3(drop=_type_ _freq_) q1=q1_pctldef3;
run;

proc sort data=work.traffic out=work.auto_ord(keep=auto); /* solo le auto, ordinate */
    by auto;
run;

data work.q1_pezzi; /* i valori che servono alle tre convenzioni */
    set work.auto_ord end=fine;
    if _n_ = 125 then x125 = auto;
    if _n_ = 126 then x126 = auto;
    if _n_ = 250 then x250 = auto;
    if _n_ = 251 then x251 = auto;
    if fine;
    keep x125 x126 x250 x251;
run;

data work.appendice;
    merge work.q1_5 work.q1_3 work.q1_pezzi;
    scarto_massimo = &scarto_max;
    q1_tipo7 = x125 + 0.75 * (x126 - x125); /* quartile lineare come lo calcola numpy */
    mediana = (x250 + x251) / 2; /* la mediana non dipende dalla convenzione */
    label scarto_massimo = 'scarto massimo del PM10 grezzo dal numero intero'
          q1_pctldef5 = 'Q1 con PCTLDEF=5, predefinita: media del 125esimo e del 126esimo'
          q1_pctldef3 = 'Q1 con PCTLDEF=3: il 125esimo valore'
          q1_tipo7 = 'Q1 con la regola lineare di numpy, tipo 7'
          mediana = 'mediana: coincide in tutte le convenzioni';
run;

proc print data=work.appendice noobs label;
    var scarto_massimo q1_pctldef5 q1_pctldef3 q1_tipo7 mediana;
    format scarto_massimo 8.4 q1_pctldef5 q1_pctldef3 q1_tipo7 mediana 12.3;
run;

title1 'Parte 2: sezione 6, il PM10 e la velocita del vento';

title2 'Sezione 6: regressione del logaritmo del PM10 sulla velocita del vento';
proc reg data=work.traffic; /* sezione 6, pendenza del vento con errori robusti */
    model log_pm10 = vento / clb dw acov hccmethod=3; /* intervalli, Durbin-Watson e errori HC3 */
run;
quit;

proc reg data=work.traffic noprint; /* residui per la prova di eteroschedasticita */
    model log_pm10 = vento;
    output out=work.residui6 r=residuo6;
run;
quit;

data work.residui6; /* residui al quadrato */
    set work.residui6;
    residuo2 = residuo6**2;
run;

proc sql noprint; /* R quadro della regressione ausiliaria */
    select mean(residuo2), mean(vento) into :m_res, :m_vento from work.residui6;
    select (sum((residuo2 - &m_res) * (vento - &m_vento))**2) /
           (sum((residuo2 - &m_res)**2) * sum((vento - &m_vento)**2))
      into :r2_ausiliaria
    from work.residui6;
quit;

data work.bp6; /* statistica di Breusch-Pagan */
    r2_ausiliaria = &r2_ausiliaria;
    lm = &n_ore * r2_ausiliaria; /* n per R quadro, un grado di liberta */
    p = 1 - probchi(lm, 1);
    label r2_ausiliaria = 'R quadro della regressione ausiliaria'
          lm = 'statistica di Breusch-Pagan' p = 'p';
run;

title2 'Sezione 6: Breusch-Pagan, regressione ausiliaria dei residui al quadrato sul vento';
proc print data=work.bp6 noobs label;
    var r2_ausiliaria lm p;
    format p pvalue8.4;
run;

title2 'Sezione 6: la stessa regressione senza le 8 ore al pavimento dello strumento';
proc reg data=work.traffic(where=(pm10 > 2)); /* senza le ore al pavimento dello strumento */
    model log_pm10 = vento / clb;
run;
quit;

title1 'Parte 3: sezioni 7 e 8, cluster e componenti principali';

proc stdize data=work.traffic out=work.standard method=std; /* sezione 7, standardizzazione delle nove variabili */
    var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
run;

proc sql noprint; /* ore nel campione e giorni distinti */
    select count(*) into :n_ore from work.standard;
    select count(distinct giorno) into :n_giorni from work.traffic;
quit;

title2 'Sezione 7: le nove variabili del clustering, standardizzate';
proc means data=work.standard n mean std min max maxdec=3; /* controllo che media zero e deviazione uno */
    var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
run;

title2 'Sezione 7: metodo di Ward con CCC, pseudo-F e pseudo-t quadro';
proc cluster data=work.standard method=ward ccc pseudo print=15 outtree=work.arboreo; /* ultime quindici generazioni */
    id punto;
    var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
run;

title2 'Sezione 7: taglio del dendrogramma a tre gruppi';
proc tree data=work.arboreo nclusters=3 out=work.gruppi noprint; /* taglio del dendrogramma a tre gruppi */
    id punto;
run;

proc sort data=work.gruppi;
    by punto;
run;

proc sort data=work.traffic;
    by punto;
run;

data work.traffic; /* riattacca il gruppo a ogni ora tramite punto */
    merge work.traffic work.gruppi(keep=punto cluster);
    by punto;
run;

title2 'Sezione 7: quante ore per gruppo';
proc freq data=work.traffic;
    tables cluster / nocum;
run;

title2 'Sezione 7: profilo medio dei gruppi sulle variabili grezze';
proc means data=work.traffic n mean std min median max maxdec=2; /* profilo medio dei gruppi sulle variabili grezze */
    class cluster;
    var pm10 log_pm10 log_auto auto temp2m vento ora;
run;

title2 'Sezione 7: il PM10 ordina i gruppi? Kruskal-Wallis complessivo';
proc npar1way data=work.traffic wilcoxon; /* i gruppi ordinano il PM10 */
    class cluster;
    var log_pm10;
run;

title3 'Sezione 7: confronto fra i gruppi 1 e 2, Mann-Whitney';
proc npar1way data=work.traffic wilcoxon; /* confronto a coppie fra gruppi */
    where cluster in (1, 2);
    class cluster;
    var log_pm10;
run;

title3 'Sezione 7: confronto fra i gruppi 1 e 3, Mann-Whitney';
proc npar1way data=work.traffic wilcoxon;
    where cluster in (1, 3);
    class cluster;
    var log_pm10;
run;

title3 'Sezione 7: confronto fra i gruppi 2 e 3, Mann-Whitney';
proc npar1way data=work.traffic wilcoxon;
    where cluster in (2, 3);
    class cluster;
    var log_pm10;
run;

title2 'Sezione 7: validazione sulle variabili che il clustering non ha usato, stagione';
proc freq data=work.traffic; /* validazione sulle variabili che il clustering non usa */
    tables cluster * stagione / chisq nopercent norow nocol;
run;

title2 'Sezione 7: validazione sulle variabili che il clustering non ha usato, episodi sopra 100';
proc freq data=work.traffic;
    tables cluster * episodio / chisq nopercent norow nocol;
run;

proc sql noprint; /* coppie distinte di gruppo e giorno */
    create table work.coppie_giorno as
    select distinct cluster, giorno from work.traffic;
quit;

proc sql noprint; /* giorni distinti toccati da ogni gruppo */
    create table work.giorni_per_gruppo as
    select cluster, count(*) as giorni
    from work.coppie_giorno
    group by cluster;
quit;

title2 'Sezione 7: giorni distinti toccati da ogni gruppo, un giorno puo comparire in due gruppi';
proc print data=work.giorni_per_gruppo noobs label;
run;

%macro taglia(k=); /* taglio a k gruppi per la scelta di k */
    proc tree data=work.arboreo nclusters=&k out=work.gruppi_&k noprint;
        id punto;
    run;
    proc sort data=work.gruppi_&k;
        by punto;
    run;
%mend taglia;

%taglia(k=2);
%taglia(k=3);
%taglia(k=4);
%taglia(k=5);
%taglia(k=6);

data work.tagli; /* le cinque partizioni affiancate per punto */
    merge work.gruppi_2(keep=punto cluster rename=(cluster=k2))
          work.gruppi_3(keep=punto cluster rename=(cluster=k3))
          work.gruppi_4(keep=punto cluster rename=(cluster=k4))
          work.gruppi_5(keep=punto cluster rename=(cluster=k5))
          work.gruppi_6(keep=punto cluster rename=(cluster=k6));
    by punto;
run;

proc iml; /* distanze euclidee calcolate una volta sola */
    use work.standard;
    read all var {log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora} into Z; /* dati standardizzati */
    close work.standard;

    n = nrow(Z); /* quante ore */
    MAT = j(n, n, 0); /* matrice delle distanze, per ora tutta a zero */

    /* mezza matrice basta: la distanza fra l ora i e l ora j2 e la stessa che fra
       j2 e i, quindi si riempie il triangolo in alto e poi si ricopia in basso */
    do i = 1 to n - 1;
        do j2 = i + 1 to n;
            distanza = sqrt(sum((Z[i, ] - Z[j2, ])##2));
            MAT[i, j2] = distanza;
            MAT[j2, i] = distanza;
        end;
    end;

    /* per ogni ora: media_dentro e la distanza media dalle altre ore del suo gruppo,
       media_fuori la distanza media dal gruppo piu vicino fra gli altri. La silhouette
       vale (media_fuori - media_dentro) diviso il maggiore dei due, cioe uno quando l
       ora sta ben dentro il suo gruppo e negativo quando starebbe meglio altrove */
    start silhouette(gruppi) global(MAT, n);
        risultato = j(n, 1, 0);
        etichette = unique(gruppi)`;
        do i = 1 to n;
            compagni = loc(gruppi = gruppi[i]);
            quanti_compagni = ncol(compagni) - 1; /* ncol e non nrow, perche loc torna una riga */
            media_fuori = 1e30;
            do c = 1 to nrow(etichette);
                if etichette[c] ^= gruppi[i] then do;
                    righe_gruppo = loc(gruppi = etichette[c]);
                    distanza_media = sum(MAT[i, righe_gruppo]) / ncol(righe_gruppo);
                    if distanza_media < media_fuori then media_fuori = distanza_media;
                end;
            end;
            if quanti_compagni > 0 then do;
                media_dentro = sum(MAT[i, compagni]) / quanti_compagni;
                if max(media_dentro, media_fuori) > 0 then
                    risultato[i] = (media_fuori - media_dentro) / max(media_dentro, media_fuori);
            end;
        end;
        return(risultato);
    finish;

    use work.tagli; /* le cinque partizioni da valutare */
    read all var {k2 k3 k4 k5 k6} into G;
    close work.tagli;

    riassunto = j(5, 3, 0); /* una riga per k da 2 a 6 */
    do j = 1 to 5; /* k vale j piu uno */
        g = G[, j];
        s = silhouette(g);
        riassunto[j, 1] = j + 1; /* colonna uno, il numero di gruppi */
        riassunto[j, 2] = s[:,]; /* colonna due, media della silhouette */
        riassunto[j, 3] = sum(s < 0); /* colonna tre, ore con silhouette negativa */
        if j = 2 then s_3 = s; /* la partizione con k uguale a 3 */
    end;

    nomi_sil = {'k' 'media' 'negative'}; /* nomi delle colonne in una matrice a parte */
    nomi_ore = {'s'};
    create work.silhouette_k from riassunto [colname=nomi_sil];
    append from riassunto;
    close work.silhouette_k;

    create work.sil_ore_3 from s_3 [colname=nomi_ore];
    append from s_3;
    close work.sil_ore_3;
quit;

data work.silhouette_k; /* etichette per la stampa */
    set work.silhouette_k;
    label k = 'numero di cluster' media = 'silhouette media'
          negative = 'ore con silhouette negativa';
run;

title2 'Sezione 7: silhouette media al variare di k, sotto 0,25 nessuna struttura sostanziale';
proc print data=work.silhouette_k noobs label;
    format media 7.3;
run;

data work.silhouette_gruppi; /* silhouette accostata al gruppo di appartenenza */
    merge work.sil_ore_3 work.traffic(keep=cluster);
run;

title2 'Sezione 7: silhouette per gruppo con k = 3';
proc means data=work.silhouette_gruppi n mean min max maxdec=3; /* media per gruppo con k uguale a 3 */
    class cluster;
    var s;
run;

%macro riferimento(metodo=, out=); /* altre partizioni per il confronto */
    proc cluster data=work.standard method=&metodo outtree=work.arb_&metodo noprint;
        id punto;
        var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
    run;
    proc tree data=work.arb_&metodo nclusters=3 out=&out noprint;
        id punto;
    run;
    proc sort data=&out;
        by punto;
    run;
%mend riferimento;

%riferimento(metodo=ward, out=work.rif_ward);
%riferimento(metodo=average, out=work.rif_average);

%macro stabilita(metodo=, tipo=, ripetizioni=, base=);

    proc datasets library=work nolist nowarn; /* le repliche ripartono da zero, anche in una seconda esecuzione */
        delete ari_&metodo._&tipo;
    quit;

    %if %upcase(&tipo) = RIGHE %then %do;
        %let n_tenuti = &n_ore;
    %end;
    %else %do;
        %let n_tenuti = %eval(&n_giorni * 8 / 10);
        proc sql noprint; /* elenco dei giorni distinti */
            create table work.elenco_giorni as
            select distinct giorno from work.traffic;
        quit;
    %end;

    %do r = 1 %to &ripetizioni;

        %if %upcase(&tipo) = RIGHE %then %do;
            proc surveyselect data=work.standard out=work.campione method=urs
                sampsize=&n_tenuti seed=%eval(&seme + &r) noprint;
            run;
        %end;
        %else %do;
            proc surveyselect data=work.elenco_giorni out=work.giorni_scelti method=srs
                sampsize=&n_tenuti seed=%eval(&seme + &r) noprint;
            run;
            proc sql noprint;
                create table work.campione as
                select a.* from work.standard as a
                where a.giorno in (select giorno from work.giorni_scelti);
            quit;
        %end;

        data work.campione;
            set work.campione;
            riga_b = _n_;
        run;

        proc cluster data=work.campione method=&metodo outtree=work.arb_rep noprint; /* riclustering del campione */
            id riga_b;
            var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
        run;

        proc tree data=work.arb_rep nclusters=3 out=work.lab_rep noprint;
            id riga_b;
        run;

        proc sql noprint;
            create table work.etichette_rep as
            select b.punto, a.cluster
            from work.lab_rep as a inner join work.campione(keep=riga_b punto) as b
            on a.riga_b = b.riga_b;
        quit;

        proc sql noprint; /* tabella di contingenza fra le due partizioni */
            create table work.ct_singola as
            select a.cluster as c0, b.cluster as c1, count(*) as n_cella
            from &base as a inner join work.etichette_rep as b
            on a.punto = b.punto
            group by a.cluster, b.cluster;
        quit;

        proc sql noprint; /* coppie concordanti dentro le celle */
            select sum(n_cella * (n_cella - 1) / 2) into :s_celle from work.ct_singola;
            select sum(n_cella) into :n_tot from work.ct_singola;
        quit;

        proc sql noprint; /* coppie concordanti per riga e per colonna */
            create table work.riga_singola as
            select c0, sum(n_cella) as tot
            from work.ct_singola
            group by c0;
            create table work.col_singola as
            select c1, sum(n_cella) as tot
            from work.ct_singola
            group by c1;
            select sum(tot * (tot - 1) / 2) into :s_righe from work.riga_singola;
            select sum(tot * (tot - 1) / 2) into :s_col from work.col_singola;
        quit;

        data work.ari_singola; /* formula dell indice ARI */
            ari = (&s_celle - &s_righe * &s_col / (&n_tot * (&n_tot - 1) / 2))
                / (0.5 * (&s_righe + &s_col) - &s_righe * &s_col / (&n_tot * (&n_tot - 1) / 2));
            label ari = 'indice ARI contro la partizione completa';
        run;

        proc append base=work.ari_&metodo._&tipo data=work.ari_singola; /* accumula l ARI di questa replica */
        run;

    %end;

    title2 "Sezione 7: stabilita di &metodo tenendo &tipo, &ripetizioni repliche";
    proc means data=work.ari_&metodo._&tipo n mean median min p5 max maxdec=3;
        var ari;
    run;

%mend stabilita;

%stabilita(metodo=ward, tipo=righe, ripetizioni=&repliche_righe, base=work.rif_ward);
%stabilita(metodo=ward, tipo=giorni, ripetizioni=&repliche_giorni, base=work.rif_ward);
%stabilita(metodo=average, tipo=giorni, ripetizioni=&repliche_giorni, base=work.rif_average);

title2 'Sezione 8: analisi delle componenti principali, output ufficiale di proc factor';
proc factor data=work.standard method=prin n=5 priors=one msa scree; /* componenti principali */
    var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
run;

title2 'Sezione 8: autovalori, carichi, KMO e MSA calcolati dalla matrice di correlazione';
proc iml; /* tutto il resto calcolato dalla matrice di correlazione */
    use work.standard;
    read all var {log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora} into Z;
    close work.standard;

    n = nrow(Z);
    p = ncol(Z);
    R = corr(Z); /* matrice di correlazione 9 per 9 */

    call eigen(lambda, V, R); /* prima gli autovalori, poi gli autovettori */
    lam = j(p, 1, 0);
    do i = 1 to p;
        lam[i] = lambda[i];
    end;

    do jj = 1 to 5; /* segno degli assi, il carico piu grande positivo */
        colonna = abs(V[, jj]);
        pos = colonna[<:>];
        if V[pos, jj] < 0 then V[, jj] = -V[, jj];
    end;

    carichi = V[, 1:5] * diag(sqrt(lam[1:5])); /* carichi come autovettori per radice dell autovalore */
    punteggi = Z * V[, 1:5]; /* punteggi delle ore sulle cinque componenti */

    invR = inv(R); /* inversa della matrice di correlazione */
    diagonale = vecdiag(invR); /* diagonale dell inversa, un valore per variabile */
    radici = 1 / sqrt(diagonale); /* serve un divisore per ogni variabile */
    prodotto_radici = radici * radici`; /* matrice dei prodotti fra tutti i divisori */
    parziali = -invR # prodotto_radici; /* correlazioni parziali, termine per termine */
    R_off = R - diag(vecdiag(R)); /* la matrice di correlazione senza la diagonale */
    parziali = parziali - diag(vecdiag(parziali)); /* anche qui la diagonale non si guarda */

    kmo = sum(R_off##2) / (sum(R_off##2) + sum(parziali##2)); /* KMO complessivo */

    msa = j(p, 1, 0); /* MSA variabile per variabile */
    do i = 1 to p;
        num = sum(R_off[i, ]##2);
        msa[i] = num / (num + sum(parziali[i, ]##2));
    end;

    /* criterio MAP: si tolgono k componenti, si guarda quanto rumore resta fuori
       diagonale e si sceglie il k che lo minimizza */
    mappe = j(8, 1, 0);
    do k = 0 to 7;
        if k = 0 then residuo = R;
        else do;
            carichi_k = V[, 1:k] * diag(sqrt(lam[1:k]));
            residuo = R - carichi_k * carichi_k`; /* quello che le k componenti non spiegano */
        end;
        radici_residuo = sqrt(vecdiag(residuo));
        residui_parziali = residuo / (radici_residuo * radici_residuo`);
        do i = 1 to p;
            residui_parziali[i, i] = 0;
        end;
        mappe[k + 1] = sum(residui_parziali##2) / (p * (p - 1)); /* piu uno perche IML conta da uno */
    end;

    call randseed(&seme); /* parallel analysis, seme fisso per riproducibilita */
    nrep = 1000;
    simulati = j(nrep, p, 0);
    do rep = 1 to nrep;
        X = normal(j(n, p, 0)); /* dati normali standard della stessa forma */
        Rr = corr(X);
        valori = eigval(Rr); /* autovalori di puro rumore */
        vr = j(p, 1, 0);
        do i = 1 to p;
            vr[i] = valori[i];
        end;
        ord = rank(-vr);
        vr = vr[ord];
        do i = 1 to p;
            simulati[rep, i] = vr[i];
        end;
    end;

    nomi_pc = {'PC1' 'PC2' 'PC3' 'PC4' 'PC5'}; /* nomi delle colonne fuori dalle create */
    nomi_sim = {'a1' 'a2' 'a3' 'a4' 'a5' 'a6' 'a7' 'a8' 'a9'};
    nomi_lam = {'autovalore'};
    nomi_msa = {'msa'};
    nomi_mappe = {'mappe'};
    nomi_kmo = {'kmo'};

    create work.autovalori_iml from lam [colname=nomi_lam]; /* autovalori in un dataset */
    append from lam;
    close work.autovalori_iml;

    create work.carichi_iml from carichi [colname=nomi_pc]; /* carichi in un dataset */
    append from carichi;
    close work.carichi_iml;

    create work.punteggi_iml from punteggi [colname=nomi_pc]; /* punteggi in un dataset */
    append from punteggi;
    close work.punteggi_iml;

    create work.msa_iml from msa [colname=nomi_msa]; /* MSA in un dataset */
    append from msa;
    close work.msa_iml;

    create work.mappe_iml from mappe [colname=nomi_mappe]; /* criterio MAP in un dataset */
    append from mappe;
    close work.mappe_iml;

    create work.simulati_iml from simulati [colname=nomi_sim]; /* autovalori simulati in un dataset */
    append from simulati;
    close work.simulati_iml;

    kmo_m = j(1, 1, kmo); /* un valore solo, per poterlo scrivere in un dataset */
    create work.kmo_iml from kmo_m [colname=nomi_kmo];
    append from kmo_m;
    close work.kmo_iml;
quit;

title2 'Sezione 8: indice complessivo KMO, sopra 0,50 la matrice si presta';
proc print data=work.kmo_iml noobs label;
    label kmo = 'indice KMO complessivo';
    format kmo 7.3;
run;

data work.autovalori; /* autovalori con quota, cumulata e asta spezzata */
    set work.autovalori_iml;
    componente = _n_;
    quota = 100 * autovalore / 9; /* nove variabili, quindi la varianza totale e nove */
    cumulata + quota; /* somma cumulata delle quote */
    caduta = lag(autovalore) - autovalore; /* quanto scende da una componente alla successiva */
    asta = 0;
    do i = componente to 9; /* asta spezzata, somma dei reciproci da i a 9 */
        asta = asta + 1 / i;
    end;
    drop i;
    label autovalore = 'autovalore' quota = 'quota di varianza (per cento)'
          cumulata = 'varianza cumulata (per cento)' caduta = 'caduta verso la successiva'
          asta = 'modello dell asta spezzata';
run;

title2 'Sezione 8: autovalori, varianza cumulata, asta spezzata';
proc print data=work.autovalori noobs label;
    var componente autovalore quota cumulata caduta asta;
    format autovalore caduta asta 7.3 quota cumulata 7.2;
run;

proc means data=work.simulati_iml noprint; /* soglie della parallel analysis al novantacinquesimo percentile */
    output out=work.soglie_p95 p95=t1-t9;
run;

data work.soglie_verticali; /* da nove colonne a nove righe */
    set work.soglie_p95;
    array t[9] t1-t9;
    do componente = 1 to 9;
        valore = t[componente];
        output;
    end;
    keep componente valore;
run;

proc sort data=work.autovalori;
    by componente;
run;

proc sort data=work.soglie_verticali;
    by componente;
run;

data work.criteri; /* i tre criteri di ritenzione a confronto */
    merge work.autovalori work.soglie_verticali;
    by componente;
    kaiser = (autovalore > 1);
    sopra_parallel = (autovalore > valore);
    sopra_asta = (autovalore > asta);
    label valore = 'soglia della parallel analysis al 95 per cento'
          kaiser = '1 se supera 1, criterio di Kaiser'
          sopra_parallel = '1 se supera la parallel analysis'
          sopra_asta = '1 se supera l asta spezzata';
run;

title2 'Sezione 8: confronto dei criteri di ritenzione';
proc print data=work.criteri noobs label;
    var componente autovalore kaiser valore sopra_parallel asta sopra_asta;
    format autovalore valore asta 7.3;
run;

data work.aste; /* conta le componenti sopra soglia e si ferma alla prima esclusa */
    set work.criteri end=fine;
    retain k_kaiser 0 k_parallel 0 k_asta 0 fermo_kaiser 0 fermo_parallel 0 fermo_asta 0;
    if not fermo_kaiser and kaiser = 1 then k_kaiser + 1; /* conteggio del solo prefisso iniziale */
    else fermo_kaiser = 1;
    if not fermo_parallel and sopra_parallel = 1 then k_parallel + 1;
    else fermo_parallel = 1;
    if not fermo_asta and sopra_asta = 1 then k_asta + 1;
    else fermo_asta = 1;
    if fine then output;
    keep k_kaiser k_parallel k_asta;
run;

data work.conteggi; /* una riga per criterio, per la stampa */
    if _n_ = 1 then set work.aste;
    length criterio $34;
    criterio = 'sopra 1, criterio di Kaiser';
    n = k_kaiser;
    output;
    criterio = 'sopra la parallel analysis';
    n = k_parallel;
    output;
    criterio = 'sopra l asta spezzata';
    n = k_asta;
    output;
    label n = 'componenti tenute' criterio = 'criterio';
run;

title2 'Sezione 8: quante componenti tiene ciascun criterio';
proc print data=work.conteggi noobs label;
run;

data work.bartlett; /* test di Bartlett sulle componenti rimaste */
    set work.autovalori end=fine;
    array lam[9] _temporary_; /* gli autovalori restano in memoria */
    retain n_oss &n_ore p_var 9;
    lam[_n_] = autovalore; /* le nove righe del dataset riempiono le caselle dell array */
    if fine then do k = 0 to 4;
        s = 0;
        do j = k + 1 to p_var;
            s = s + log(lam[j]);
        end;
        t_bartlett = (n_oss - 1) - (2 * p_var + 4 * k + 5) / 6; /* correzione di Bartlett */
        chi = -t_bartlett * s; /* chi quadro dai logaritmi degli autovalori */
        gl = (p_var - k - 1) * (p_var - k + 2) / 2; /* gradi di liberta */
        p = 1 - probchi(chi, gl); /* p del test */
        output;
    end;
    keep k chi gl p;
    label k = 'componenti gia estratte' chi = 'chi quadro' p = 'valore di p';
run;

title2 'Sezione 8: test di Bartlett sulle componenti rimaste';
proc print data=work.bartlett noobs label;
    format chi 8.2 p 8.4;
run;

data work.mappe; /* criterio MAP accostato al numero di componenti */
    set work.mappe_iml;
    componente = _n_ - 1;
    label mappe = 'criterio MAP di Velicer' componente = 'componenti estratte';
run;

title2 'Sezione 8: criterio MAP di Velicer, si sceglie il numero che lo minimizza';
proc print data=work.mappe noobs label;
    var componente mappe;
    format mappe 7.5;
run;

data work.carichi; /* nomi delle variabili al posto del numero di riga */
    set work.carichi_iml;
    length variabile $20;
    select (_n_); /* in ordine di colonna, come sono state lette */
        when (1) variabile = 'log_pm10';
        when (2) variabile = 'log_auto';
        when (3) variabile = 'temp2m';
        when (4) variabile = 'vento';
        when (5) variabile = 'dt_temp';
        when (6) variabile = 'seno';
        when (7) variabile = 'coseno';
        when (8) variabile = 'seno_ora';
        when (9) variabile = 'coseno_ora';
        otherwise;
    end;
    comunalita3 = PC1**2 + PC2**2 + PC3**2; /* quota di varianza spiegata dalle prime tre */
    comunalita5 = comunalita3 + PC4**2 + PC5**2; /* la stessa cosa con cinque componenti */
    cos2_pc1pc2 = PC1**2 + PC2**2; /* quota sul piano letto come traffico e ora */
    cos2_pc1pc3 = PC1**2 + PC3**2;
    label PC1 = 'prima componente' PC2 = 'seconda componente' PC3 = 'terza componente'
          PC4 = 'quarta componente' PC5 = 'quinta componente'
          comunalita3 = 'comunalita con tre componenti'
          comunalita5 = 'comunalita con cinque componenti'
          cos2_pc1pc2 = 'quota di varianza sul piano PC1-PC2'
          cos2_pc1pc3 = 'quota di varianza sul piano PC1-PC3';
run;

title2 'Sezione 8: carichi sulle prime cinque componenti e comunalita';
proc print data=work.carichi noobs label;
    var variabile PC1 PC2 PC3 PC4 PC5 comunalita3 comunalita5;
    format PC1-PC5 comunalita3 comunalita5 7.3;
run;

title2 'Sezione 8: quanto il PM10 e rappresentato sui due piani che si leggono';
proc print data=work.carichi noobs label;
    var variabile cos2_pc1pc2 cos2_pc1pc3;
    where variabile = 'log_pm10';
    format cos2_pc1pc2 cos2_pc1pc3 7.3;
run;

data work.diagnosi; /* MSA accostato al nome della variabile */
    merge work.carichi work.msa_iml;
run;

title2 'Sezione 8: indice MSA variabile per variabile, sotto 0,50 la variabile andrebbe tolta';
proc sort data=work.diagnosi; /* dal piu basso, si vede subito chi andrebbe tolto */
    by msa;
run;

proc print data=work.diagnosi noobs label;
    var variabile msa;
    format msa 7.3;
run;

data work.assi_lunghi; /* solo le quattro variabili cicliche */
    set work.carichi;
    if variabile in ('coseno', 'seno', 'coseno_ora', 'seno_ora');
    keep variabile PC1-PC5;
run;

proc transpose data=work.assi_lunghi out=work.assi; /* da quattro righe a quattro colonne */
    id variabile;
    var PC1-PC5;
run;

data work.assi; /* ogni componente letta in gradi, settori e orari */
    set work.assi;
    componente = _n_;
    length nome_dir $17;
    gradi_dir = atan2(seno, coseno) * 180 / constant('pi'); /* direzione dell asse della componente */
    if gradi_dir < 0 then gradi_dir = gradi_dir + 360;
    indice = floor((gradi_dir + 11.25) / 22.5) + 1; /* settore della rosa, con la stessa regola di prima */
    if indice > 16 then indice = 1;
    array rosa[16] $17 r1-r16 ('nord', 'nord-nord-est', 'nord-est', 'est-nord-est',
        'est', 'est-sud-est', 'sud-est', 'sud-sud-est', 'sud', 'sud-sud-ovest',
        'sud-ovest', 'ovest-sud-ovest', 'ovest', 'ovest-nord-ovest', 'nord-ovest',
        'nord-nord-ovest');
    nome_dir = rosa[indice];
    forza_dir = sqrt(coseno**2 + seno**2); /* quanto e lungo l asse, cioe quanto pesa */
    gradi_ora = atan2(seno_ora, coseno_ora) * 180 / constant('pi'); /* l asse dell ora tradotto in gradi */
    if gradi_ora < 0 then gradi_ora = gradi_ora + 360;
    ore = mod(gradi_ora * 24 / 360 + 1, 24); /* da gradi a ore e minuti */
    ora_intera = int(ore);
    minuti = round((ore - ora_intera) * 60);
    if minuti = 60 then do;
        ora_intera = mod(ora_intera + 1, 24);
        minuti = 0;
    end;
    forza_ora = sqrt(coseno_ora**2 + seno_ora**2);
    orario = put(ora_intera, z2.) || ':' || put(minuti, z2.); /* testo in formato ore e minuti */
    drop r1-r16 indice;
    label componente = 'componente' nome_dir = 'direzione del vento in parole'
          gradi_dir = 'gradi della direzione del vento'
          forza_dir = 'forza dell asse della direzione'
          orario = 'ora del giorno della componente' forza_ora = 'forza dell asse dell ora';
run;

title2 'Sezione 8: lettura di ogni componente in orari e direzioni del vento';
proc print data=work.assi noobs label;
    var componente nome_dir gradi_dir forza_dir orario forza_ora;
    format gradi_dir 6.0 forza_dir forza_ora 6.2;
run;

data work.punteggi; /* punteggi con il numero d ordine come chiave */
    set work.punteggi_iml;
    punto = _n_;
run;

data work.punteggi; /* riattacca il gruppo a ogni ora */
    merge work.punteggi work.gruppi(keep=punto cluster);
    by punto;
run;

proc iml; /* quota di varianza del piano che sta fra i gruppi */
    use work.punteggi;
    read all var {PC1 PC2 PC3 PC4 PC5} into S;
    read all var {cluster} into g;
    close work.punteggi;

    quota = j(3, 3, 0); /* tre piani da leggere */
    do piano = 1 to 3;
        if piano = 1 then coppia = {1 2};
        else if piano = 2 then coppia = {1 3};
        else coppia = {1 5};
        Sp = S[, coppia];
        totale = sum(Sp##2); /* varianza totale del piano */
        fra = 0;
        do c = 1 to 3;
            idx = loc(g = c); /* ore del gruppo c, loc torna una riga */
            if ncol(idx) > 0 then do;
                media = Sp[idx, ][:, ]; /* centro del gruppo sul piano */
                fra = fra + ncol(idx) * sum(media##2); /* pesato per quante ore, non per un gruppo solo */
            end;
        end;
        quota[piano, 1] = piano; /* prima colonna, il numero del piano */
        quota[piano, 2] = fra;
        quota[piano, 3] = 100 * fra / totale; /* quota fra i gruppi sul totale del piano */
    end;

    nomi_piani = {'piano' 'fra' 'per_cento'};
    create work.quote_piani from quota [colname=nomi_piani];
    append from quota;
    close work.quote_piani;
quit;

data work.quote_piani; /* nomi dei tre piani */
    set work.quote_piani;
    length piano_nome $12;
    if piano = 1 then piano_nome = 'PC1-PC2';
    else if piano = 2 then piano_nome = 'PC1-PC3';
    else piano_nome = 'PC1-PC5';
    label per_cento = 'quota di varianza del piano che sta fra i gruppi (per cento)'
          piano_nome = 'piano';
run;

title2 'Sezione 8: quanta varianza del piano sta fra i gruppi';
proc print data=work.quote_piani noobs label;
    var piano_nome fra per_cento;
    format fra 9.2 per_cento 7.2;
run;

title1 'Parte 4: sezioni 9-13, modello multiplo, diagnostica e limiti del campione';

title2 'Sezione 9: modello multiplo con beta standardizzati, VIF, IC e prove annidate';
proc reg data=work.traffic outest=work.est9; /* sezione 9, modello multiplo completo */
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora / vif stb clb; /* VIF e intervalli */
    test seno = 0, coseno = 0; /* prova F congiunta sulle due componenti del vento */
    test seno_ora = 0, coseno_ora = 0; /* la stessa cosa per l ora del giorno */
    test seno = 0, coseno = 0, seno_ora = 0, coseno_ora = 0; /* e tutte e quattro insieme */
    test temp2m = 0, dt_temp = 0; /* prova congiunta sulle due temperature */
run;
quit;

data work.effetti9; /* effetti sul PM10 grezzo, exp(b) meno 1 */
    set work.est9;
    auto_raddoppio = (exp(log_auto * log(2)) - 1) * 100; /* raddoppiare le auto e il logaritmo di due */
    vento_un_metro = (exp(vento) - 1) * 100; /* un metro al secondo in piu */
    label auto_raddoppio = 'variazione del PM10 raddoppiando le auto (per cento)'
          vento_un_metro = 'variazione del PM10 per un metro al secondo in piu (per cento)';
run;

title2 'Sezione 9: effetto delle due variabili sul PM10 grezzo, cioe exp(b) meno 1';
proc print data=work.effetti9 noobs label;
    var auto_raddoppio vento_un_metro;
run;

title2 'Sezione 9: le stesse variabili una per volta, per il confronto con il modello completo';
proc corr data=work.traffic pearson nosimple; /* correlazioni semplici per il confronto */
    var log_pm10 log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora;
run;

title2 'Sezione 10: fine settimana, confronto non parametrico su PM10 e auto';
proc npar1way data=work.traffic wilcoxon; /* sezione 10, fine settimana */
    class weekend;
    var pm10 auto;
run;

%indici(modello=%str(log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora),
        nome=base, k=9);
%indici(modello=%str(log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora
                     weekend), nome=weekend, k=10);
%indici(modello=%str(log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora
                     weekend m2 m3 m4 m5 m11 m12), nome=weekend_mesi, k=16);

title2 'Sezione 10: il fine settimana nel modello, con la prova F sul suo coefficiente';
proc reg data=work.traffic; /* il fine settimana nel modello */
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora weekend / clb;
    test weekend = 0;
run;
quit;

title2 'Sezione 10: con le indicatrici di mese, prova F congiunta sui sei mesi';
proc reg data=work.traffic; /* con le indicatrici di mese */
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora weekend
          m2 m3 m4 m5 m11 m12 / clb;
    test m2 = 0, m3 = 0, m4 = 0, m5 = 0, m11 = 0, m12 = 0; /* prova congiunta sui sei mesi */
run;
quit;

data work.confronto; /* i tre modelli affiancati */
    set work.ic_base work.ic_weekend work.ic_weekend_mesi;
run;

title2 'Sezione 10: confronto dei modelli, con AIC e BIC sulla log-verosimiglianza';
proc print data=work.confronto noobs label;
    var modello n_oss k_parametri sse aic bic;
    format sse 10.3 aic bic 10.2;
run;

data work.modelli; /* variabili centrate per l interazione */
    if _n_ = 1 then set work.momenti; /* medie generali importate come costanti */
    set work.traffic;
    log_auto_c = log_auto - media_auto; /* centratura, cosi il prodotto si legge */
    vento_c = vento - media_vento;
    interazione = log_auto_c * vento_c;
run;

title2 'Sezione 11: interazione fra traffico e vento, con la prova F sul prodotto';
proc reg data=work.modelli outest=work.est11; /* sezione 11, interazione fra traffico e vento */
    model log_pm10 = log_auto_c vento_c temp2m dt_temp seno coseno seno_ora coseno_ora interazione
          / clb;
    test interazione = 0; /* l effetto del traffico dipende dal vento */
run;
quit;

data work.effetti11; /* effetto del raddoppio delle auto a ogni velocita */
    set work.est11;
    do vento_simulato = 1 to 9; /* da uno a nove metri al secondo */
        effetto_traffico = (exp((log_auto_c + interazione * (vento_simulato - &media_vento))
                               * log(2)) - 1) * 100;
        output;
    end;
    label vento_simulato = 'velocita del vento (metri al secondo)'
          effetto_traffico = 'variazione del PM10 raddoppiando le auto (per cento)';
run;

title2 'Sezione 11: effetto del traffico secondo la velocita del vento';
proc print data=work.effetti11 noobs label;
    var vento_simulato effetto_traffico;
run;

title2 'Sezione 12: errori standard raggruppati per giorno, modello del punto 9';
proc surveyreg data=work.modelli; /* sezione 12, errori raggruppati per giorno */
    cluster giorno; /* le ore dello stesso giorno non sono indipendenti */
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora / solution;
run;
quit;

title2 'Sezione 12: fine settimana con gli errori raggruppati per giorno';
proc surveyreg data=work.modelli; /* fine settimana con gli stessi errori */
    cluster giorno;
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora weekend / solution;
    test weekend;
run;
quit;

title2 'Sezione 12: interazione con gli errori raggruppati per giorno';
proc surveyreg data=work.modelli; /* interazione con gli stessi errori */
    cluster giorno;
    model log_pm10 = log_auto_c vento_c temp2m dt_temp seno coseno seno_ora coseno_ora interazione
          / solution;
    test interazione;
run;
quit;

title2 'Sezione 12: diagnostica dei residui del modello del punto 9';
proc reg data=work.modelli; /* residui, distanza di Cook e Durbin-Watson */
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora
          / dw influence;
    output out=work.residui9 r=residuo9 cookd=cook9 p=previsto9;
run;
quit;

data work.reset9; /* quadrati e cubi dei valori previsti per la prova RESET */
    set work.residui9;
    previsto2 = previsto9**2;
    previsto3 = previsto9**3;
run;

title2 'Sezione 12: prova RESET di Ramsey, con i quadrati e i cubi dei valori previsti';
proc reg data=work.reset9; /* se manca una forma, questi termini sono significativi */
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora
          previsto2 previsto3 / clb;
    test previsto2 = 0, previsto3 = 0;
run;
quit;

proc means data=work.residui9 noprint; /* momenti dei residui per Jarque-Bera */
    var residuo9;
    output out=work.momenti_res n=n_res skewness=asim kurtosis=curt;
run;

data work.jarque; /* statistica di Jarque-Bera a mano */
    set work.momenti_res;
    jarque_bera = n_res / 6 * (asim**2 + curt**2 / 4); /* asimmetria e curtosi in eccesso */
    p = 1 - probchi(jarque_bera, 2);
    label asim = 'asimmetria' curt = 'curtosi in eccesso'
          jarque_bera = 'statistica di Jarque-Bera' p = 'p';
run;

title2 'Sezione 12: normalita dei residui, Jarque-Bera dai due momenti';
proc print data=work.jarque noobs label;
    var asim curt jarque_bera p;
    format p pvalue8.4;
run;

data work.coppie; /* solo le coppie di ore davvero consecutive */
    set work.residui9;
    giorno_prec = lag(giorno); /* lag porta il valore della riga precedente */
    ora_prec = lag(ora);
    residuo_prec = lag(residuo9);
    if _n_ > 1 and giorno = giorno_prec and ora = ora_prec + 1; /* stesso giorno e ora successiva */
run;

title2 'Sezione 12: autocorrelazione misurata solo fra le ore davvero consecutive';
proc corr data=work.coppie pearson nosimple; /* autocorrelazione del primo ordine */
    var residuo_prec residuo9;
run;

title2 'Sezione 12: ore con distanza di Cook sopra la soglia 4/n';
proc print data=work.residui9 noobs label; /* soglia quattro diviso cinquecento */
    var giorno ora pm10 cook9;
    where cook9 > 0.008;
    format cook9 8.4;
run;

title2 'Sezione 13: copertura del campione, mesi assenti e probabilita della restrizione';
proc sql noprint; /* sezione 13, estremi del periodo osservato */
    select min(giorno), max(giorno) into :primo, :ultimo from work.traffic;
quit;

data work.calendario; /* tutti i giorni della finestra osservata */
    do d = &primo to &ultimo;
        giorno = d;
        data_mis = '01OCT2001'd + (d - 1);
        mese = month(data_mis);
        output;
    end;
run;

proc sql noprint; /* giorni totali e giorni nei mesi mai campionati */
    select count(*), sum(mese in (6, 7, 8, 9, 10)) into :n_finestra, :n_assenti
    from work.calendario;
quit;

data work.calendario_consegna; /* la finestra dichiarata dalla consegna */
    do d = 1 to ('31AUG2003'd - '01OCT2001'd + 1); /* settecento giorni */
        data_mis = '01OCT2001'd + (d - 1);
        mese = month(data_mis);
        output;
    end;
run;

proc sql noprint; /* gli stessi conteggi sulla finestra della consegna */
    select count(*), sum(mese in (6, 7, 8, 9, 10)) into :n_consegna, :n_assenti_consegna
    from work.calendario_consegna;
quit;

data work.limiti; /* copertura e probabilita della restrizione */
    ore = &n_ore;
    giorni_finestra = &n_finestra;
    giorni_mesi_assenti = &n_assenti;
    copertura = 100 * &n_ore / (&n_finestra * 24); /* ore presenti sulle ore possibili */
    quota_campionata = (&n_finestra - &n_assenti) / &n_finestra;
    probabilita_finestra = quota_campionata ** &n_ore; /* nessuna ora in quei mesi per puro caso */
    quota_consegna = (&n_consegna - &n_assenti_consegna) / &n_consegna;
    probabilita_consegna = quota_consegna ** &n_ore;
    label ore = 'ore nel campione' giorni_finestra = 'giorni della finestra osservata'
          giorni_mesi_assenti = 'giorni in mesi mai campionati'
          copertura = 'copertura delle ore della finestra, in per cento'
          quota_campionata = 'quota di giorni nei mesi campionati'
          probabilita_finestra = 'P(nessuna ora nei mesi assenti), finestra osservata'
          probabilita_consegna = 'P(nessuna ora nei mesi assenti), finestra della consegna';
run;

title2 'Sezione 13: copertura e probabilita della restrizione al semestre freddo';
proc print data=work.limiti noobs label;
    var ore giorni_finestra giorni_mesi_assenti copertura quota_campionata
        probabilita_finestra probabilita_consegna;
    format copertura 6.1 quota_campionata 6.3 probabilita_finestra probabilita_consegna e10.;
run;

proc means data=work.traffic noprint; /* quante ore per giorno */
    class giorno;
    var ora;
    output out=work.ore_giorno n=ore_giorno;
run;

proc means data=work.ore_giorno(where=(_type_ = 1)) noprint; /* la riga che contiene i singoli giorni */
    var ore_giorno;
    output out=work.mediana_ore median=mediana_ore max=max_ore;
run;

proc sql noprint; /* conteggi per la sezione sui limiti del campione */
    select count(*), count(distinct giorno), sum(pm10 <= 2.0001), sum(pm10 > 100),
           count(distinct case when pm10 > 100 then giorno else . end)
      into :n_ore, :n_giorni, :n_censurate, :n_episodi, :n_giorni_episodio
    from work.traffic;
quit;

data work.dipendenze; /* una riga sola con tutti i conteggi */
    set work.mediana_ore;
    ore = &n_ore;
    giorni = &n_giorni;
    ore_per_giorno = &n_ore / &n_giorni;
    censurate = &n_censurate;
    episodi = &n_episodi;
    giorni_con_episodio = &n_giorni_episodio;
    label ore = 'ore nel campione' giorni = 'giorni distinti'
          ore_per_giorno = 'ore per giorno in media'
          mediana_ore = 'mediana delle ore per giorno'
          max_ore = 'massimo di ore in un giorno'
          censurate = 'ore al pavimento di 2 microgrammi'
          episodi = 'ore con PM10 sopra 100'
          giorni_con_episodio = 'giorni distinti con almeno un episodio';
run;

title2 'Sezione 13: dipendenza fra le ore, censura ed episodi';
proc print data=work.dipendenze noobs label;
    var ore giorni ore_per_giorno mediana_ore max_ore censurate episodi giorni_con_episodio;
run;

title;
footnote;
ods html close;
ods graphics off;
