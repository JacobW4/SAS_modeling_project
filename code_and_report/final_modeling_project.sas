/***************************************************************
  DSC 531 Regression Project - IPEDS23
  Q1: Predict baccalaureate graduation rate (GBA6RTT)
  Q2: Predict Public vs Private control

****************************************************************/


/***************************************************
  STEP 1: Build the dataset + candidate variable lists
****************************************************/

libname IPEDS23 '~/IPEDS23';
options fmtsearch=(IPEDS23);

/*---------------------------------------------
  1.1 Merge all IPEDS23 tables on unitid
----------------------------------------------*/
data step1;
  merge IPEDS23.adm23(in=adm)
        IPEDS23.degRatio23(in=Deg)
        IPEDS23.drvadm23(in=drvadm)
        IPEDS23.drvhr23(in=HR)
        IPEDS23.ef23d(in=ef)
        IPEDS23.Financial(in=Fin)
        IPEDS23.grads23(in=grads)
        IPEDS23.HeadCount23(in=HC)
        IPEDS23.ic2023(in=IC)
        IPEDS23.pell23(in=pell)
        IPEDS23.sfa23p(in=sfa)
        IPEDS23.hd23(in=hd);
  by unitid;

  /* keep only schools that appear in every table */
  if adm and Deg and drvadm and HR and ef
     and Fin and grads and hd and hc
     and ic and pell and sfa;

  drop instnm;
run;

proc sort data=step1 nodupkey;
  by unitid;
run;

/*---------------------------------------------
  1.2 Load formats
----------------------------------------------*/
proc format lib=ipeds23 cntlout=IPEDS23Formats;
run;

data ipeds23formats;
  set ipeds23formats;
  where fmtname ne 'COUNTYCD' and fmtname not contains '_C';
run;

proc format cntlin=IPEDS23Formats;
run;
options fmtsearch=(work);

/*---------------------------------------------
  1.3 Split variables into categorical vs quantitative
----------------------------------------------*/
proc contents data=step1 varnum;
  ods output position=variables;
run;

data categorical quantitative;
  set variables;
  where type eq 'Num' and substr(variable,1,3) ne 'C21';
  if anyalpha(format) then output categorical;
  else output quantitative;
run;

data CatList;
  set categorical end=last;
  length list $1500;
  where variable not contains 'NONCRDT';
  retain list;
  list=catx(' ',list,variable);
  if last then do;
    output;
    call symputx("CatList",list);
  end;
  keep list;
run;

/*---------------------------------------------
  1.4 Missing-value check macro
----------------------------------------------*/
%macro missingCheck(list);
proc datasets lib=work nolist;
  delete MissingAmt;
run;

%let c=1;
%let var=%scan(&List,&c);
%do %until(&var eq );
  proc sql;
    %if(&c eq 1) %then %do;
      create table MissingAmt as
        select "&var" as variable, sum(&var le 0)/count(&var) as missPct
        from step1;
    %end;
    %else %do;
      create table missing as
        select "&var" as variable, sum(&var le 0)/count(&var) as missPct
        from step1;
      create table MissingAmt as
        select * from missing
        union
        select * from MissingAmt;
    %end;
  quit;
  %let c=%eval(&c+1);
  %let var=%scan(&List,&c);
%end;
%mend;

ods select none;

/* keep categorical vars with < 10% missing */
%missingCheck(&catlist);
data FinalCat;
  set MissingAmt end=last;
  length list $1500;
  retain list;
  if misspct lt 0.10 then list=catx(' ',list,variable);
  if last then do;
    output;
    call symputx("FinalCat",list);
  end;
  keep list;
run;

/* quantitative list */
data quantList;
  set quantitative end=last;
  length list $1500;
  retain list;
  list=catx(' ',list,variable);
  if last then do;
    output;
    call symputx("QuantList",list);
  end;
  keep list;
run;

/* keep quantitative vars with < 10% missing */
%missingCheck(&quantlist);
data FinalQuant;
  set MissingAmt end=last;
  length list $1500;
  retain list;
  if misspct lt 0.10 then list=catx(' ',list,variable);
  if last then do;
    output;
    call symputx("FinalQuant",list);
  end;
  keep list;
run;

ods select all;

/*---------------------------------------------
  1.5 Checks
----------------------------------------------*/
%put NOTE: FinalCat = &FinalCat;
%put NOTE: FinalQuant = &FinalQuant;

proc means data=step1 n nmiss mean min max;
  var gba6rtt;
run;

proc freq data=step1;
  table control;
run;

proc sql;
  select count(*) as n_schools from step1;
quit;


/***************************************************
  STEP 2: Variable lists (leakage removed) + train/test split
****************************************************/

