%% ======================================================================
%%  blackfly_rules.lp
%%  Answer Set Programming rule base for Simulium (blackfly) breeding-site
%%  suitability, river-network dispersal, village exposure, explanations
%%  and entomological data-quality checks.
%%
%%  Solver: clingo 5.x      Run:  clingo blackfly_rules.lp facts.lp
%%
%%  All thresholds below are PLACEHOLDERS. Calibrate them against the
%%  literature and local entomological data before using results.
%% ======================================================================

%% ---------------------------------------------------------------------
%% 0. PARAMETERS (override on the command line, e.g. -c maxd=6)
%% ---------------------------------------------------------------------
#const maxd   = 4.   % max dispersal distance, in river segments
#const highd  = 1.   % villages within this many segments of a source = high risk
#const trace  = 1.   % 1 = keep source-tracking for explanations (heavier grounding)

%% ---------------------------------------------------------------------
%% 1. INPUT SCHEMA (supplied by facts.lp)
%% ---------------------------------------------------------------------
%%  segment(S).                     river segment id
%%  flows_to(S,T).                  S drains into T
%%  slope_class(S, low|medium|high).
%%  discharge(S, Season, low|medium|high).   Season in {wet, dry}
%%  substrate(S, rocky|vegetation|sandy|mud).
%%  dam_spillway(S).                segment directly below a dam/weir
%%  polluted(S).                    optional: known unsuitable water quality
%%  zone(S, savanna|forest).        ecological zone of the segment
%%  village(V).   pop(V,P).         settlement and population
%%  near(V,S).                      village V lies within biting range of segment S
%%  catch(V, Season, N).            fly catch at a site in village V (N flies)
%%  record(V, Cytospecies).         cytospecies identified at V
%%  habitat(Cytospecies, Zone).     known zone preference of a cytospecies
%%  larvae_observed(S,Season).      larvae found by field prospection
%%  observed_absent(S,Season).      prospection found no larvae
%%  no_dry_breeding.                regional assumption (optional)
%%  season(wet). season(dry).

season(wet). season(dry).

#defined polluted/1.   #defined dam_spillway/1.  #defined treated/1.
#defined catch/3.      #defined record/2.        #defined habitat/2.
#defined pop/2.        #defined zone/2.
#defined larvae_observed/2. #defined observed_absent/2. #defined no_dry_breeding/0.

%% ---------------------------------------------------------------------
%% 2. LARVAL BREEDING SUITABILITY
%% ---------------------------------------------------------------------
%% Fast, well-oxygenated flow
fast_flow(S,Se) :- slope_class(S,high),   discharge(S,Se,D), D != low.
fast_flow(S,Se) :- slope_class(S,medium), discharge(S,Se,high).
fast_flow(S,Se) :- dam_spillway(S),       discharge(S,Se,D), D != low.
%% A field-recorded rocky bed means rapids, even where elevation data show a gentle slope
fast_flow(S,Se) :- substrate(S,rocky),     discharge(S,Se,D), D != low.

%% Attachment substrate for larvae
good_substrate(S) :- substrate(S,rocky).
good_substrate(S) :- substrate(S,vegetation).
good_substrate(S) :- dam_spillway(S).          % concrete spillways also serve
%% Unknown substrate: assume suitable unless a field record says otherwise
known_substrate(S) :- substrate(S,_).
good_substrate(S)  :- segment(S), not known_substrate(S).

%% Candidate breeding holds by default unless an exception is known
cand_breeding(S,Se) :- fast_flow(S,Se), good_substrate(S), not polluted(S).

%% Seasonal and observational exceptions
%%   no_dry_breeding.          regional fact: rivers break into pools in the dry season
%%   larvae_observed(S,Se).    field survey found larvae (overrides the prediction)
%%   observed_absent(S,Se).    field survey found none (overrides the prediction)
breeding(S,wet) :- cand_breeding(S,wet), not observed_absent(S,wet).
breeding(S,dry) :- cand_breeding(S,dry), not observed_absent(S,dry).
breeding(S,Se)  :- larvae_observed(S,Se).

