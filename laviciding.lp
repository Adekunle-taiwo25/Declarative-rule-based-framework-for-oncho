%% ======================================================================
%%  opt_larviciding.lp  (use together with blackfly_rules.lp + facts)
%%  Choose up to k breeding segments to treat (ground larviciding,
%%  slash-and-clear) so that the population left at high dry-season risk
%%  is as small as possible. Dispersal is recomputed after treatment.
%%
%%  Run: clingo blackfly_rules.lp facts.lp opt_larviciding.lp -c k=2 -c trace=0
%% ======================================================================
#const k = 2.

#defined accessible/1.
%% Only treat segments that breed at some point; if accessible/1 facts are
%% given, restrict to accessible segments.
has_access_data :- accessible(_).
candidate(S) :- breeding(S,_), accessible(S).
candidate(S) :- breeding(S,_), not has_access_data.

{ treated(S) : candidate(S) } k.

%% Priority 1: people at high risk in the dry season (year-round transmission)
#minimize { P@3,V : risk(V,dry,high), pop(V,P) }.
%% Priority 2: people at high risk in the wet season
#minimize { P@2,V : risk(V,wet,high), pop(V,P) }.
%% Priority 3: people at moderate risk in any season
#minimize { P@1,V,Se : risk(V,Se,moderate), pop(V,P) }.

%% Priority 0: among equally good plans, treat as few segments as possible
#minimize { 1@0,S : treated(S) }.