/*---------------------------------------------
  2.1 Helper macro: remove words from a list
----------------------------------------------*/
%macro dropVars(list, drop);
  %local i w out;
  %let out=;
  %do i=1 %to %sysfunc(countw(&list, %str( )));
    %let w=%scan(&list, &i, %str( ));
    %if %sysfunc(indexw(%upcase(&drop), %upcase(&w))) = 0 %then %let out=&out &w;
  %end;
  &out
%mend;

/* dropped from both questions: ID + men/women splits (redundant with totals) */
%let dropBoth = unitid ADMSSNM ADMSSNW APPLCNM APPLCNW ENRLM ENRLW
                ENRLFTM ENRLFTW DVADM02 DVADM03 DVADM05 DVADM06 DVADM08 DVADM09;

/* finance ratios: leakage for Q2 (GASB vs FASB reporting depends on control) */
%let finVars = F1ACSPFT F1CORREV F1INSTFT F1INSUFT F1PGGCPC F1STSVFT
               F1SWACSP F1SWINSP F1SWISPP F1SWSTSP F1TUFEPC;

/*---------------------------------------------
  2.2 Q1 lists (target = GBA6RTT)
      Leakage removed: GBA6RTM, GBA6RTW (men/women grad rates)
      Redundant: CNTLAFFI (duplicates CONTROL)
----------------------------------------------*/
%let Q1Cat   = %dropVars(&FinalCat,   CNTLAFFI);
%let Q1Quant = %dropVars(&FinalQuant, &dropBoth GBA6RTT GBA6RTM GBA6RTW);

/*---------------------------------------------
  2.3 Q2 lists (target = PUBLIC)
      Leakage removed: CONTROL (target), CNTLAFFI (encodes control),
      TUITVARY (in/out-of-state tuition = public), F1 finance ratios
----------------------------------------------*/
%let Q2Cat   = %dropVars(&FinalCat,   CONTROL CNTLAFFI TUITVARY);
%let Q2Quant = %dropVars(&FinalQuant, &dropBoth GBA6RTM GBA6RTW &finVars);

%put NOTE: Q1Cat   = &Q1Cat;
%put NOTE: Q1Quant = &Q1Quant;
%put NOTE: Q2Cat   = &Q2Cat;
%put NOTE: Q2Quant = &Q2Quant;

/*---------------------------------------------
  2.4 Modeling dataset
      - 70/30 train/test split (same split for every model)
      - public = binary Q2 target
      - q1_keep: Q1 schools (incoming class >= &minClass,
        tiny cohorts give noisy 0%/100% grad rates)
      - q1_eval / q2_eval: complete-data schools every model
        is scored on, so comparisons are fair
----------------------------------------------*/
%let minClass = 50;

data model;
  set step1;
  call streaminit(42);
  length role $5;
  if rand('uniform') < 0.7 then role = 'TRAIN';
  else role = 'TEST';

  public  = (control = 1);   /* 1 = Public, 0 = Private */

  q1_keep = (gba6rtt ne . and ENRLFT >= &minClass);
  q1_eval = (q1_keep = 1 and nmiss(of &Q1Cat &Q1Quant) = 0);
  q2_eval = (nmiss(of &Q2Cat &Q2Quant) = 0);
run;

/*---------------------------------------------
  2.5 Checks
----------------------------------------------*/
proc freq data=model;
  tables role role*public q1_keep*role q1_eval*role q2_eval*role
         / nocol nopercent norow;
run;

proc means data=model n nmiss mean std;
  class role;
  var gba6rtt;
run;

/* schools lost at each minimum class size (justifies &minClass) */
proc sql;
  title "Schools lost at each minimum class size";
  select sum(ENRLFT < 20)  as under_20,
         sum(ENRLFT < 50)  as under_50,
         sum(ENRLFT < 100) as under_100,
         sum(ENRLFT < 200) as under_200,
         count(*)          as total
  from model
  where gba6rtt ne . and ENRLFT ne .;
quit;
title;

/* finance variables by control (supports the Q2 leakage decision) */
proc means data=model n nmiss mean min max;
  class public;
  var &finVars;
run;


/***************************************************
  STEP 3: Q1 Model 1 - Linear Regression (stepwise SBC)
****************************************************/

/*---------------------------------------------
  3.1 Evaluation macro (reused for every Q1 model)
      RMSE = typical error in percentage points
      MAE  = average absolute error
      R2   = share of variation explained
----------------------------------------------*/
%macro evalReg(data=, pred=, model=);
  proc sql;
    create table _m as
    select "&model" as model length=30,
           role,
           count(*)                                   as n,
           sqrt(mean((gba6rtt - &pred)**2))           as RMSE,
           mean(abs(gba6rtt - &pred))                 as MAE,
           1 - sum((gba6rtt - &pred)**2)/css(gba6rtt) as R2
    from &data
    where q1_eval = 1
    group by role;
  quit;

  %if %sysfunc(exist(Q1Results)) %then %do;
    data Q1Results;
      set Q1Results;
      where model ne "&model";
    run;
  %end;

  proc append base=Q1Results data=_m force;
  run;

  title "Q1 Model Comparison";
  proc print data=Q1Results noobs;
    format RMSE MAE 8.2 R2 8.3;
  run;
  title;