perennial(S) :- breeding(S,wet), breeding(S,dry).
seasonal(S)  :- breeding(S,wet), not breeding(S,dry).
dry_only(S)  :- breeding(S,dry), not breeding(S,wet).

%% Active larval sources (treated/1 comes from the larviciding module)
source(S,Se) :- breeding(S,Se), not treated(S).

%% Cytospecies-specific suitability (forest vs savanna forms)
suitable_for(S,Z) :- breeding(S,_), zone(S,Z).

%% ---------------------------------------------------------------------
%% 3. DISPERSAL ALONG THE RIVER NETWORK
%% ---------------------------------------------------------------------
%% Adult flies move both up- and downstream along river corridors
adj(S,T) :- flows_to(S,T).
adj(T,S) :- flows_to(S,T).

%% Shortest network distance from any active source, per season
reach(S,Se,0)   :- source(S,Se).
reach(T,Se,D+1) :- reach(S,Se,D), adj(S,T), D < maxd.
dist(S,Se,M)    :- reach(S,Se,_), M = #min{ D : reach(S,Se,D) }.

%% Source tracking (for explanations only)
from(B,B,Se,0)   :- trace = 1, source(B,Se).
from(B,T,Se,D+1) :- trace = 1, from(B,S,Se,D), adj(S,T), D < maxd.

%% ---------------------------------------------------------------------
%% 4. VILLAGE EXPOSURE AND RISK
%% ---------------------------------------------------------------------
exposed(V,Se)  :- village(V), near(V,S), dist(S,Se,_).
vdist(V,Se,M)  :- exposed(V,Se), M = #min{ D,S : near(V,S), dist(S,Se,D) }.

risk(V,Se,high)     :- vdist(V,Se,M), M <= highd.
risk(V,Se,moderate) :- vdist(V,Se,M), M > highd.
risk(V,Se,low)      :- village(V), season(Se), not exposed(V,Se).

%% Annual classification
annual_risk(V,high)     :- risk(V,dry,high).                    % year-round transmission
annual_risk(V,seasonal) :- risk(V,wet,high), not risk(V,dry,high).
annual_risk(V,moderate) :- village(V), not annual_risk(V,high),
                           not annual_risk(V,seasonal), exposed(V,_).
annual_risk(V,low)      :- village(V), not exposed(V,wet), not exposed(V,dry).

%% ---------------------------------------------------------------------
%% 5. EXPLANATIONS: which breeding source makes a village exposed
%% ---------------------------------------------------------------------
because(V,Se,B,D) :- trace = 1, vdist(V,Se,D), near(V,S), from(B,S,Se,D).

%% ---------------------------------------------------------------------
%% 6. ENTOMOLOGICAL DATA-QUALITY / COMPATIBILITY CHECKS
%% ---------------------------------------------------------------------
%% Flies caught where no active source is within dispersal range
flag(catch_without_source, V, Se) :- catch(V,Se,N), N > 0, not exposed(V,Se).

%% Zero catch in a predicted high-risk village: check effort, timing, method
flag(zero_catch_high_risk, V, Se)  :- catch(V,Se,0), risk(V,Se,high).

%% Cytospecies recorded outside its known ecological zone
near_zone(V,Z) :- near(V,S), zone(S,Z).
flag(cytospecies_zone_mismatch, V, Sp) :- record(V,Sp), habitat(Sp,Z), not near_zone(V,Z).

%% Incomplete segment attributes
has_slope(S)           :- slope_class(S,_).
has_discharge(S,Se)    :- discharge(S,Se,_).
flag(missing_slope, S, none)  :- segment(S), not has_slope(S).
flag(missing_discharge, S, Se):- segment(S), season(Se), not has_discharge(S,Se).

%% Village not linked to any river segment
linked(V) :- near(V,_).
flag(village_unlinked, V, none) :- village(V), not linked(V).

%% ---------------------------------------------------------------------
%% 7. OUTPUT
%% ---------------------------------------------------------------------
#show perennial/1.
#show seasonal/1.
#show dry_only/1.
#show suitable_for/2.
#show risk/3.
#show annual_risk/2.
#show because/4.
#show flag/3.
#show treated/1.
