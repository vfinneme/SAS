/* Adapted from sql_casestudy.sas (vfinneme/SAS)
   Original reads TSA claims data via `proc import` of a CSV at an absolute
   path (/home/u63852457/ECRB94/...) into libname sq pointing at
   /home/u63852457/TSA, then joins sq.Claims_Cleaned against
   sq.enplanement2017 and sq.boarding2013_2016 -- three tables that are
   never built in the script itself (they come from an earlier step not
   included in the repo). For this bundle we build small mock tables with
   the same shape/columns the original SQL expects (in place of the
   proc import + external libname), then run the author's cleaning,
   summarizing, joining, and PROC FREQ / PROC MEANS logic unmodified. */

options validvarname=v7;

/* Mock stand-in for sq.claimsraw (would come from proc import of the raw
   TSA CSV in the original). Columns/types match what the downstream
   proc sql selects. */
data claimsraw;
	length Claim_Number $10 Airport_Code $4 Airport_Name $40 Claim_Type $30
	       Claim_Site $30 Disposition $60 StateName $20 State $2 County $20 City $20;
	format Incident_Date Date_Received date9.;
	informat Incident_Date Date_Received date9.;
	/* every token below is single-word (underscores stand in for spaces in
	   multi-word values), so plain list input works without ampersand-format */
	input Claim_Number $ Incident_Date :date9. Date_Received :date9. Airport_Code $
	      Airport_Name $ Claim_Type $ Claim_Site $ Close_Amount
	      Disposition $ StateName $ State $ County $ City $;
	Airport_Name = tranwrd(Airport_Name,'_',' ');
	Claim_Type = tranwrd(Claim_Type,'_',' ');
	Claim_Site = tranwrd(Claim_Site,'_',' ');
	Disposition = tranwrd(Disposition,'_',' ');
	StateName = tranwrd(StateName,'_',' ');
	County = tranwrd(County,'_',' ');
	City = tranwrd(City,'_',' ');
	if Airport_Code = '.' then Airport_Code = '';
	if Claim_Type = '.' then Claim_Type = '';
	datalines;
CLM0001 15JAN2014 20JAN2014 HNL Honolulu_International Passenger_Property_Loss Checkpoint 125.50 Approved:Full Hawaii HI Honolulu Honolulu
CLM0002 03MAR2015 10MAR2015 HNL Honolulu_International Property_Damage/Bag Checked_Baggage 340.00 Approved:Full Hawaii HI Honolulu Honolulu
CLM0003 22JUL2013 25JUL2013 OGG Kahului_Airport Passenger_Property_Loss/Claim Checkpoint 89.99 Denied Hawaii HI Maui Kahului
CLM0004 09SEP2016 15SEP2016 OGG Kahului_Airport Property_Damage Checked_Baggage 512.30 Approved:Contractor_Claim Hawaii HI Maui Kahului
CLM0005 30NOV2017 05DEC2017 KOA Kona_International Passenger_Property_Loss Checkpoint 220.00 Approved:Full Hawaii HI Kailua-Kona Kailua-Kona
CLM0006 11FEB2013 14FEB2013 LIH Lihue_Airport . Checkpoint 75.00 Canceled Hawaii HI Lihue Lihue
CLM0007 19JUN2014 22JUN2014 LAX Los_Angeles_International Passenger_Property_Loss/Claim Checked_Baggage 640.75 Approved:Full California CA Los_Angeles Los_Angeles
CLM0008 05DEC2015 09DEC2015 LAX Los_Angeles_International Property_Damage Checkpoint 158.20 Approved:Full California CA Los_Angeles Los_Angeles
CLM0009 27APR2017 30APR2017 SFO San_Francisco_International Passenger_Property_Loss Checked_Baggage 410.00 Denied California CA San_Francisco San_Francisco
CLM0010 14AUG2016 18AUG2016 SFO San_Francisco_International Property_Damage/Bag Checkpoint 99.50 Approved:Full California CA San_Francisco San_Francisco
CLM0011 02OCT2013 06OCT2013 . Unknown_Airport . Checkpoint 45.00 Unknown Unknown ZZ Unknown Unknown
CLM0012 18MAY2018 22MAY2018 HNL Honolulu_International Passenger_Property_Loss Checked_Baggage 275.00 Approved:Full Hawaii HI Honolulu Honolulu
;
run;

/* Mock stand-in for sq.enplanement2017: LocID/Year/Enplanement */
data enplanement2017;
	length LocID $4;
	input LocID $ Year Enplanement;
	datalines;