%mend;

/*---------------------------------------------
  3.2 Linear regression, fit on TRAIN, TEST held out
----------------------------------------------*/
proc glmselect data=model plots=(CriterionPanel ASEPlot);
  where q1_keep = 1;
  partition rolevar=role(train='TRAIN' test='TEST');
  class &Q1Cat;
  model gba6rtt = &Q1Cat &Q1Quant
        / selection=stepwise(select=sbc) details=summary;
  output out=q1_lm p=pred_lm;
run;

%evalReg(data=q1_lm, pred=pred_lm, model=Linear Regression);


/***************************************************
  STEP 4: Q1 Model 2 - Regression Tree (HPSPLIT)
****************************************************/

/* grow on TRAIN, prune with 10-fold cross-validation */
proc hpsplit data=model seed=42 cvmethod=random(10) assignmissing=similar;
  where q1_keep = 1 and role = 'TRAIN';
  class &Q1Cat;
  model gba6rtt = &Q1Cat &Q1Quant;
  grow variance;
  prune costcomplexity;
  code file='q1_tree_score.sas';
run;

/* score TRAIN + TEST with the final tree */
data q1_tree;
  set model;
  where q1_keep = 1;
  %include 'q1_tree_score.sas';
run;

%evalReg(data=q1_tree, pred=P_GBA6RTT, model=Regression Tree);


/***************************************************
  STEP 5: Q1 Model 3 - Random Forest (HPFOREST)
****************************************************/

data q1_train;
  set model;
  where q1_keep = 1 and role = 'TRAIN';
run;

%let rfFile = %sysfunc(getoption(work))/q1_forest.bin;

proc hpforest data=q1_train
              maxtrees=200
              vars_to_try=10
              leafsize=5
              seed=42;
  target gba6rtt / level=interval;
  input &Q1Cat   / level=nominal;
  input &Q1Quant / level=interval;
  save file="&rfFile";
run;

data q1_all;
  set model;
  where q1_keep = 1;
run;

proc hp4score data=q1_all;
  id unitid role q1_eval gba6rtt;
  score file="&rfFile" out=q1_rf;
run;

%evalReg(data=q1_rf, pred=P_GBA6RTT, model=Random Forest);


/***************************************************
  STEP 6: Q2 Model 1 - Logistic Regression
  Target: public (1 = Public, 0 = Private)
****************************************************/

/*---------------------------------------------
  6.1 Evaluation macro for classification
      AUC         = ranking ability
      Misclass    = error rate at 0.5 cutoff
      Sensitivity = % of public schools caught
      Specificity = % of private schools correctly identified
----------------------------------------------*/
%macro evalClass(data=, pred=, model=);
  proc sort data=&data(where=(q2_eval = 1 and &pred ne .)) out=_s;
    by role;
  run;

  proc rank data=_s out=_r ties=mean;
    by role;
    var &pred;
    ranks _rk;
  run;

  proc sql;
    create table _m as
    select "&model" as model length=30,
           role,
           count(*) as n,
           (sum(_rk*(public=1)) - sum(public=1)*(sum(public=1)+1)/2)
             / (sum(public=1)*sum(public=0))              as AUC,
           mean((&pred >= 0.5) ne public)                 as Misclass,
           sum((&pred >= 0.5)*(public=1)) / sum(public=1) as Sensitivity,
           sum((&pred <  0.5)*(public=0)) / sum(public=0) as Specificity
    from _r
    group by role;
  quit;

  %if %sysfunc(exist(Q2Results)) %then %do;
    data Q2Results;
      set Q2Results;
      where model ne "&model";
    run;
  %end;

  proc append base=Q2Results data=_m force;
  run;

  title "Q2 Model Comparison";
  proc print data=Q2Results noobs;
    format AUC Misclass Sensitivity Specificity 8.3;
  run;
  title;
%mend;

/*---------------------------------------------
  6.2 Leakage demonstration:
      the same model WITH finance ratios gets AUC ~0.99
      using only F1TUFEPC, F1PGGCPC, F1INSUFT.
      Uncomment to reproduce.
----------------------------------------------*/
/*
proc hplogistic data=model;
  partition rolevar=role(train='TRAIN' test='TEST');
  class &Q2Cat;
  model public(event='1') = &Q2Cat &Q2Quant &finVars;
  selection method=stepwise(select=sbc choose=sbc);
run;
*/

