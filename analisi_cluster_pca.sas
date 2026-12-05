options nodate nonumber ls=128 ps=66 missing='.';

%let cartella = /home/&sysuserid;
%let destinazione = INLINE;
%let seme = 20240101;
%let repliche_righe = 100;
%let repliche_giorni = 100;

data _null_;
    if fileexist("&cartella/TRAFFIC.txt") = 0 then
        put 'ERRORE: TRAFFIC.txt non si trova in &cartella, cambiare la macro variabile cartella';
run;

filename traffic "&cartella/TRAFFIC.txt";

ods graphics on / width=16cm;
%if %upcase(&destinazione) = FILE %then %do;
    ods html path="&cartella" file="cluster_pca_sas.html" style=htmlblue;
%end;

title1 'Cluster e componenti principali sul dataset TRAFFIC, sezioni 7 e 8 del quaderno';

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

proc sort data=work.grezzo out=work.traffic;
    by giorno ora;
run;

data work.traffic;
    set work.traffic;
    length stagione $9;
    data_mis = '01OCT2001'd + (giorno - 1);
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
    episodio = (pm10 > 100);
    punto = _n_;
run;

proc stdize data=work.traffic out=work.standard method=std;
    var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
run;

proc sql noprint;
    select count(*) into :n_ore from work.standard;
    select count(distinct giorno) into :n_giorni from work.traffic;
quit;

title2 'Sezione 7: le nove variabili del clustering, standardizzate';
proc means data=work.standard n mean std min max maxdec=3;
    var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
run;

title2 'Sezione 7: metodo di Ward con CCC, pseudo-F e pseudo-t quadro';
proc cluster data=work.standard method=ward ccc pseudo outtree=work.arboreo;
    id punto;
    var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
run;

title2 'Sezione 7: taglio del dendrogramma a tre gruppi';
proc tree data=work.arboreo nclusters=3 out=work.gruppi noprint;
    id punto;
run;

proc sort data=work.gruppi;
    by punto;
run;

proc sort data=work.traffic;
    by punto;
run;

data work.traffic;
    merge work.traffic work.gruppi(keep=punto cluster);
    by punto;
run;

title2 'Sezione 7: quante ore per gruppo';
proc freq data=work.traffic;
    tables cluster / nocum;
run;

title2 'Sezione 7: profilo medio dei gruppi sulle variabili grezze';
proc means data=work.traffic n mean std min median max maxdec=2;
    class cluster;
    var pm10 log_pm10 log_auto auto temp2m vento ora;
run;

title2 'Sezione 7: il PM10 ordina i gruppi? Kruskal-Wallis complessivo';
proc npar1way data=work.traffic wilcoxon;
    class cluster;
    var log_pm10;
run;

%macro confronto(a=, b=);
    title3 "Sezione 7: confronto fra i gruppi &a e &b, Mann-Whitney";
    proc npar1way data=work.traffic wilcoxon;
        where cluster in (&a, &b);
        class cluster;
        var log_pm10;
    run;
%mend confronto;

%confronto(a=1, b=2);
%confronto(a=1, b=3);
%confronto(a=2, b=3);

title2 'Sezione 7: validazione sulle variabili che il clustering non ha usato, stagione';
proc freq data=work.traffic;
    tables cluster * stagione / chisq nopercent norow nocol;
run;

title2 'Sezione 7: validazione sulle variabili che il clustering non ha usato, episodi sopra 100';
proc freq data=work.traffic;
    tables cluster * episodio / chisq nopercent norow nocol;
run;

proc sql noprint;
    create table work.coppie_giorno as
    select distinct cluster, giorno from work.traffic;
quit;

proc sql noprint;
    create table work.giorni_per_gruppo as
    select cluster, count(*) as giorni
    from work.coppie_giorno
    group by cluster;
quit;

title2 'Sezione 7: giorni distinti toccati da ogni gruppo, un giorno puo comparire in due gruppi';
proc print data=work.giorni_per_gruppo noobs label;
run;