HNL 2017 5450000
OGG 2017 3120000
KOA 2017 1980000
LIH 2017 1450000
LAX 2017 42100000
SFO 2017 26900000
;
run;

/* Mock stand-in for sq.boarding2013_2016: LocID/Year/Boarding */
data boarding2013_2016;
	length LocID $4;
	input LocID $ Year Boarding;
	datalines;
HNL 2013 5100000
HNL 2014 5200000
HNL 2015 5300000
HNL 2016 5400000
OGG 2013 2900000
OGG 2014 2950000
OGG 2015 3000000
OGG 2016 3080000
KOA 2013 1800000
KOA 2014 1850000
KOA 2015 1900000
KOA 2016 1950000
LIH 2013 1300000
LIH 2014 1350000
LIH 2015 1400000
LIH 2016 1420000
LAX 2013 39800000
LAX 2014 40500000
LAX 2015 41200000
LAX 2016 41800000
SFO 2013 24700000
SFO 2014 25300000
SFO 2015 25900000
SFO 2016 26500000
;
run;

%let StartYear = 2013;
%let EndYear = 2017;

/* Clean-up invalid data -- author's logic unmodified, source changed from
   sq.claimsraw (external libname) to the mock `claimsraw` above, and
   destination changed from sq.Claims_Cleaned to WORK.Claims_Cleaned */
proc sql;
create table Claims_Cleaned as
select distinct Claim_Number, Incident_Date,
	case
		when Incident_Date<Date_Received then Date_Received
		else intnx('year',Date_Received,1,'same')
	end as Date_Received label="Date Received",
	case
		when Airport_Code is null then "Unknown"
		else upcase(Airport_Code)
	end as Airport_Code label= "Airport Code",
	propcase(Airport_Name) as Airport_Name,
	case
		when Claim_Type is null then "Unknown"
		else scan(Claim_Type,1,'/')
	end as Claim_Type label = "Claim Type",
	case
		when Claim_Site is null then "Unknown"
		else Claim_Site
	end as Claim_Site label = "Claim Site",
	Close_Amount format=dollar10.2 label = "Close Amount",
	case
		when Disposition is null then "Unknown"
		when scan(Disposition,2,': ')= "Contractor" then "Closed:Contractor Claim"
		when scan(Disposition,2,': ')= "Canceled" then "Closed:Canceled"
		else Disposition
	end as Disposition,
	propcase(StateName) as StateName label = "State Name",
	upcase(State) as State,
	propcase(County) as County, propcase(City) as City
	from claimsraw
	where year(Incident_Date) between &StartYear and &EndYear
	order by Airport_Code, Incident_Date;
quit;

/* sort and group data */
proc sql;
create view claims_summary as
select distinct Airport_Code, Airport_Name, City, State,
	year(Incident_Date) as Year, count(*) as TotalClaims
	from Claims_Cleaned
	group by Airport_Code, Year
	order by Airport_Code, Year;
quit;

/* combine with passenger boarding data */
proc sql;
create table ClaimsbyAirport as
select c.Airport_Code, c.Airport_Name, c.City, c.State,
	c.Year, b.Enplanement, c.TotalClaims,
	c.TotalClaims/b.Enplanement as PctClaims format=percent3.2
	from claims_summary as c inner join
		(select LocID, input(Year,4.) as Year, Enplanement
			from enplanement2017
			outer union corr
		select LocID, Year, Boarding as Enplanement
			from boarding2013_2016) as b
	on c.Airport_Code = b.LocID and c.Year = b.Year
	;
quit;

/* Original wrote a PDF report via ODS PDF to an absolute path; this bundle
   prints the same tables/analyses to the listing instead so the run is
   self-contained and reviewable in the captured log/output. */

/* How many claims per year of Incident_Date in the Overall Data*/
title "Claims Per Year";
proc freq data=Claims_Cleaned;
	tables Incident_Date;
	format Incident_Date year4.;
run;

%let state=HI;

title "Claims in &state";
title2 "Claims Frequency";
proc freq data=Claims_Cleaned order=freq;
	where State=upcase("&State");
	tables Claim_Type Claim_Site Disposition / nocum nopercent;
run;

title2 "Cost Analysis";
proc means data=Claims_Cleaned mean min max sum maxdec=0;
	where State=upcase("&State");
	var Close_Amount;
run;

title;
title2;

proc print data=ClaimsbyAirport label;
	title "Claims by Airport vs. Enplanement/Boarding";
run;

title;
