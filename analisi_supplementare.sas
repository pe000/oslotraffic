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
        ods html path="&cartella" file="supplementare_sas.html" style=htmlblue;
    %end;
%mend apre_ods;

%macro chiude_ods;
    %if %upcase(&destinazione) = FILE %then %do;
        ods html close;
    %end;
%mend chiude_ods;

ods graphics on / width=16cm;
%apre_ods;

title1 'Analisi supplementare del dataset TRAFFIC, sezioni 6-13 del quaderno';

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
run;

proc sort data=work.grezzo out=work.ordinato;
    by giorno ora;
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
    weekend = (weekday(data_mis) in (1, 7));
    m2 = (mese = 2);
    m3 = (mese = 3);
    m4 = (mese = 4);
    m5 = (mese = 5);
    m11 = (mese = 11);
    m12 = (mese = 12);
    label log_pm10 = 'logaritmo del PM10' log_auto = 'logaritmo delle auto'
          temp2m = 'temperatura a 2 m' vento = 'velocita del vento'
          dt_temp = 'gradiente 25 m - 2 m' seno = 'vento da est (+) o da ovest (-)'
          coseno = 'vento da nord (+) o da sud (-)' seno_ora = 'ore 6 (+) o 18 (-)'
          coseno_ora = 'mezzanotte (+) o mezzogiorno (-)'
          weekend = '1 nelle ore di fine settimana' pm10 = 'PM10 (microgrammi per metro cubo)';
run;

proc means data=work.traffic noprint;
    var log_pm10 log_auto vento;
    output out=work.momenti(drop=_type_ _freq_)
        css=sst_pm sst_auto sst_vento mean=media_pm media_auto media_vento;
run;

proc sql noprint;
    select sst_pm, media_auto, media_vento into :sst_pm, :media_auto, :media_vento
    from work.momenti;
    select count(*) into :n_ore from work.traffic;
quit;

%macro indici(modello=, nome=, k=);

    proc reg data=work.traffic noprint;
        model &modello;
        output out=work.residui_&nome r=residuo_&nome;
    run;
    quit;

    proc sql noprint;
        select count(*), sum(residuo_&nome ** 2) into :quante, :somma
        from work.residui_&nome;
    quit;

    data work.ic_&nome;
        length modello $16;
        modello = "&nome";
        n_oss = &quante;
        k_parametri = &k;
        sse = &somma;
        aic = n_oss * (log(2 * constant('pi')) + log(sse / n_oss) + 1) + 2 * k_parametri;
        bic = aic - 2 * k_parametri + k_parametri * log(n_oss);
        label n_oss = 'ore' k_parametri = 'parametri stimati'
              sse = 'somma dei quadrati dei residui' aic = 'AIC' bic = 'BIC';
    run;

%mend indici;

title2 'Sezione 6: regressione del logaritmo del PM10 sulla velocita del vento';
proc reg data=work.traffic;
    model log_pm10 = vento / clb dw acov hccmethod=3;
run;
quit;

proc reg data=work.traffic noprint;
    model log_pm10 = vento;
    output out=work.residui6 r=residuo6;
run;
quit;

data work.residui6;
    set work.residui6;
    residuo2 = residuo6**2;
run;

proc sql noprint;
    select mean(residuo2), mean(vento) into :m_res, :m_vento from work.residui6;
    select (sum((residuo2 - &m_res) * (vento - &m_vento))**2) /
           (sum((residuo2 - &m_res)**2) * sum((vento - &m_vento)**2))
      into :r2_ausiliaria
    from work.residui6;
quit;

data work.bp6;
    r2_ausiliaria = &r2_ausiliaria;
    lm = &n_ore * r2_ausiliaria;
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
proc reg data=work.traffic(where=(pm10 > 2));
    model log_pm10 = vento / clb;
run;
quit;

title2 'Sezione 9: modello multiplo con beta standardizzati, VIF, IC e prove annidate';
proc reg data=work.traffic outest=work.est9;
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora / vif stb clb;
    test seno = 0, coseno = 0;
    test seno_ora = 0, coseno_ora = 0;
    test seno = 0, coseno = 0, seno_ora = 0, coseno_ora = 0;
    test temp2m = 0, dt_temp = 0;
run;
quit;

data work.effetti9;
    set work.est9;
    auto_raddoppio = (exp(log_auto * log(2)) - 1) * 100;
    vento_un_metro = (exp(vento) - 1) * 100;
    label auto_raddoppio = 'variazione del PM10 raddoppiando le auto (per cento)'
          vento_un_metro = 'variazione del PM10 per un metro al secondo in piu (per cento)';
run;

title2 'Sezione 9: effetto delle due variabili sul PM10 grezzo, cioe exp(b) meno 1';
proc print data=work.effetti9 noobs label;
    var auto_raddoppio vento_un_metro;
run;

title2 'Sezione 9: le stesse variabili una per volta, per il confronto con il modello completo';
proc corr data=work.traffic pearson nosimple;
    var log_pm10 log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora;
run;

title2 'Sezione 10: fine settimana, confronto non parametrico su PM10 e auto';
proc npar1way data=work.traffic wilcoxon;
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
proc reg data=work.traffic;
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora weekend / clb;
    test weekend = 0;
run;
quit;

title2 'Sezione 10: con le indicatrici di mese, prova F congiunta sui sei mesi';
proc reg data=work.traffic;
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora weekend
          m2 m3 m4 m5 m11 m12 / clb;
    test m2 = 0, m3 = 0, m4 = 0, m5 = 0, m11 = 0, m12 = 0;
run;
quit;

data work.confronto;
    set work.ic_base work.ic_weekend work.ic_weekend_mesi;
