options nodate nonumber ls=128 ps=66 missing='.';

%let cartella = /home/&sysuserid;
%let destinazione = INLINE;

data _null_;
    if fileexist("&cartella/TRAFFIC.txt") = 0 then
        put 'ERRORE: TRAFFIC.txt non si trova in &cartella, cambiare la macro variabile cartella';
run;

filename traffic "&cartella/TRAFFIC.txt";

%macro apre_ods;
    %if %upcase(&destinazione) = FILE %then %do;
        ods html path="&cartella" file="consegna_sas.html" style=htmlblue;
    %end;
%mend apre_ods;

%macro chiude_ods;
    %if %upcase(&destinazione) = FILE %then %do;
        ods html close;
    %end;
%mend chiude_ods;

ods graphics on / width=16cm;
%apre_ods;

title1 'Analisi del dataset TRAFFIC, punti 1-5 della consegna';

data work.grezzo;
    infile traffic dlm='09'x dsd truncover lrecl=32767;
    length c1-c8 $32;
    input c1-c8;
    array testo[8] $ c1-c8;
    array numero[8] log_pm10 log_auto temp2m vento dt_temp dir ora giorno;
    do k = 1 to 8;
        testo[k] = compress(testo[k], '0123456789,.-', 'k');
        numero[k] = input(tranwrd(testo[k], ',', '.'), best32.);
    end;
    drop k c1-c8;
    if missing(log_pm10) and missing(giorno) then delete;
    id = _n_;
run;

title2 'Punto 1: righe lette, valori mancanti, minimo e massimo di ogni colonna';
proc means data=work.grezzo n nmiss min max mean maxdec=3;
    var log_pm10 log_auto temp2m vento dt_temp dir ora giorno;
run;

proc sort data=work.grezzo out=work.ordinato;
    by giorno ora;
run;

data _null_;
    set work.ordinato end=fine;
    if id ne _n_ then spostate + 1;
    if fine then put 'NOTA: ore lette ' _n_ ', righe che cambiano posizione con l ordinamento per giorno e ora: ' spostate;
run;

data work.traffic;
    set work.ordinato;
    length stagione $9;
    data_mis = '01OCT2001'd + (giorno - 1);
    anno = year(data_mis);
    mese = month(data_mis);
    if mese in (12, 1, 2) then stagione = 'Inverno';
    else if mese in (3, 4, 5) then stagione = 'Primavera';
    else if mese in (6, 7, 8) then stagione = 'Estate';
    else stagione = 'Autunno';
    seno = sin(dir * constant('pi') / 180);
    coseno = cos(dir * constant('pi') / 180);
    seno_ora = sin((ora - 1) * constant('pi') / 12);
    coseno_ora = cos((ora - 1) * constant('pi') / 12);
    pm10 = exp(log_pm10);
    auto = exp(log_auto);
    scarto = abs(pm10 - round(pm10));
    episodio = (pm10 > 100);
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
          episodio = '1 se il PM10 supera 100';
run;

title2 'Punto 1: prime righe con le variabili derivate';
proc print data=work.traffic(obs=6) noobs label;
    var id giorno data_mis anno mese stagione log_pm10 pm10 log_auto auto episodio;
run;

title2 'Punto 2: analisi descrittiva delle colonne del file, quartili con PCTLDEF=5';
proc means data=work.traffic n nmiss mean std min q1 median q3 max skewness kurtosis maxdec=3;
    var log_pm10 log_auto temp2m vento dt_temp dir ora giorno;
run;

title2 'Punto 2: PM10 e auto sulla scala originale, con i quartili';
proc means data=work.traffic n mean std min q1 median q3 max maxdec=1;
    var pm10 auto;
run;

proc means data=work.traffic noprint;
    var log_pm10 log_auto;
    output out=work.medie_log(drop=_type_ _freq_) mean=media_log_pm10 media_log_auto;
run;