%macro taglia(k=);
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

data work.tagli;
    merge work.gruppi_2(keep=punto cluster rename=(cluster=k2))
          work.gruppi_3(keep=punto cluster rename=(cluster=k3))
          work.gruppi_4(keep=punto cluster rename=(cluster=k4))
          work.gruppi_5(keep=punto cluster rename=(cluster=k5))
          work.gruppi_6(keep=punto cluster rename=(cluster=k6));
    by punto;
run;

proc iml;
    use work.standard;
    read all var {log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora} into Z;
    close work.standard;

    n = nrow(Z);
    MAT = j(n, n, 0);
    do i = 1 to n - 1;
        do jj = i + 1 to n;
            dist = sqrt(sum((Z[i, ] - Z[jj, ])##2));
            MAT[i, jj] = dist;
            MAT[jj, i] = dist;
        end;
    end;

    start silhouette(g) global(MAT, n);
        s = j(n, 1, 0);
        livelli = unique(g)`;
        do i = 1 to n;
            idxa = loc(g = g[i]);
            na = ncol(idxa) - 1;
            b = 1e30;
            do c = 1 to nrow(livelli);
                if livelli[c] ^= g[i] then do;
                    idxc = loc(g = livelli[c]);
                    m = sum(MAT[i, idxc]) / ncol(idxc);
                    if m < b then b = m;
                end;
            end;
            if na > 0 then do;
                a = sum(MAT[i, idxa]) / na;
                if max(a, b) > 0 then s[i] = (b - a) / max(a, b);
            end;
        end;
        return(s);
    finish;

    use work.tagli;
    read all var {k2 k3 k4 k5 k6} into G;
    close work.tagli;

    riassunto = j(5, 3, 0);
    do j = 1 to 5;
        g = G[, j];
        s = silhouette(g);
        riassunto[j, 1] = j + 1;
        riassunto[j, 2] = s[:,];
        riassunto[j, 3] = sum(s < 0);
        if j = 2 then s_3 = s;
    end;

    nomi_sil = {'k' 'media' 'negative'};
    nomi_ore = {'s'};
    create work.silhouette_k from riassunto [colname=nomi_sil];
    append from riassunto;
    close work.silhouette_k;

    create work.sil_ore_3 from s_3 [colname=nomi_ore];
    append from s_3;
    close work.sil_ore_3;
quit;

data work.silhouette_k;
    set work.silhouette_k;
    label k = 'numero di cluster' media = 'silhouette media'
          negative = 'ore con silhouette negativa';
run;

title2 'Sezione 7: silhouette media al variare di k, sotto 0,25 nessuna struttura sostanziale';
proc print data=work.silhouette_k noobs label;
    format media 7.3;
run;

data work.silhouette_gruppi;
    merge work.sil_ore_3 work.traffic(keep=cluster);
run;

title2 'Sezione 7: silhouette per gruppo con k = 3';
proc means data=work.silhouette_gruppi n mean min max maxdec=3;
    class cluster;
    var s;
run;

%macro riferimento(metodo=, out=);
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

%macro ari(base=, nuova=, out=);

    proc sql noprint;
        create table work.ct_&out as
        select a.cluster as c0, b.cluster as c1, count(*) as n_cella
        from &base as a inner join &nuova as b
        on a.punto = b.punto
        group by a.cluster, b.cluster;
    quit;

    proc sql noprint;
        select sum(n_cella * (n_cella - 1) / 2) into :s_celle from work.ct_&out;
        select sum(n_cella) into :n_tot from work.ct_&out;
    quit;

    proc sql noprint;
        create table work.riga_&out as
        select c0, sum(n_cella) as tot
        from work.ct_&out
        group by c0;
        create table work.col_&out as
        select c1, sum(n_cella) as tot
        from work.ct_&out
        group by c1;
        select sum(tot * (tot - 1) / 2) into :s_righe from work.riga_&out;
        select sum(tot * (tot - 1) / 2) into :s_col from work.col_&out;
    quit;

    data work.ari_&out;
        ari = (&s_celle - &s_righe * &s_col / (&n_tot * (&n_tot - 1) / 2))
            / (0.5 * (&s_righe + &s_col) - &s_righe * &s_col / (&n_tot * (&n_tot - 1) / 2));
        label ari = 'indice ARI contro la partizione completa';
    run;

%mend ari;

%macro stabilita(metodo=ward, tipo=righe, ripetizioni=100, base=work.rif_ward);

    %if %upcase(&tipo) = RIGHE %then %do;
        %let n_tenuti = &n_ore;
    %end;
    %else %do;
        %let n_tenuti = %eval(&n_giorni * 8 / 10);
        proc sql noprint;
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

        proc cluster data=work.campione method=&metodo outtree=work.arb_rep noprint;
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

        %ari(base=&base, nuova=work.etichette_rep, out=singola)

        proc append base=work.ari_&metodo._&tipo data=work.ari_singola;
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
proc factor data=work.standard method=prin n=5 priors=one msa scree;
    var log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora;
run;

title2 'Sezione 8: autovalori, carichi, KMO e MSA calcolati dalla matrice di correlazione';
proc iml;
    use work.standard;
    read all var {log_pm10 log_auto temp2m vento dt_temp seno coseno seno_ora coseno_ora} into Z;
    close work.standard;

    n = nrow(Z);
    p = ncol(Z);
    R = corr(Z);

    call eigen(lambda, V, R);
    lam = j(p, 1, 0);
    do i = 1 to p;
        lam[i] = lambda[i];
    end;

    do jj = 1 to 5;
        colonna = abs(V[, jj]);
        pos = colonna[<:>];
        if V[pos, jj] < 0 then V[, jj] = -V[, jj];
    end;

    carichi = V[, 1:5] * diag(sqrt(lam[1:5]));
    punteggi = Z * V[, 1:5];

    invR = inv(R);
    radici = 1 / sqrt(vecdiag(invR));
    parziali = -invR # (radici * radici`);
    R_off = R - diag(vecdiag(R));
    parziali = parziali - diag(vecdiag(parziali));

    kmo = sum(R_off##2) / (sum(R_off##2) + sum(parziali##2));

    msa = j(p, 1, 0);
    do i = 1 to p;
        num = sum(R_off[i, ]##2);
        msa[i] = num / (num + sum(parziali[i, ]##2));
    end;

    mappe = j(8, 1, 0);
    do k = 0 to 7;
        if k = 0 then residuo = R;
        else do;
            carico_k = V[, 1:k] * diag(sqrt(lam[1:k]));
            residuo = R - carico_k * carico_k`;
        end;
        radici_res = sqrt(vecdiag(residuo));
        parz = residuo / (radici_res * radici_res`);
        do i = 1 to p;
            parz[i, i] = 0;
        end;
        mappe[k + 1] = sum(parz##2) / (p * (p - 1));
    end;

    call randseed(&seme);
    nrep = 1000;
    simulati = j(nrep, p, 0);
    do rep = 1 to nrep;
        X = normal(j(n, p, 0));
        Rr = corr(X);
        valori = eigval(Rr);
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

    nomi_pc = {'PC1' 'PC2' 'PC3' 'PC4' 'PC5'};
    nomi_sim = {'a1' 'a2' 'a3' 'a4' 'a5' 'a6' 'a7' 'a8' 'a9'};
    nomi_lam = {'autovalore'};
    nomi_msa = {'msa'};
    nomi_mappe = {'mappe'};
    nomi_kmo = {'kmo'};

    create work.autovalori_iml from lam [colname=nomi_lam];
    append from lam;
    close work.autovalori_iml;

    create work.carichi_iml from carichi [colname=nomi_pc];
    append from carichi;
    close work.carichi_iml;

    create work.punteggi_iml from punteggi [colname=nomi_pc];
    append from punteggi;
    close work.punteggi_iml;

    create work.msa_iml from msa [colname=nomi_msa];
    append from msa;
    close work.msa_iml;

    create work.mappe_iml from mappe [colname=nomi_mappe];
    append from mappe;
    close work.mappe_iml;

    create work.simulati_iml from simulati [colname=nomi_sim];
    append from simulati;
    close work.simulati_iml;

    kmo_m = j(1, 1, kmo);
    create work.kmo_iml from kmo_m [colname=nomi_kmo];
    append from kmo_m;
    close work.kmo_iml;
quit;

title2 'Sezione 8: indice complessivo KMO, sopra 0,50 la matrice si presta';
proc print data=work.kmo_iml noobs label;
    label kmo = 'indice KMO complessivo';
    format kmo 7.3;
run;

data work.autovalori;
    set work.autovalori_iml;
    componente = _n_;
    quota = 100 * autovalore / 9;
    cumulata + quota;
    caduta = lag(autovalore) - autovalore;
    asta = 0;
    do i = componente to 9;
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

proc means data=work.simulati_iml noprint;
    output out=work.soglie_p95 p95=t1-t9;
run;

data work.soglie_verticali;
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

data work.criteri;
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

data work.aste;
    set work.criteri end=fine;
    retain k_kaiser 0 k_parallel 0 k_asta 0 fermo_kaiser 0 fermo_parallel 0 fermo_asta 0;
    if not fermo_kaiser and kaiser = 1 then k_kaiser + 1;
    else fermo_kaiser = 1;
    if not fermo_parallel and sopra_parallel = 1 then k_parallel + 1;
    else fermo_parallel = 1;
    if not fermo_asta and sopra_asta = 1 then k_asta + 1;
    else fermo_asta = 1;
    if fine then output;
    keep k_kaiser k_parallel k_asta;
run;

data work.conteggi;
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

data work.bartlett;
    set work.autovalori end=fine;
    array lam[9] _temporary_;
    retain n_oss &n_ore p_var 9;
    lam[_n_] = autovalore;
    if fine then do k = 0 to 4;
        s = 0;
        do j = k + 1 to p_var;
            s = s + log(lam[j]);
        end;
        t_bartlett = (n_oss - 1) - (2 * p_var + 4 * k + 5) / 6;
        chi = -t_bartlett * s;
        gl = (p_var - k - 1) * (p_var - k + 2) / 2;
        p = 1 - probchi(chi, gl);
        output;
    end;
    keep k chi gl p;
    label k = 'componenti gia estratte' chi = 'chi quadro' p = 'valore di p';
run;

title2 'Sezione 8: test di Bartlett sulle componenti rimaste';
proc print data=work.bartlett noobs label;
    format chi 8.2 p 8.4;
run;

data work.mappe;
    set work.mappe_iml;
    componente = _n_ - 1;
    label mappe = 'criterio MAP di Velicer' componente = 'componenti estratte';
run;

title2 'Sezione 8: criterio MAP di Velicer, si sceglie il numero che lo minimizza';
proc print data=work.mappe noobs label;
    var componente mappe;
    format mappe 7.5;
run;

data work.carichi;
    set work.carichi_iml;
    length variabile $20;
    select (_n_);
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
    comunalita3 = PC1**2 + PC2**2 + PC3**2;
    comunalita5 = comunalita3 + PC4**2 + PC5**2;
    cos2_pc1pc2 = PC1**2 + PC2**2;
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

data work.diagnosi;
    merge work.carichi work.msa_iml;
run;

title2 'Sezione 8: indice MSA variabile per variabile, sotto 0,50 la variabile andrebbe tolta';
proc sort data=work.diagnosi;
    by msa;
run;

proc print data=work.diagnosi noobs label;
    var variabile msa;
    format msa 7.3;
run;

data work.assi_lunghi;
    set work.carichi;
    if variabile in ('coseno', 'seno', 'coseno_ora', 'seno_ora');
    keep variabile PC1-PC5;
run;

proc transpose data=work.assi_lunghi out=work.assi;
    id variabile;
    var PC1-PC5;
run;

data work.assi;
    set work.assi;
    componente = _n_;
    length nome_dir $17;
    gradi_dir = atan2(seno, coseno) * 180 / constant('pi');
    if gradi_dir < 0 then gradi_dir = gradi_dir + 360;
    indice = floor((gradi_dir + 11.25) / 22.5) + 1;
    if indice > 16 then indice = 1;
    array rosa[16] $17 r1-r16 ('nord', 'nord-nord-est', 'nord-est', 'est-nord-est',
        'est', 'est-sud-est', 'sud-est', 'sud-sud-est', 'sud', 'sud-sud-ovest',
        'sud-ovest', 'ovest-sud-ovest', 'ovest', 'ovest-nord-ovest', 'nord-ovest',
        'nord-nord-ovest');
    nome_dir = rosa[indice];
    forza_dir = sqrt(coseno**2 + seno**2);
    gradi_ora = atan2(seno_ora, coseno_ora) * 180 / constant('pi');
    if gradi_ora < 0 then gradi_ora = gradi_ora + 360;
    ore = mod(gradi_ora * 24 / 360 + 1, 24);
    ora_intera = int(ore);
    minuti = round((ore - ora_intera) * 60);
    if minuti = 60 then do;
        ora_intera = mod(ora_intera + 1, 24);
        minuti = 0;
    end;
    forza_ora = sqrt(coseno_ora**2 + seno_ora**2);
    orario = put(ora_intera, z2.) || ':' || put(minuti, z2.);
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

data work.punteggi;
    set work.punteggi_iml;
    punto = _n_;
run;

data work.punteggi;
    merge work.punteggi work.gruppi(keep=punto cluster);
    by punto;
run;

proc iml;
    use work.punteggi;
    read all var {PC1 PC2 PC3 PC4 PC5} into S;
    read all var {cluster} into g;
    close work.punteggi;

    quota = j(3, 3, 0);
    do piano = 1 to 3;
        if piano = 1 then coppia = {1 2};
        else if piano = 2 then coppia = {1 3};
        else coppia = {1 5};
        Sp = S[, coppia];
        totale = sum(Sp##2);
        fra = 0;
        do c = 1 to 3;
            idx = loc(g = c);
            if ncol(idx) > 0 then do;
                media = Sp[idx, ][:, ];
                fra = fra + ncol(idx) * sum(media##2);
            end;
        end;
        quota[piano, 1] = piano;
        quota[piano, 2] = fra;
        quota[piano, 3] = 100 * fra / totale;
    end;

    nomi_piani = {'piano' 'fra' 'per_cento'};
    create work.quote_piani from quota [colname=nomi_piani];
    append from quota;
    close work.quote_piani;
quit;

data work.quote_piani;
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

data work.biplot;
    set work.carichi(keep=variabile PC1 PC2);
    rename PC1 = x PC2 = y;
run;

data work.biplot;
    set work.biplot;
    output;
    x = 0;
    y = 0;
    output;
run;

title2 'Sezione 8: biplot delle prime due componenti';
proc sgplot data=work.biplot aspect=1;
    series x=x y=y / group=variabile lineattrs=(color=steelblue);
    scatter x=x y=y / markerattrs=(size=1 color=steelblue);
    text x=x y=y text=variabile / position=right fontsize=7;
    refline 0 / axis=x lineattrs=(color=grey);
    refline 0 / axis=y lineattrs=(color=grey);
    xaxis label='prima componente (traffico e ora del giorno)' min=-1 max=1;
    yaxis label='seconda componente (direzione del vento)' min=-1 max=1;
run;

title;
%if %upcase(&destinazione) = FILE %then %do;
    ods html close;
%end;
ods graphics off;