run;

title2 'Sezione 10: confronto dei modelli, con AIC e BIC sulla log-verosimiglianza';
proc print data=work.confronto noobs label;
    var modello n_oss k_parametri sse aic bic;
    format sse 10.3 aic bic 10.2;
run;

data work.modelli;
    if _n_ = 1 then set work.momenti;
    set work.traffic;
    log_auto_c = log_auto - media_auto;
    vento_c = vento - media_vento;
    interazione = log_auto_c * vento_c;
run;

title2 'Sezione 11: interazione fra traffico e vento, con la prova F sul prodotto';
proc reg data=work.modelli outest=work.est11;
    model log_pm10 = log_auto_c vento_c temp2m dt_temp seno coseno seno_ora coseno_ora interazione
          / clb;
    test interazione = 0;
run;
quit;

data work.effetti11;
    set work.est11;
    do vento_simulato = 1 to 9;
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
proc surveyreg data=work.modelli;
    cluster giorno;
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora / solution;
run;
quit;

title2 'Sezione 12: fine settimana con gli errori raggruppati per giorno';
proc surveyreg data=work.modelli;
    cluster giorno;
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora weekend / solution;
    test weekend;
run;
quit;

title2 'Sezione 12: interazione con gli errori raggruppati per giorno';
proc surveyreg data=work.modelli;
    cluster giorno;
    model log_pm10 = log_auto_c vento_c temp2m dt_temp seno coseno seno_ora coseno_ora interazione
          / solution;
    test interazione;
run;
quit;

title2 'Sezione 12: diagnostica dei residui del modello del punto 9';
proc reg data=work.modelli;
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora
          / dw influence;
    output out=work.residui9 r=residuo9 cookd=cook9 p=previsto9;
run;
quit;

data work.reset9;
    set work.residui9;
    previsto2 = previsto9**2;
    previsto3 = previsto9**3;
run;

title2 'Sezione 12: prova RESET di Ramsey, con i quadrati e i cubi dei valori previsti';
proc reg data=work.reset9;
    model log_pm10 = log_auto vento temp2m dt_temp seno coseno seno_ora coseno_ora
          previsto2 previsto3 / clb;
    test previsto2 = 0, previsto3 = 0;
run;
quit;

proc means data=work.residui9 noprint;
    var residuo9;
    output out=work.momenti_res n=n_res skewness=asim kurtosis=curt;
run;

data work.jarque;
    set work.momenti_res;
    jarque_bera = n_res / 6 * (asim**2 + curt**2 / 4);
    p = 1 - probchi(jarque_bera, 2);
    label asim = 'asimmetria' curt = 'curtosi in eccesso'
          jarque_bera = 'statistica di Jarque-Bera' p = 'p';
run;

title2 'Sezione 12: normalita dei residui, Jarque-Bera dai due momenti';
proc print data=work.jarque noobs label;
    var asim curt jarque_bera p;
    format p pvalue8.4;
run;

data work.coppie;
    set work.residui9;
    giorno_prec = lag(giorno);
    ora_prec = lag(ora);
    residuo_prec = lag(residuo9);
    if _n_ > 1 and giorno = giorno_prec and ora = ora_prec + 1;
run;

title2 'Sezione 12: autocorrelazione misurata solo fra le ore davvero consecutive';
proc corr data=work.coppie pearson nosimple;
    var residuo_prec residuo9;
run;

title2 'Sezione 12: ore con distanza di Cook sopra la soglia 4/n';
proc print data=work.residui9 noobs label;
    var giorno ora pm10 cook9;
    where cook9 > 0.008;
    format cook9 8.4;
run;

title2 'Sezione 13: copertura del campione, mesi assenti e probabilita della restrizione';
proc sql noprint;
    select min(giorno), max(giorno) into :primo, :ultimo from work.traffic;
quit;

data work.calendario;
    do d = &primo to &ultimo;
        giorno = d;
        data_mis = '01OCT2001'd + (d - 1);
        mese = month(data_mis);
        output;
    end;
run;

proc sql noprint;
    select count(*), sum(mese in (6, 7, 8, 9, 10)) into :n_finestra, :n_assenti
    from work.calendario;
quit;

data work.calendario_consegna;
    do d = 1 to ('31AUG2003'd - '01OCT2001'd + 1);
        data_mis = '01OCT2001'd + (d - 1);
        mese = month(data_mis);
        output;
    end;
run;

proc sql noprint;
    select count(*), sum(mese in (6, 7, 8, 9, 10)) into :n_consegna, :n_assenti_consegna
    from work.calendario_consegna;
quit;

data work.limiti;
    ore = &n_ore;
    giorni_finestra = &n_finestra;
    giorni_mesi_assenti = &n_assenti;
    copertura = 100 * &n_ore / (&n_finestra * 24);
    quota_campionata = (&n_finestra - &n_assenti) / &n_finestra;
    probabilita_finestra = quota_campionata ** &n_ore;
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

proc means data=work.traffic noprint;
    class giorno;
    var ora;
    output out=work.ore_giorno n=ore_giorno;
run;

proc means data=work.ore_giorno(where=(_type_ = 1)) noprint;
    var ore_giorno;
    output out=work.mediana_ore median=mediana_ore max=max_ore;
run;

proc sql noprint;
    select count(*), count(distinct giorno), sum(pm10 <= 2.0001), sum(pm10 > 100),
           count(distinct case when pm10 > 100 then giorno else . end)
      into :n_ore, :n_giorni, :n_censurate, :n_episodi, :n_giorni_episodio
    from work.traffic;
quit;

data work.dipendenze;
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
%chiude_ods;
ods graphics off;