/*---------------------------------------------
  6.3 Stepwise logistic regression (finance vars removed)
----------------------------------------------*/
proc hplogistic data=model;
  partition rolevar=role(train='TRAIN' test='TEST');
  class &Q2Cat;
  model public(event='1') = &Q2Cat &Q2Quant;
  selection method=stepwise(select=sbc choose=sbc);
  output out=q2_lr copyvars=(unitid role public q2_eval) pred=p_lr;
run;

%evalClass(data=q2_lr, pred=p_lr, model=Logistic Regression);


/***************************************************
  STEP 7: Q2 Model 2 - Classification Tree (HPSPLIT)
****************************************************/

/* grow on TRAIN, prune with 10-fold cross-validation */
proc hpsplit data=model seed=42 cvmethod=random(10) assignmissing=similar;
  where role = 'TRAIN';
  class public &Q2Cat;
  model public = &Q2Cat &Q2Quant;
  grow entropy;
  prune costcomplexity;
  code file='q2_tree_score.sas';
run;

/* score TRAIN + TEST; P_public1 = predicted probability of Public */
data q2_tree;
  set model;
  %include 'q2_tree_score.sas';
run;

%evalClass(data=q2_tree, pred=P_public1, model=Classification Tree);


/***************************************************
  STEP 7b: Leakage check - purity of "public-sounding" variables
  (F1SYSTYP 85% public, LANDGRNT 96% public n=79, HBCU 52% -> all kept)
****************************************************/
proc freq data=model;
  tables F1SYSTYP*public LANDGRNT*public HBCU*public
         / nocol nopercent;
run;


/***************************************************
  STEP 8: Q2 Model 3 - Random Forest (HPFOREST)
****************************************************/

data q2_train;
  set model;
  where role = 'TRAIN';
run;

%let rf2File = %sysfunc(getoption(work))/q2_forest.bin;

proc hpforest data=q2_train
              maxtrees=200
              vars_to_try=10
              leafsize=5
              seed=42;
  target public    / level=binary;
  input &Q2Cat   / level=nominal;
  input &Q2Quant / level=interval;
  save file="&rf2File";
run;

proc hp4score data=model;
  id unitid role q2_eval public;
  score file="&rf2File" out=q2_rf;
run;

%evalClass(data=q2_rf, pred=P_public1, model=Random Forest);


/***************************************************
  STEP 8b: Sanity check - forest with only the top 4 variables
  (test AUC 0.982 -> high accuracy comes from these 4)
****************************************************/
%let rf2SmallFile = %sysfunc(getoption(work))/q2_forest_small.bin;

proc hpforest data=q2_train
              maxtrees=200
              vars_to_try=2
              leafsize=5
              seed=42;
  target public           / level=binary;
  input F1SYSTYP INSTSIZE / level=nominal;
  input UAGRNTA ENRLT     / level=interval;
  save file="&rf2SmallFile";
run;

proc hp4score data=model;
  id unitid role q2_eval public;
  score file="&rf2SmallFile" out=q2_rf_small;
run;

%evalClass(data=q2_rf_small, pred=P_public1, model=RF - Top 4 Only);


/***************************************************
  STEP 8c: Single-variable leakage check on the top 4
  (c = single-variable AUC: 0.82, 0.80, 0.83, 0.84 -> no leakage)
****************************************************/
ods select Association;

proc logistic data=model;
  where role = 'TRAIN';
  class F1SYSTYP;
  model public(event='1') = F1SYSTYP;
  title "F1SYSTYP alone";
run;

proc logistic data=model;
  where role = 'TRAIN';
  class INSTSIZE;
  model public(event='1') = INSTSIZE;
  title "INSTSIZE alone";
run;

proc logistic data=model;
  where role = 'TRAIN';
  model public(event='1') = ENRLT;
  title "ENRLT alone";
run;

proc logistic data=model;
  where role = 'TRAIN';
  model public(event='1') = UAGRNTA;
  title "UAGRNTA alone";
run;

ods select all;
title;

proc means data=model n p5 p25 median p75 p95 maxdec=0;
  class public;
  var UAGRNTA ENRLT;
run;


/***************************************************
  STEP 8d: Sensitivity check - Q2 logistic WITHOUT aid variables
  (test AUC 0.968 vs 0.964 with aid -> results don't depend on aid)
****************************************************/
%let Q2QuantNoAid = %dropVars(&Q2Quant, UAGRNTA UAGRNTP ANYAIDP);

proc hplogistic data=model;
  partition rolevar=role(train='TRAIN' test='TEST');
  class &Q2Cat;
  model public(event='1') = &Q2Cat &Q2QuantNoAid;
  selection method=stepwise(select=sbc choose=sbc);
  output out=q2_lr_noaid copyvars=(unitid role public q2_eval) pred=p_noaid;
run;

%evalClass(data=q2_lr_noaid, pred=p_noaid, model=Logistic - No Aid);