data work.geometriche;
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
proc corr data=work.traffic pearson nosimple;
    var log_pm10 log_auto temp2m vento dt_temp;
run;

proc means data=work.traffic noprint;
    var seno coseno;
    output out=work.circ(drop=_type_) mean=media_seno media_coseno;
run;

data work.circolare;
    set work.circ;
    r_bar = sqrt(media_seno**2 + media_coseno**2);
    mu = atan2(media_seno, media_coseno) * 180 / constant('pi');
    if mu < 0 then mu = mu + 360;
    z_rayleigh = _freq_ * r_bar**2;
    p_rayleigh = exp(-z_rayleigh);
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
proc univariate data=work.traffic normal;
    var pm10 log_pm10;
    histogram pm10 / normal;
    histogram log_pm10 / normal;
run;

title2 'Punto 2: istogramma del PM10 con la curva normale sovrapposta';
proc sgplot data=work.traffic;
    histogram pm10 / binwidth=10;
    density pm10 / type=normal;
    xaxis label='PM10 (microgrammi per metro cubo)';
run;

title2 'Punto 2: PM10 contro velocita del vento';
proc sgplot data=work.traffic;
    scatter x=vento y=pm10 / markerattrs=(size=4);
    xaxis label='velocita del vento (metri al secondo)';
    yaxis label='PM10 (microgrammi per metro cubo)';
run;

title2 'Direzione del vento: la misura e fine o arrotondata a multipli di dieci?';
proc sql noprint;
    select count(*) into :n_tot from work.traffic;
    select count(distinct dir) into :n_dir from work.traffic;
    select sum(case when dir = int(dir) then 1 else 0 end) / count(*)
        into :quota_interi from work.traffic;
    select sum(case when mod(dir, 10) = 0 then 1 else 0 end) / count(*)
        into :quota_dieci from work.traffic;
    select min(dir), max(dir) into :dir_min, :dir_max from work.traffic;
quit;

data work.diagnosi_dir;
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

proc freq data=work.traffic noprint;
    tables dir / out=work.gradi_freq;
run;

proc sort data=work.gradi_freq;
    by descending count;
run;

title2 'Direzione del vento: i tre gradi piu frequenti, per escludere una direzione sola che comanda';
proc print data=work.gradi_freq(obs=3) noobs label;
    var dir count percent;
    label dir = 'gradi di provenienza' count = 'ore' percent = 'quota (per cento)';
    format percent 6.1;
run;

data work.traffic;
    set work.traffic;
    length settore $17;
    indice_dir = floor((dir + 11.25) / 22.5) + 1;
    if indice_dir > 16 then indice_dir = 1;
    array rosa[16] $17 r1-r16 ('nord', 'nord-nord-est', 'nord-est', 'est-nord-est',
        'est', 'est-sud-est', 'sud-est', 'sud-sud-est', 'sud', 'sud-sud-ovest',
        'sud-ovest', 'ovest-sud-ovest', 'ovest', 'ovest-nord-ovest', 'nord-ovest',
        'nord-nord-ovest');
    settore = rosa[indice_dir];
    drop r1-r16 indice_dir;
    label settore = 'settore della rosa a 16 punte, da nord in senso orario';
run;

data work.rosa;
    length settore $17;
    input ordine settore $;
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

proc means data=work.traffic noprint;
    class settore;
    var vento pm10;
    output out=work.mom_settore n=ore_v ore_p mean=vento_medio pm10_medio
        median=med_v med_pm;
run;

proc sql noprint;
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

proc sql noprint;
    select sum(case when settore in ('nord-est', 'est-nord-est', 'est') then 1 else 0 end)
        into :ore_ne from work.traffic;
    select sum(case when settore in ('sud-sud-ovest', 'sud-ovest', 'ovest-sud-ovest') then 1 else 0 end)
        into :ore_so from work.traffic;
    select sum(case when settore = 'nord-ovest' then 1 else 0 end)
        into :ore_no from work.traffic;
quit;

data work.famiglie;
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
proc sgplot data=work.per_settore;
    vbar settore / response=ore_v stat=sum datalabel;
    xaxis label='settore, da nord in senso orario'
          values=('nord' 'nord-nord-est' 'nord-est' 'est-nord-est' 'est' 'est-sud-est'
                  'sud-est' 'sud-sud-est' 'sud' 'sud-sud-ovest' 'sud-ovest'
                  'ovest-sud-ovest' 'ovest' 'ovest-nord-ovest' 'nord-ovest'
                  'nord-nord-ovest') fitpolicy=rotate;
    yaxis label='ore con vento da quel settore';
run;

title2 'Punto 3: la variabile anno ricavata dal numero del giorno';
proc freq data=work.traffic;
    tables anno anno*mese / nopercent norow nocol;
run;

title2 'Punto 3: PM10 e traffico per anno';
proc means data=work.traffic n mean median min max maxdec=1;
    class anno;
    var pm10 log_pm10 auto;
run;

title2 'Punto 3: distribuzione del PM10 per anno';
proc sgplot data=work.traffic;
    vbox pm10 / category=anno;
    xaxis label='anno';
    yaxis label='PM10 (microgrammi per metro cubo)';
run;

title2 'Punto 4: ranghi con i pari al rango medio, per costruire le quattro classi';
proc rank data=work.traffic out=work.ranghi ties=mean;
    var temp2m dt_temp vento log_pm10;
    ranks r_temp r_grad r_vento r_pm;
run;

data work.classi;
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
proc freq data=work.classi;
    tables classe_temp classe_grad classe_vento classe_pm / nocum;
run;

%macro crosstab(classe=, nome=);

    title2 "Punto 4: &nome contro le quattro classi di PM10, chi-quadro, attesi e residui";
    proc freq data=work.classi;
        tables &classe * classe_pm / chisq expected deviation cellchi2 nopercent norow nocol;
    run;

    title2 "Punto 4: profili di riga e di colonna, &nome contro PM10";
    proc freq data=work.classi;
        tables &classe * classe_pm / nopercent;
    run;

    proc freq data=work.classi noprint;
        tables &classe * classe_pm / out=work.ct_&classe nopercent norow nocol;
    run;

    proc sql noprint;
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

    data work.res2_&classe;
        set work.res_&classe;
        oltre_soglia = (abs(adjres) > probit(1 - 0.05 / 96));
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
proc means data=work.classi n mean std min q1 median q3 max maxdec=2;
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
proc glm data=work.classi;
    class classe_pm;
    model auto = classe_pm;
run;
quit;

proc means data=work.classi noprint;
    class classe_pm;
    var auto;
    output out=work.aov_auto n=quante mean=media css=css;
run;

proc sql noprint;
    select css into :sst_auto from work.aov_auto where _type_ = 0;
    select media into :media_auto from work.aov_auto where _type_ = 0;
quit;

data work.eta_auto;
    set work.aov_auto(where=(_type_ = 1)) end=fine;
    retain ssb 0;
    ssb = ssb + quante * (media - &media_auto)**2;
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
proc npar1way data=work.classi wilcoxon;
    class classe_pm;
    var auto;
run;

title2 'Punto 4: PM10 grezzo fra le quattro classi di temperatura';
proc glm data=work.classi;
    class classe_temp;
    model pm10 = classe_temp;
run;
quit;

data work.stagioni;
    length stagione $9;
    input stagione $;
    datalines;
Inverno
Primavera
Estate
Autunno
;
run;

proc sql noprint;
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

proc sort data=work.traffic out=work.per_stagione;
    by stagione;
run;

title2 'Punto 5: regressione lineare di temp2m su dt_temp, una per stagione';
proc reg data=work.per_stagione;
    by stagione;
    model temp2m = dt_temp / clb;
run;
quit;

proc means data=work.per_stagione noprint;
    by stagione;
    var temp2m;
    output out=work.mom_y(drop=_type_ _freq_) n=n mean=media_y css=syy;
run;

proc means data=work.per_stagione noprint;
    by stagione;
    var dt_temp;
    output out=work.mom_x(drop=_type_ _freq_) mean=media_x css=sxx;
run;

proc sql noprint;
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

data work.tabella5;
    merge work.mom_y work.mom_x work.r5;
    by stagione;
    pendenza = sxy / sxx;
    intercetta = media_y - pendenza * media_x;
    sse = syy - pendenza * sxy;
    mse = sse / (n - 2);
    errore = sqrt(mse / sxx);
    t_stud = pendenza / errore;
    p_valore = 2 * (1 - probt(abs(t_stud), n - 2));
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

data work.per_stagione;
    set work.per_stagione;
    t25 = temp2m + dt_temp;
    label t25 = 'temperatura a 25 m ricavata: temp2m + dt_temp';
run;

proc means data=work.per_stagione noprint;
    by stagione;
    var temp2m t25;
    output out=work.b_mom(drop=_type_ _freq_) mean=med_y med_25 std=sd_y sd_25;
run;

proc sql noprint;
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

data work.benchmark;
    merge work.b_mom work.b_r;
    by stagione;
    k = sd_25 / sd_y;
    atteso = (rho * k - 1) / (k**2 + 1 - 2 * rho * k);
    r2_atteso = ((rho * k - 1)**2) / (k**2 + 1 - 2 * rho * k);
    label rho = 'correlazione fra T2 e T25' k = 'rapporto fra le deviazioni standard'
          atteso = 'pendenza imposta dalla struttura di covarianza'
          r2_atteso = 'R quadro atteso dalla struttura di covarianza';
run;

data work.benchmark;
    merge work.benchmark work.tabella5(keep=stagione pendenza r2);
    by stagione;
run;

title2 'Punto 5: la pendenza osservata e quella imposta dall algebra delle due temperature';
proc print data=work.benchmark noobs label;
    var stagione rho k atteso pendenza r2_atteso r2;
run;

title2 'Punto 5: la regressione interpretabile, temp2m sulla temperatura a 25 m';
proc reg data=work.per_stagione;
    by stagione;
    model temp2m = t25 / clb;
run;
quit;

title2 'Punto 5: le pendenze sono diverse fra le stagioni? Prova F sull interazione';
proc glm data=work.per_stagione;
    class stagione;
    model temp2m = stagione dt_temp stagione*dt_temp / solution;
run;
quit;

title2 'Punto 5: temp2m contro gradiente, una retta per stagione';
proc sgplot data=work.per_stagione;
    scatter x=dt_temp y=temp2m / group=stagione markerattrs=(size=4);
    reg x=dt_temp y=temp2m / group=stagione;
    xaxis label='gradiente 25 m - 2 m (gradi C)';
    yaxis label='temperatura a 2 m (gradi C)';
run;

title2 'Punto 5: diagnostica dei residui, stagione per stagione';
proc reg data=work.per_stagione;
    by stagione;
    model temp2m = dt_temp / dw influence;
    plot rstudent.*predicted.;
run;
quit;

title2 'Appendice: scarto del PM10 dal numero intero e quartile delle auto secondo la convenzione';
proc sql noprint;
    select max(abs(pm10 - round(pm10))) into :scarto_max from work.traffic;
quit;

proc means data=work.traffic noprint pctldef=5;
    var auto;
    output out=work.q1_5(drop=_type_ _freq_) q1=q1_pctldef5;
run;

proc means data=work.traffic noprint pctldef=3;
    var auto;
    output out=work.q1_3(drop=_type_ _freq_) q1=q1_pctldef3;
run;

proc sort data=work.traffic out=work.auto_ord(keep=auto);
    by auto;
run;

data work.q1_pezzi;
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
    q1_tipo7 = x125 + 0.75 * (x126 - x125);
    mediana = (x250 + x251) / 2;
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

title;
footnote;
%chiude_ods;
ods graphics off;
