function SmartParkingSim(mode)
% SMARTPARKINGSIM  Smart parking control system (reservation + dynamic allocation
%                  + dynamic pricing + Dijkstra routing) - discrete-event simulation
%
%   SmartParkingSim              live animated monitor (default)
%   SmartParkingSim('compare')   run 4 strategies on the SAME scenario, plot + table
%   SmartParkingSim('simulink')  build + run the Simulink model (needs Simulink)
%   SmartParkingSim('test')      headless run, prints KPI table (no graphics)
%
% No toolboxes required. MATLAB R2016b or newer recommended.

if nargin < 1, mode = 'gui'; end
switch lower(mode)
    case 'gui',      launchGUI();
    case 'compare',  runComparison(defaultConfig());
    case 'simulink', build_parking_simulink();
    case 'test'
        [R, names] = runAll(defaultConfig(), []);
        printTable(R, names);
    otherwise
        error('Mode must be: gui | compare | simulink | test');
end
end

%% =====================================================================
%%  CONFIGURATION
%% =====================================================================
function cfg = defaultConfig()
cfg.seed        = 7;          % change it to get a different traffic scenario
cfg.tStart      = 6*60;       % simulation start  (minutes, 06:00)
cfg.tEnd        = 24*60;      % simulation end    (24:00)
cfg.dt          = 0.1;        % time step (min)
cfg.speed       = 14;         % car speed (map units / min) - visual scale
cfg.algo        = 3;          % 1 First Available | 2 Nearest | 3 Smart Weighted
cfg.dynPricing  = true;       % dynamic pricing on/off
cfg.basePrice   = 20;         % base price per hour
cfg.currency    = '$';
cfg.resShare    = 0.25;       % share of customers who reserve in advance
cfg.grace       = 10;         % grace period for late reserved cars (min)
cfg.buffer      = 12;         % safety gap between two bookings of one slot (min)
cfg.elasticity  = 0.8;        % price sensitivity of walk-in drivers
cfg.demandScale = 1.8;        % global demand multiplier
end

function C = palette()
C.bg   = [0.03 0.05 0.08];  C.bg2  = [0.05 0.075 0.10];
C.panel= [0.08 0.11 0.15];  C.asph = [0.09 0.11 0.14];
C.lane = [0.16 0.19 0.24];  C.dim  = [0.48 0.56 0.65];
C.txt  = [0.88 0.93 0.97];  C.cyan = [0.00 0.85 0.88];
C.amber= [1.00 0.74 0.12];  C.red  = [0.97 0.27 0.32];
C.green= [0.25 0.92 0.52];
% vehicle / slot type colours: Small, Normal, Large, EV, Special
C.vt = [0.45 0.85 1.00; 0.86 0.89 0.93; 1.00 0.62 0.22; 0.30 1.00 0.55; 0.72 0.52 1.00];
% slot face colours: free, reserved, assigned (car on its way), occupied
C.slotFace = [0.04 0.13 0.16; 0.30 0.22 0.03; 0.00 0.30 0.40; 0.28 0.06 0.09];
end

%% =====================================================================
%%  MAP  (nodes, lanes, slots)
%% =====================================================================
function M = buildMap()
X1 = [0 4 10 14 18 22 26 30 34 38 42 46 50 56 60];   % lane 1 (entry -> exit)
X2 = [4 10 14 18 22 26 30 34 38 42 46 50 56];        % lane 2
y1 = 10;  y2 = 26;
n1 = numel(X1);  n2 = numel(X2);
M.xy = [X1(:), y1*ones(n1,1); X2(:), y2*ones(n2,1)];
E = zeros(0,2);
for k = 1:n1-1, E(end+1,:) = [k, k+1]; end %#ok<AGROW>
for k = 1:n2-1, E(end+1,:) = [n1+k, n1+k+1]; end %#ok<AGROW>
for x = [4 30 56]
    E(end+1,:) = [find(X1==x), n1+find(X2==x)]; %#ok<AGROW>
end
M.E = E;
M.w = sqrt(sum((M.xy(E(:,1),:) - M.xy(E(:,2),:)).^2, 2));
M.entry = 1;  M.exit = n1;
M.candBlock = find(E(:,1) ~= 1 & E(:,2) ~= n1);      % edges that may be blocked

% slot types: 1 Small, 2 Normal, 3 Large, 4 EV charger, 5 Special
typ = [3 3 3 2 2  2 2 2 3 3;      % zone A (y=30)
       4 4 4 2 2  2 2 4 4 4;      % zone B (y=22)
       1 1 1 2 2  2 2 1 1 1;      % zone C (y=14)
       5 5 2 2 2  2 2 2 3 3];     % zone D (y=6)
rowY = [30 22 14 6];  rowLane = [2 2 1 1];
xs = [10 14 18 22 26 34 38 42 46 50];
letters = 'ABCD';
k = 0;
for r = 1:4
    for c = 1:10
        k = k + 1;
        M.sXY(k,:)  = [xs(c), rowY(r)];
        M.sType(k,1)= typ(r,c);
        M.sRow(k,1) = r;
        M.sLane(k,1)= rowLane(r);
        if rowLane(r) == 1, acc = find(X1==xs(c)); else acc = n1 + find(X2==xs(c)); end
        M.sAcc(k,1)  = acc;
        M.sStub(k,1) = abs(rowY(r) - M.xy(acc,2));
        M.sLabel{k}  = sprintf('%s%d', letters(r), c);
    end
    M.rowIdx{r} = (r-1)*10 + (1:10);
end
M.vtName = {'Small','Normal','Large','EV','Special'};
% mismatch cost  (rows: vehicle type, cols: slot type)  Inf = not allowed
M.mis = [0   0.4 Inf Inf Inf;
         Inf 0   0.6 Inf Inf;
         Inf Inf 0   Inf Inf;
         Inf 0.8 Inf 0   Inf;
         Inf 0.6 Inf Inf 0  ];
end

%% =====================================================================
%%  SCENARIO  (all randomness lives here -> fair comparison of algorithms)
%% =====================================================================
function setSeed(s)
try
    rng(s, 'twister');
catch
    rand('twister', s); randn('state', s); %#ok<RAND>
end
end

function lam = demandRate(t)          % arrivals / min at minute t
h = t/60;
g = @(mu, sg) exp(-0.5*((h-mu)/sg).^2);
lam = 0.07 + 0.24*g(8.5,1.3) + 0.30*g(18,1.6) + 0.13*g(13,1.8);
end

function scen = makeScenario(cfg)
setSeed(cfg.seed);
lamMax = 0.9*cfg.demandScale;
pt = [0.20 0.65 0.80 0.95 1.00];                   % vehicle mix (cumulative)
c = struct('tArr',{},'tBook',{},'tReal',{},'cancelT',{},'vtype',{}, ...
           'dur',{},'prio',{},'pat',{},'u',{},'reserved',{});
t = cfg.tStart;  n = 0;
while true
    t = t - log(rand())/lamMax;
    if t > cfg.tEnd - 30, break; end
    if rand() > demandRate(t)*cfg.demandScale/lamMax, continue; end
    n = n + 1;
    c(n).tArr  = t;
    c(n).vtype = find(rand() <= pt, 1);
    c(n).dur   = min(max(exp(4.3 + 0.7*randn()), 20), 420);
    c(n).prio  = double(c(n).vtype == 5 || rand() < 0.08);
    c(n).pat   = 6 + 8*rand();
    c(n).u     = rand();
    c(n).reserved = rand() < cfg.resShare;
    c(n).tBook = t;  c(n).tReal = t;  c(n).cancelT = Inf;
    if c(n).reserved
        lead = 30 + 150*rand();
        c(n).tBook = max(t - lead, cfg.tStart);
        q = rand();
        if q < 0.65,     d = -3 + 3*rand();        % on time
        elseif q < 0.88, d = 8*rand();             % a bit late (inside grace)
        else             d = 12 + 12*rand();       % too late (after grace)
        end
        c(n).tReal = t + d;
        if rand() < 0.10                           % cancellation
            c(n).cancelT = c(n).tBook + rand()*(t - c(n).tBook);
            c(n).tReal = Inf;
        end
    end
end
scen.c = c;
tr = [c.tReal];
[~, o] = sort(tr);  o = o(isfinite(tr(o)));
scen.arrOrder = o;
rm = find([c.reserved]);
[~, o2] = sort([c(rm).tBook]);
scen.bookOrder = rm(o2);
end

%% =====================================================================
%%  SIMULATION STATE
%% =====================================================================
function c = newCar()
c.active = false; c.id = 0; c.state = 0;     % 1 queue, 2 to slot, 3 parked, 4 leaving
c.vtype = 2; c.pos = [0 0]; c.head = 0;
c.poly = zeros(0,2); c.cum = 0; c.s = 0; c.nodes = [];
c.slot = 0; c.dur = 60; c.prio = 0; c.pat = 10;
c.tArr = 0; c.tAssign = 0; c.tPark = 0; c.tLeave = 0;
c.res = 0; c.cust = 0; c.calId = 0; c.price = 0; c.dist = 0;
c.stuck = false; c.slotFreed = false;
end

function S = initSim(cfg, M, scen)
S.cfg = cfg;  S.M = M;  S.scen = scen;
N = numel(M.sType);
S.t = cfg.tStart;  S.stepNo = 0;  S.done = false;
S.sSt = zeros(N,1);  S.sCar = zeros(N,1);  S.sBusy = zeros(N,1);
S.sCal = cell(N,1);
for i = 1:N, S.sCal{i} = zeros(0,3); end
S.cars = repmat(newCar(), 1, 120);
nC = numel(scen.c);
S.rs = zeros(nC,1);  S.rSlot = zeros(nC,1);  S.rPrice = zeros(nC,1);
% rs: 0 none, 1 active, 2 failed, 3 cancelled, 4 expired, 5 honoured
S.arrPtr = 1;  S.bookPtr = 1;
S.blocked = false(size(M.E,1), 1);
S = refreshGraph(S);
S.mult = 1.0;  S.multT = 1.0;  S.lastMin = floor(cfg.tStart) - 1;
S.arrTimes = [];  S.revenue = 0;  S.nextId = 1;  S.focus = 0;
S.cnt = struct('arrivals',0,'parked',0,'exited',0,'balk',0,'lostWait',0, ...
    'overflow',0,'resReq',0,'resOk',0,'resFail',0,'resCancel',0, ...
    'resExpire',0,'resHonor',0,'cong',0);
S.st = struct('search',[],'wait',[],'drive',[],'path',[]);
nh = ceil(cfg.tEnd - cfg.tStart) + 3;
S.hist = struct('n',0,'t',zeros(1,nh),'occ',zeros(1,nh),'mult',zeros(1,nh), ...
    'price',zeros(1,nh),'rev',zeros(1,nh),'q',zeros(1,nh));
S.events = {};
end

function S = refreshGraph(S)
M = S.M;  n = size(M.xy,1);
W = inf(n);
for e = 1:size(M.E,1)
    if ~S.blocked(e)
        W(M.E(e,1), M.E(e,2)) = M.w(e);
        W(M.E(e,2), M.E(e,1)) = M.w(e);
    end
end
S.W = W;
[S.dEntry, S.prevEntry] = dijkstra(W, M.entry);
[S.dExit,  S.prevExit ] = dijkstra(W, M.exit);
S.dEntryS = S.dEntry(M.sAcc) + M.sStub;
S.dExitS  = S.dExit(M.sAcc)  + M.sStub;
fin = isfinite(S.dEntryS) & isfinite(S.dExitS);
S.Dmax = max([S.dEntryS(fin); S.dExitS(fin); 1]);
end

%% ---------------------------  Dijkstra  ------------------------------
function [d, prev] = dijkstra(W, src)
n = size(W,1);
d = inf(n,1);  prev = zeros(n,1);  done = false(n,1);
d(src) = 0;
for k = 1:n
    dd = d;  dd(done) = inf;
    [m, u] = min(dd);
    if isinf(m), break; end
    done(u) = true;
    nb = find(isfinite(W(u,:)));
    for v = nb
        if ~done(v) && d(u) + W(u,v) < d(v)
            d(v) = d(u) + W(u,v);  prev(v) = u;
        end
    end
end
end

function p = pathFromPrev(prev, src, dst)
p = dst;
while p(1) ~= src
    q = prev(p(1));
    if q == 0, p = []; return; end
    p = [q, p];
end
end

function cum = makeCum(poly)
cum = [0; cumsum(sqrt(sum(diff(poly,1,1).^2, 2)))];
end

function [p, h] = polyPos(poly, cum, s)
K = size(poly,1);
if s >= cum(end)
    p = poly(end,:);
    if K >= 2
        d = poly(end,:) - poly(end-1,:);  h = atan2(d(2), d(1));
    else
        h = 0;
    end
    return;
end
k = find(cum > s, 1) - 1;
if k < 1, k = 1; end
seg = poly(k+1,:) - poly(k,:);
L = cum(k+1) - cum(k);
p = poly(k,:) + ((s - cum(k))/L)*seg;
h = atan2(seg(2), seg(1));
end

%% =====================================================================
%%  HELPERS
%% =====================================================================
function s = clockStr(t)
s = sprintf('%02d:%02d', floor(t/60), floor(mod(t,60)));
end

function S = pushEvent(S, msg)
S.events{end+1} = sprintf('%s  %s', clockStr(S.t), msg);
if numel(S.events) > 7, S.events(1) = []; end
end

function m = curMult(S)
if S.cfg.dynPricing, m = S.mult; else m = 1; end
end

function ok = calFree(cal, a, b, buf)
ok = true;
for r = 1:size(cal,1)
    if ~(b + buf <= cal(r,1) || a >= cal(r,2) + buf)
        ok = false; return;
    end
end
end

function S = calRemove(S, slot, id)
cal = S.sCal{slot};
cal(cal(:,3) == id, :) = [];
S.sCal{slot} = cal;
end

function m = safeMean(v)
if isempty(v), m = 0; else m = mean(v); end
end

function ok = entryClear(S)
ok = true;  e = S.M.xy(S.M.entry,:);
mv = find([S.cars.active] & ([S.cars.state]==2 | [S.cars.state]==4));
for ci = mv
    if norm(S.cars(ci).pos - e) < 3.2, ok = false; return; end
end
end

%% =====================================================================
%%  DYNAMIC PRICING
%% =====================================================================
function S = updatePricing(S)
N = numel(S.M.sType);
occ = min(max(nnz(S.sSt ~= 0)/N, 0), 1);
% tier table  (0-30% low | 30-60% base | 60-85% rising | 85-100% maximum)
tier = interp1([0 0.30 0.60 0.85 1.0], [0.85 1.0 1.0 1.5 1.8], occ);
h = mod(S.t/60, 24);
peak = 0.10*((h >= 8 && h < 10) || (h >= 17 && h < 19.5));
S.arrTimes = S.arrTimes(S.arrTimes > S.t - 20);
rate = numel(S.arrTimes)/20;                          % arrivals per minute
dem  = 0.15*min(max(rate/0.30 - 1, 0), 1);
S.multT = min(max(tier + peak + dem, 0.8), 2.2);
S.mult  = S.mult + 0.35*(S.multT - S.mult);           % smooth tariff changes
end

function S = sampleHist(S)
h = S.hist;  n = h.n + 1;
if n > numel(h.t), return; end
N = numel(S.M.sType);
h.n = n;  h.t(n) = S.t;
h.occ(n)   = 100*nnz(S.sSt ~= 0)/N;
h.mult(n)  = curMult(S);
h.price(n) = S.cfg.basePrice*curMult(S);
h.rev(n)   = S.revenue;
h.q(n)     = nnz([S.cars.active] & [S.cars.state]==1);
S.hist = h;
end

%% =====================================================================
%%  SLOT ALLOCATION   (1 First Available | 2 Nearest | 3 Smart Weighted)
%% =====================================================================
function slot = allocateSlot(S, vt, dur, prio, tNow, forFuture)
M = S.M;  cfg = S.cfg;  N = numel(M.sType);
cand = zeros(1,0);
for i = 1:N
    if ~forFuture && S.sSt(i) ~= 0, continue; end
    if isinf(M.mis(vt, M.sType(i))), continue; end              % not allowed
    if ~isfinite(S.dEntryS(i)) || ~isfinite(S.dExitS(i)), continue; end  % unreachable
    if forFuture
        a = tNow;  b = tNow + dur;
    else
        a = tNow;  b = tNow + dur + S.dEntryS(i)/cfg.speed;
    end
    if ~calFree(S.sCal{i}, a, b, cfg.buffer), continue; end     % booking conflict
    cand(end+1) = i; %#ok<AGROW>
end
if isempty(cand), slot = 0; return; end

switch cfg.algo
    case 1                                        % First Available
        slot = cand(1);
    case 2                                        % Nearest Slot (to entrance)
        [~, k] = min(S.dEntryS(cand));
        slot = cand(k);
    otherwise                                     % Smart Weighted Allocation
        rowOcc = zeros(1,4);
        for r = 1:4, rowOcc(r) = nnz(S.sSt(M.rowIdx{r}) ~= 0)/10; end
        lt = [0 0];
        mvc = find([S.cars.active] & ([S.cars.state]==2 | [S.cars.state]==4));
        for ci = mvc
            ln = 1 + double(S.cars(ci).pos(2) > 18);  lt(ln) = lt(ln) + 1;
        end
        nearW = 1.1*exp(-dur/90) + 0.25;          % short stay -> stay close
        if prio > 0, nearW = nearW*1.6; end       % priority car -> even closer
        best = Inf;  slot = cand(1);
        for i = cand
            dIn  = S.dEntryS(i)/S.Dmax;
            dOut = S.dExitS(i)/S.Dmax;
            mis  = M.mis(vt, M.sType(i));         % waste of scarce slot types
            sc = nearW*dIn + 0.45*nearW*dOut + 1.6*mis ...
               + 0.5*rowOcc(M.sRow(i)) + 0.10*lt(M.sLane(i));
            cal = S.sCal{i};
            nx  = min([cal(cal(:,1) > tNow, 1); Inf]);
            gap = nx - (tNow + dur);              % fragmentation of next booking
            if gap < 45, sc = sc + 0.35*(1 - max(gap,0)/45); end
            if sc < best, best = sc; slot = i; end
        end
end
end

%% =====================================================================
%%  ONE SIMULATION STEP
%% =====================================================================
function S = stepSim(S)
if S.done, return; end
cfg = S.cfg;
S.t = S.t + cfg.dt;
S.stepNo = S.stepNo + 1;
mNow = floor(S.t);
if mNow > S.lastMin
    S.lastMin = mNow;
    S = updatePricing(S);
    S = sampleHist(S);
end
S = processBookings(S);
S = processReservations(S);
S = processArrivals(S);
S = processQueue(S);
S = processDepartures(S);
S = moveCars(S);
parked = (S.sSt == 2);
S.sBusy(parked) = S.sBusy(parked) + cfg.dt;
if S.t >= cfg.tEnd, S = finalizeSim(S); end
end

function S = finalizeSim(S)
M = S.M;
for ci = find([S.cars.active] & [S.cars.state]==3)
    c = S.cars(ci);
    chg = 1 + 0.25*(c.vtype == 4 && M.sType(c.slot) == 4);
    S.revenue = S.revenue + c.price*(S.t - c.tPark)/60*chg;
end
S.done = true;
end

%% ----------------------------  reservations  -------------------------
function S = processBookings(S)
cu = S.scen.c;
while S.bookPtr <= numel(S.scen.bookOrder)
    k = S.scen.bookOrder(S.bookPtr);
    if cu(k).tBook > S.t, break; end
    S.bookPtr = S.bookPtr + 1;
    S.cnt.resReq = S.cnt.resReq + 1;
    slot = allocateSlot(S, cu(k).vtype, cu(k).dur, cu(k).prio, cu(k).tArr, true);
    if slot == 0
        S.rs(k) = 2;  S.cnt.resFail = S.cnt.resFail + 1;
        S = pushEvent(S, sprintf('Reservation REJECTED (%s) - no free slot at %s', ...
            S.M.vtName{cu(k).vtype}, clockStr(cu(k).tArr)));
    else
        S.rs(k) = 1;  S.rSlot(k) = slot;
        S.rPrice(k) = S.cfg.basePrice*curMult(S)*1.05;
        S.sCal{slot}(end+1,:) = [cu(k).tArr, cu(k).tArr + cu(k).dur, 1000 + k];
        S.cnt.resOk = S.cnt.resOk + 1;
        S = pushEvent(S, sprintf('Reservation OK: %s slot %s for %s (%d min)', ...
            S.M.vtName{cu(k).vtype}, S.M.sLabel{slot}, clockStr(cu(k).tArr), round(cu(k).dur)));
    end
end
end

function S = processReservations(S)
for k = find(S.rs == 1)'
    cu = S.scen.c(k);  slot = S.rSlot(k);
    if S.t >= cu.cancelT
        S.rs(k) = 3;  S = calRemove(S, slot, 1000 + k);
        S.cnt.resCancel = S.cnt.resCancel + 1;
        S = pushEvent(S, sprintf('Reservation cancelled: slot %s released', S.M.sLabel{slot}));
    elseif S.t > cu.tArr + S.cfg.grace
        if ~any([S.cars.active] & [S.cars.res] == k)       % customer still not here
            S.rs(k) = 4;  S = calRemove(S, slot, 1000 + k);
            S.cnt.resExpire = S.cnt.resExpire + 1;
            S = pushEvent(S, sprintf('Late arrival: reservation expired, slot %s released', S.M.sLabel{slot}));
        end
    end
end
end

%% ------------------------------  arrivals  ---------------------------
function S = processArrivals(S)
while S.arrPtr <= numel(S.scen.arrOrder)
    k = S.scen.arrOrder(S.arrPtr);
    if S.scen.c(k).tReal > S.t, break; end
    S.arrPtr = S.arrPtr + 1;
    S = spawnCustomer(S, k);
end
end

function S = spawnCustomer(S, k)
cfg = S.cfg;  M = S.M;  cu = S.scen.c(k);
S.cnt.arrivals = S.cnt.arrivals + 1;
S.arrTimes(end+1) = S.t;
hasRes = cu.reserved && S.rs(k) == 1;
if ~hasRes
    pAcc = exp(-cfg.elasticity*max(0, curMult(S) - 1));      % price elasticity
    if cu.u > pAcc
        S.cnt.balk = S.cnt.balk + 1;
        S = pushEvent(S, sprintf('%s driver left: price x%.2f too high', M.vtName{cu.vtype}, curMult(S)));
        return;
    end
end
idx = find(~[S.cars.active], 1);
if isempty(idx), S.cnt.overflow = S.cnt.overflow + 1; return; end
c = newCar();
c.active = true;  c.id = S.nextId;  S.nextId = S.nextId + 1;
c.state = 1;  c.vtype = cu.vtype;  c.dur = cu.dur;  c.prio = cu.prio;
c.tArr = S.t;  c.cust = k;  c.pos = [-2.6, M.xy(M.entry,2)];  c.head = 0;
if hasRes
    c.res = k;  c.price = S.rPrice(k);  c.pat = 30;
else
    c.price = cfg.basePrice*curMult(S);  c.pat = cu.pat;
end
S.cars(idx) = c;
end

%% ------------------------  queue / allocation  -----------------------
function S = processQueue(S)
M = S.M;  cfg = S.cfg;
q = find([S.cars.active] & [S.cars.state]==1);
if isempty(q), return; end
[~, o] = sort([S.cars(q).tArr]);  q = q(o);
for ii = 1:numel(q)
    ci = q(ii);  c = S.cars(ci);
    if S.t - c.tArr > c.pat                                  % gave up waiting
        S.cars(ci).active = false;
        S.cnt.lostWait = S.cnt.lostWait + 1;
        S = pushEvent(S, sprintf('%s driver gave up after %.0f min (no slot)', M.vtName{c.vtype}, S.t - c.tArr));
        continue;
    end
    if ~entryClear(S), continue; end
    if c.res > 0
        slot = S.rSlot(c.res);
        if S.sSt(slot) ~= 0, continue; end
    else
        slot = allocateSlot(S, c.vtype, c.dur, c.prio, S.t, false);
    end
    if slot == 0, continue; end
    nodes = pathFromPrev(S.prevEntry, M.entry, M.sAcc(slot));
    if isempty(nodes), continue; end
    c.poly = [c.pos; M.xy(nodes,:); M.sXY(slot,:)];
    c.cum = makeCum(c.poly);  c.s = 0;  c.nodes = nodes;
    c.slot = slot;  c.state = 2;  c.tAssign = S.t;  c.dist = 0;
    S.sSt(slot) = 1;  S.sCar(slot) = ci;
    travel = c.cum(end)/cfg.speed;
    if c.res > 0
        row = S.sCal{slot}(:,3) == 1000 + c.res;
        S.sCal{slot}(row,1) = min(S.sCal{slot}(row,1), S.t);
        S.sCal{slot}(row,2) = S.t + travel + c.dur;
        c.calId = 1000 + c.res;
    else
        S.sCal{slot}(end+1,:) = [S.t, S.t + travel + c.dur, -c.id];
        c.calId = -c.id;
    end
    S.cars(ci) = c;
    S.focus = ci;
    S = pushEvent(S, sprintf('#%d %s -> %s  %s%.1f/h%s', c.id, M.vtName{c.vtype}, ...
        M.sLabel{slot}, cfg.currency, c.price, iff(c.res > 0, '  [reserved]', '')));
end
% place the waiting cars in a line in front of the gate
q = find([S.cars.active] & [S.cars.state]==1);
if ~isempty(q)
    [~, o] = sort([S.cars(q).tArr]);  q = q(o);
    for r = 1:numel(q)
        S.cars(q(r)).pos  = [-2.6 - 3.6*(r-1), M.xy(M.entry,2)];
        S.cars(q(r)).head = 0;
    end
end
end

function v = iff(cond, a, b)
if cond, v = a; else v = b; end
end

%% ------------------------------  departures  -------------------------
function S = processDepartures(S)
M = S.M;
for ci = find([S.cars.active] & [S.cars.state]==3 & [S.cars.tLeave] <= S.t)
    c = S.cars(ci);  slot = c.slot;
    back = pathFromPrev(S.prevExit, M.exit, M.sAcc(slot));
    if isempty(back), continue; end                          % exit blocked: wait
    nodes = fliplr(back);
    c.poly = [M.sXY(slot,:); M.xy(nodes,:); M.xy(M.exit,1)+6, M.xy(M.exit,2)];
    c.cum = makeCum(c.poly);  c.s = 0;  c.nodes = nodes;  c.stuck = false;
    c.state = 4;  c.slotFreed = false;
    hours = c.dur/60;
    disc = 1 - 0.10*(c.dur > 240);                           % long-stay discount
    chg  = 1 + 0.25*(c.vtype == 4 && M.sType(slot) == 4);    % EV charging surcharge
    S.revenue = S.revenue + c.price*hours*disc*chg;
    S.cars(ci) = c;
end
end

%% --------------------------------  motion  ---------------------------
function S = moveCars(S)
cfg = S.cfg;  dt = cfg.dt;  M = S.M;
mv = find([S.cars.active] & ([S.cars.state]==2 | [S.cars.state]==4));
if isempty(mv), return; end
P = zeros(numel(mv),2);  H = zeros(numel(mv),1);
for a = 1:numel(mv)
    P(a,:) = S.cars(mv(a)).pos;  H(a) = S.cars(mv(a)).head;
end
for a = 1:numel(mv)
    ci = mv(a);  c = S.cars(ci);
    if c.stuck, continue; end
    hv = [cos(H(a)), sin(H(a))];
    blk = false;
    for b = 1:numel(mv)                               % follow-the-leader rule
        if b == a, continue; end
        rel = P(b,:) - P(a,:);
        ahead = rel*hv';
        if ahead > 0 && ahead < 2.8
            lat = abs(hv(1)*rel(2) - hv(2)*rel(1));
            if lat < 1.1 && cos(H(b) - H(a)) > 0.5, blk = true; break; end
        end
    end
    if blk
        S.cnt.cong = S.cnt.cong + dt;                 % congestion = car-minutes stopped
        continue;
    end
    step = min(cfg.speed*dt, c.cum(end) - c.s);
    c.s = c.s + step;  c.dist = c.dist + step;
    [p, h] = polyPos(c.poly, c.cum, c.s);
    c.pos = p;
    dh = atan2(sin(h - c.head), cos(h - c.head));
    c.head = c.head + max(min(dh, 0.5), -0.5);
    P(a,:) = c.pos;  H(a) = c.head;
    if c.state == 4 && ~c.slotFreed && norm(c.pos - M.sXY(c.slot,:)) > 3.0
        S.sSt(c.slot) = 0;  S.sCar(c.slot) = 0;
        S = calRemove(S, c.slot, c.calId);
        c.slotFreed = true;
    end
    if c.s >= c.cum(end) - 1e-9
        if c.state == 2                               % ---- parked
            c.state = 3;  c.tPark = S.t;  c.tLeave = S.t + c.dur;
            S.sSt(c.slot) = 2;
            row = S.sCal{c.slot}(:,3) == c.calId;
            S.sCal{c.slot}(row,2) = c.tLeave;
            S.st.search(end+1) = S.t - c.tArr;
            S.st.wait(end+1)   = c.tAssign - c.tArr;
            S.st.drive(end+1)  = S.t - c.tAssign;
            S.st.path(end+1)   = c.dist;
            S.cnt.parked = S.cnt.parked + 1;
            if c.res > 0
                S.rs(c.res) = 5;  S.cnt.resHonor = S.cnt.resHonor + 1;
            end
            c.pos = M.sXY(c.slot,:);
            if S.focus == ci, S.focus = 0; end
            S.cars(ci) = c;
        else                                          % ---- left the lot
            if ~c.slotFreed
                S.sSt(c.slot) = 0;  S.sCar(c.slot) = 0;
                S = calRemove(S, c.slot, c.calId);
            end
            S.cnt.exited = S.cnt.exited + 1;
            c.active = false;
            S.cars(ci) = c;
        end
    else
        S.cars(ci) = c;
    end
end
end

function S = replanCars(S)       % called when a lane gets blocked / released
M = S.M;
for ci = find([S.cars.active] & ([S.cars.state]==2 | [S.cars.state]==4))
    c = S.cars(ci);
    kPass = find(c.cum <= c.s + 1e-9, 1, 'last');
    j  = kPass - 1;                 % index of the last node already passed
    nn = numel(c.nodes);
    if j >= nn, continue; end
    jj = max(j, 1);
    rem = c.nodes(jj:end);
    badOld = any(isinf(S.W(sub2ind(size(S.W), rem(1:end-1), rem(2:end)))));
    if ~badOld && ~c.stuck, continue; end
    if c.state == 2, target = M.sAcc(c.slot); else target = M.exit; end
    [~, prv] = dijkstra(S.W, c.nodes(jj));
    np = pathFromPrev(prv, c.nodes(jj), target);
    if isempty(np)
        c.stuck = true;  S.cars(ci) = c;  continue;
    end
    if j >= 1 && numel(np) >= 2 && j < nn && np(2) == c.nodes(j+1)
        np = np(2:end);             % keep going forward, do not turn back
    end
    if c.state == 2
        c.poly = [c.pos; M.xy(np,:); M.sXY(c.slot,:)];
    else
        c.poly = [c.pos; M.xy(np,:); M.xy(M.exit,1)+6, M.xy(M.exit,2)];
    end
    c.cum = makeCum(c.poly);  c.s = 0;  c.nodes = np;  c.stuck = false;
    S.cars(ci) = c;
end
end

%% =====================================================================
%%  RESULTS
%% =====================================================================
function R = summarize(S)
cfg = S.cfg;  h = S.hist;  n = max(h.n, 1);
span = max(S.t - cfg.tStart, 1);
R.occAvg    = safeMean(h.occ(1:n));
R.occPeak   = max(h.occ(1:n));
R.revenue   = S.revenue;
R.parked    = S.cnt.parked;
R.exited    = S.cnt.exited;
R.balk      = S.cnt.balk;
R.lostWait  = S.cnt.lostWait;
R.lost      = S.cnt.balk + S.cnt.lostWait;
R.resReq    = S.cnt.resReq;
R.resOk     = S.cnt.resOk;
R.resFail   = S.cnt.resFail;
R.resCancel = S.cnt.resCancel;
R.resExpire = S.cnt.resExpire;
R.resHonor  = S.cnt.resHonor;
R.resPct    = 100*S.cnt.resOk/max(S.cnt.resReq,1);
R.avgSearch = safeMean(S.st.search);
R.avgWait   = safeMean(S.st.wait);
R.avgDrive  = safeMean(S.st.drive);
R.avgPath   = safeMean(S.st.path);
R.cong      = S.cnt.cong;
R.util      = S.sBusy/span;
end

function [R, names] = runAll(cfg, wb)
M = buildMap();  scen = makeScenario(cfg);
algos = [1 2 3 3];  dyn = [false false false true];
names = {'First Available','Nearest Slot','Smart Weighted','Smart + Dynamic Price'};
for k = 1:4
    c = cfg;  c.algo = algos(k);  c.dynPricing = dyn(k);
    S = initSim(c, M, scen);
    while ~S.done, S = stepSim(S); end
    R(k) = summarize(S); %#ok<AGROW>
    if ~isempty(wb) && ishandle(wb), waitbar(k/4, wb); end
end
end

function printTable(R, names)
fprintf('\n==== SMART PARKING - STRATEGY COMPARISON (same traffic scenario) ====\n');
fprintf('%-22s %7s %7s %7s %8s %9s %6s %6s %6s\n', 'Strategy','Search','Wait','Path', ...
    'Congest','Revenue','Lost','Occ%','Res%');
fprintf('%-22s %7s %7s %7s %8s %9s %6s %6s %6s\n', '', '(min)','(min)','(m)', ...
    '(car-min)','','','','');
for k = 1:numel(R)
    fprintf('%-22s %7.2f %7.2f %7.1f %8.1f %9.0f %6d %6.1f %6.1f\n', names{k}, ...
        R(k).avgSearch, R(k).avgWait, R(k).avgPath, R(k).cong, R(k).revenue, ...
        R(k).lost, R(k).occAvg, R(k).resPct);
end
pct = @(a,b) 100*(a-b)/max(abs(b), eps);
fprintf('\nSmart+Dynamic vs First Available:  search %+.1f%% | path %+.1f%% | congestion %+.1f%% | revenue %+.1f%%\n\n', ...
    pct(R(4).avgSearch,R(1).avgSearch), pct(R(4).avgPath,R(1).avgPath), ...
    pct(R(4).cong,R(1).cong), pct(R(4).revenue,R(1).revenue));
end

%% =====================================================================
%%  LIVE GUI
%% =====================================================================
function launchGUI()
cfg = defaultConfig();
C = palette();
M = buildMap();
fig = figure('Name','Smart Parking Control System','NumberTitle','off','Color',C.bg, ...
    'MenuBar','none','ToolBar','none','Units','normalized', ...
    'Position',[0.02 0.04 0.96 0.88],'CloseRequestFcn',@(s,e) delete(s));
ctrl = struct('paused',false,'reset',false,'spf',8,'algo',cfg.algo, ...
    'dyn',cfg.dynPricing,'routes',true,'toggleBlock',false);
setappdata(fig,'ctrl',ctrl);
setappdata(fig,'cfg',cfg);
S = initSim(cfg, M, makeScenario(cfg));
hG = buildScene(fig, M, C, cfg, numel(S.cars));
runLive(fig, hG, S, M, cfg);
end

function setCtrl(fig, field, val)
if ~ishandle(fig), return; end
c = getappdata(fig,'ctrl');  c.(field) = val;  setappdata(fig,'ctrl',c);
end

function onPause(fig, src)
c = getappdata(fig,'ctrl');  c.paused = ~c.paused;  setappdata(fig,'ctrl',c);
if c.paused, set(src,'String','Resume'); else, set(src,'String','Pause'); end
end

function onSpeed(fig, src, lbl)
v = max(1, round(get(src,'Value')));
setCtrl(fig,'spf',v);
set(lbl,'String',sprintf('SIM SPEED  x%d', v));
end

function onCompare(fig)
set(fig,'Pointer','watch'); drawnow;
try
    runComparison(getappdata(fig,'cfg'));
catch ME
    errordlg(ME.message,'Compare failed');
end
if ishandle(fig), set(fig,'Pointer','arrow'); end
end

function onSimulink(fig)
set(fig,'Pointer','watch'); drawnow;
try
    build_parking_simulink();
catch ME
    errordlg(sprintf('Simulink model could not be built:\n%s', ME.message),'Simulink');
end
if ishandle(fig), set(fig,'Pointer','arrow'); end
end

function onReport(fig)
S = getappdata(fig,'S');
if ~isempty(S), showReport(S); end
end

%% ------------------------------ scene --------------------------------
function hG = buildScene(fig, M, C, cfg, nCars)
N = numel(M.sType);
hG.C = C;
ax = axes('Parent',fig,'Units','normalized','Position',[0.006 0.115 0.628 0.875]);
hold(ax,'on');
axis(ax,[-17 67 -14 46]);  daspect(ax,[1 1 1]);
set(ax,'XTick',[],'YTick',[],'Color',C.bg2,'XColor',C.bg2,'YColor',C.bg2,'Box','on');
try, ax.Toolbar.Visible = 'off'; disableDefaultInteractivity(ax); catch, end %#ok<NOCOM>
hG.ax = ax;

% asphalt + lanes
rectangle('Parent',ax,'Position',[-2 -1.5 64 38.5],'FaceColor',C.asph, ...
    'EdgeColor',[0.20 0.32 0.42],'LineWidth',2,'Curvature',[0.03 0.05]);
lr = @(x,y,w,h) rectangle('Parent',ax,'Position',[x y w h],'FaceColor',C.lane,'EdgeColor','none');
lr(-17, 8.8, 84, 2.4);
lr(2.8, 24.8, 54.4, 2.4);
for x = [4 30 56], lr(x-1.2, 8.8, 2.4, 18.4); end
dash = {'--','Color',[0.50 0.46 0.22],'LineWidth',0.8};
plot(ax,[-17 67],[10 10],dash{:});
plot(ax,[4 56],[26 26],dash{:});
for x = [4 30 56], plot(ax,[x x],[10 26],dash{:}); end

% slots
hG.slot = gobjects(N,1);  hG.lbl = gobjects(N,1);
tags = {'S','','L','EV','VIP'};
for i = 1:N
    cx = M.sXY(i,1);  cy = M.sXY(i,2);  w = 3.6;  h = 4.6;
    hG.slot(i) = patch('Parent',ax,'XData',cx+[-w w w -w]/2,'YData',cy+[-h -h h h]/2, ...
        'FaceColor',C.slotFace(1,:),'EdgeColor',C.vt(M.sType(i),:),'LineWidth',1.1);
    hG.lbl(i) = text(cx, cy, sprintf('%s\n%s', M.sLabel{i}, tags{M.sType(i)}), ...
        'Parent',ax,'Color',C.dim,'FontSize',6,'HorizontalAlignment','center');
end
hG.slotState = -ones(N,1);

% waypoints (like sensors on the floor)
plot(ax, M.xy(:,1), M.xy(:,2), '.', 'Color',[0.65 0.18 0.24], 'MarkerSize',8);

% blocked-lane overlays
nE = size(M.E,1);
hG.block = gobjects(nE,1);
for e = 1:nE
    p = M.xy(M.E(e,1),:);  q = M.xy(M.E(e,2),:);
    if p(2) == q(2)
        xl = min(p(1),q(1))+0.4; xh = max(p(1),q(1))-0.4; yl = p(2)-1.4; yh = p(2)+1.4;
    else
        xl = p(1)-1.4; xh = p(1)+1.4; yl = min(p(2),q(2))+0.4; yh = max(p(2),q(2))-0.4;
    end
    hG.block(e) = patch('Parent',ax,'XData',[xl xh xh xl],'YData',[yl yl yh yh], ...
        'FaceColor',C.red,'FaceAlpha',0.55,'EdgeColor',C.red,'LineStyle','--','Visible','off');
end
hG.blkShown = false(nE,1);

% gates
text(-9, 13.8,'ENTRY >>','Parent',ax,'Color',C.green,'FontWeight','bold','FontSize',10,'HorizontalAlignment','center');
text(64, 13.8,'EXIT >>','Parent',ax,'Color',C.amber,'FontWeight','bold','FontSize',10,'HorizontalAlignment','center');
rectangle('Parent',ax,'Position',[-0.7 7.2 0.8 5.6],'FaceColor',C.green,'EdgeColor','none');
rectangle('Parent',ax,'Position',[59.9 7.2 0.8 5.6],'FaceColor',C.amber,'EdgeColor','none');

% route layers (under the cars)
hG.rt = gobjects(1,nCars);
for i = 1:nCars
    hG.rt(i) = line('Parent',ax,'XData',NaN,'YData',NaN,'Color',C.cyan,'LineWidth',1.2,'Visible','off');
end
hG.fGlow = line('Parent',ax,'XData',NaN,'YData',NaN,'Color',[0.0 0.45 0.50],'LineWidth',9,'Visible','off');
hG.fLine = line('Parent',ax,'XData',NaN,'YData',NaN,'Color',[0.35 1.0 0.9],'LineWidth',2.6,'Visible','off');
hG.fDest = patch('Parent',ax,'XData',[0 0 0 0],'YData',[0 0 0 0],'FaceColor','none', ...
    'EdgeColor',C.green,'LineWidth',2.5,'Visible','off');

% cars
dims = [2.8 1.5; 3.4 1.7; 4.1 1.9; 3.4 1.7; 3.4 1.7];
hG.baseBody = cell(1,5);  hG.baseWin = cell(1,5);
for v = 1:5
    L = dims(v,1)/2;  Wd = dims(v,2)/2;  ch = 0.45;
    hG.baseBody{v} = [-L+ch -Wd; L-ch -Wd; L -Wd+ch; L Wd-ch; L-ch Wd; -L+ch Wd; -L Wd-ch; -L -Wd+ch];
    hG.baseWin{v}  = [0.05*L -0.72*Wd; 0.55*L -0.62*Wd; 0.55*L 0.62*Wd; 0.05*L 0.72*Wd];
end
hG.body = gobjects(1,nCars);  hG.win = gobjects(1,nCars);
for i = 1:nCars
    hG.body(i) = patch('Parent',ax,'XData',[0 0 0],'YData',[0 0 0],'FaceColor',C.vt(2,:), ...
        'EdgeColor',[0 0 0],'LineWidth',0.5,'Visible','off');
    hG.win(i) = patch('Parent',ax,'XData',[0 0 0 0],'YData',[0 0 0 0],'FaceColor',[0.05 0.09 0.13], ...
        'EdgeColor','none','Visible','off');
end
hG.carOn = false(1,nCars);  hG.carVT = zeros(1,nCars);
hG.bubble = text(0,0,'','Parent',ax,'Color',C.txt,'BackgroundColor',[0.02 0.18 0.22], ...
    'EdgeColor',C.cyan,'FontSize',8,'Margin',3,'VerticalAlignment','bottom','Visible','off');

% title bar
text(-15.5, 43.4,'INTELLIGENT PARKING CONTROL SYSTEM','Parent',ax,'Color',C.txt,'FontSize',16,'FontWeight','bold');
hG.sub    = text(-15.5, 40.4,'','Parent',ax,'Color',C.cyan,'FontSize',9);
hG.clock  = text(65.5, 43.4,'06:00','Parent',ax,'Color',C.txt,'FontSize',20,'FontWeight','bold','HorizontalAlignment','right');
hG.demand = text(65.5, 40.2,'','Parent',ax,'Color',C.cyan,'FontSize',10,'FontWeight','bold','HorizontalAlignment','right');
hG.banner = text(30, 18,'SIMULATION COMPLETE  -  press "Final Report"','Parent',ax,'Color',C.txt, ...
    'BackgroundColor',[0.02 0.18 0.22],'EdgeColor',C.cyan,'FontSize',14,'FontWeight','bold', ...
    'Margin',8,'HorizontalAlignment','center','Visible','off');

% event log
text(-15.5,-3.6,'LIVE EVENT LOG','Parent',ax,'Color',C.cyan,'FontSize',8,'FontWeight','bold');
hG.log = gobjects(1,7);
for k = 1:7
    hG.log(k) = text(-15.5, -5.6-1.2*(k-1),'','Parent',ax,'Color',C.dim,'FontSize',7.5);
end

% legend
lx = 31;
names = M.vtName;
for k = 1:5
    yy = -5.2 - 1.6*(k-1);
    rectangle('Parent',ax,'Position',[lx yy-0.5 1.1 1.1],'FaceColor','none','EdgeColor',C.vt(k,:),'LineWidth',1.4);
    text(lx+1.8, yy, names{k},'Parent',ax,'Color',C.dim,'FontSize',7.5);
end
st = {'free','reserved','car on the way','occupied'};
for k = 1:4
    yy = -5.2 - 1.6*(k-1);
    rectangle('Parent',ax,'Position',[lx+16 yy-0.5 1.1 1.1],'FaceColor',C.slotFace(k,:),'EdgeColor',C.dim);
    text(lx+17.8, yy, st{k},'Parent',ax,'Color',C.dim,'FontSize',7.5);
end
rectangle('Parent',ax,'Position',[lx+16 -5.2-1.6*4-0.5 1.1 1.1],'FaceColor',C.red,'EdgeColor',C.red);
text(lx+17.8, -5.2-1.6*4,'blocked lane','Parent',ax,'Color',C.dim,'FontSize',7.5);

% KPI cards
axK = axes('Parent',fig,'Units','normalized','Position',[0.642 0.70 0.35 0.285]);
hold(axK,'on'); axis(axK,[0 3 0 3]); axis(axK,'off');
labels = {'OCCUPANCY','FREE / RESERVED','PRICE NOW','REVENUE','PARKED / EXITED', ...
          'QUEUE / LOST','AVG SEARCH TIME','RESERV. OK / FAIL','CONGESTION'};
hG.kv = gobjects(1,9);  hG.ks = gobjects(1,9);
for k = 1:9
    r = ceil(k/3);  c = mod(k-1,3);
    x = c + 0.04;  y = 3 - r + 0.05;
    rectangle('Parent',axK,'Position',[x y 0.92 0.9],'FaceColor',C.panel,'EdgeColor',[0.18 0.26 0.34],'Curvature',[0.08 0.08]);
    text(x+0.07,y+0.76,labels{k},'Parent',axK,'Color',C.dim,'FontSize',7,'FontWeight','bold');
    hG.kv(k) = text(x+0.07,y+0.42,'-','Parent',axK,'Color',C.txt,'FontSize',15,'FontWeight','bold');
    hG.ks(k) = text(x+0.07,y+0.13,'','Parent',axK,'Color',C.dim,'FontSize',7);
end

% charts
hG.axO = mkAxes(fig,[0.665 0.405 0.32 0.19],C,'OCCUPANCY %',cfg);
set(hG.axO,'YLim',[0 100]);
bands = [0 30 C.green*0.25; 30 60 C.cyan*0.22; 60 85 C.amber*0.25; 85 100 C.red*0.28];
for k = 1:4
    patch('Parent',hG.axO,'XData',[cfg.tStart cfg.tEnd cfg.tEnd cfg.tStart]/60, ...
        'YData',[bands(k,1) bands(k,1) bands(k,2) bands(k,2)],'FaceColor',bands(k,3:5), ...
        'EdgeColor','none');
end
hG.lOcc = plot(hG.axO,NaN,NaN,'Color',C.cyan,'LineWidth',2);
hG.axP = mkAxes(fig,[0.665 0.165 0.15 0.17],C,'PRICE / HOUR',cfg);
set(hG.axP,'YLim',[10 50]);
hG.lPrice = plot(hG.axP,NaN,NaN,'Color',C.amber,'LineWidth',2);
hG.axR = mkAxes(fig,[0.835 0.165 0.15 0.17],C,'REVENUE',cfg);
hG.lRev = plot(hG.axR,NaN,NaN,'Color',C.green,'LineWidth',2);

% controls
cb = @(p,s,pos,cbk) uicontrol('Parent',fig,'Style','pushbutton','Units','normalized','Position',pos, ...
    'String',s,'FontWeight','bold','FontSize',9,'BackgroundColor',C.panel,'ForegroundColor',C.txt,'Callback',cbk);
hPause = cb(fig,'Pause',[0.645 0.085 0.112 0.045],[]);
set(hPause,'Callback',@(s,e) onPause(fig,s));
cb(fig,'Reset',[0.763 0.085 0.112 0.045],@(s,e) setCtrl(fig,'reset',true));
cb(fig,'Block / Free Lane',[0.881 0.085 0.108 0.045],@(s,e) setCtrl(fig,'toggleBlock',true));
cb(fig,'Compare Algorithms',[0.645 0.03 0.112 0.045],@(s,e) onCompare(fig));
cb(fig,'Simulink Model',[0.763 0.03 0.112 0.045],@(s,e) onSimulink(fig));
cb(fig,'Final Report',[0.881 0.03 0.108 0.045],@(s,e) onReport(fig));

lab = @(s,pos) uicontrol('Parent',fig,'Style','text','Units','normalized','Position',pos,'String',s, ...
    'BackgroundColor',C.bg,'ForegroundColor',C.dim,'FontSize',8,'FontWeight','bold','HorizontalAlignment','left');
lab('ALLOCATION ALGORITHM',[0.012 0.075 0.14 0.025]);
uicontrol('Parent',fig,'Style','popupmenu','Units','normalized','Position',[0.012 0.035 0.14 0.04], ...
    'String',{'1  First Available','2  Nearest Slot','3  Smart Weighted'},'Value',cfg.algo, ...
    'BackgroundColor',C.panel,'ForegroundColor',C.txt,'FontSize',9, ...
    'Callback',@(s,e) setCtrl(fig,'algo',get(s,'Value')));
uicontrol('Parent',fig,'Style','checkbox','Units','normalized','Position',[0.17 0.07 0.13 0.03], ...
    'String','Dynamic pricing','Value',double(cfg.dynPricing),'BackgroundColor',C.bg,'ForegroundColor',C.txt,'FontSize',9, ...
    'Callback',@(s,e) setCtrl(fig,'dyn',logical(get(s,'Value'))));
uicontrol('Parent',fig,'Style','checkbox','Units','normalized','Position',[0.17 0.035 0.13 0.03], ...
    'String','Show routes','Value',1,'BackgroundColor',C.bg,'ForegroundColor',C.txt,'FontSize',9, ...
    'Callback',@(s,e) setCtrl(fig,'routes',logical(get(s,'Value'))));
hSpd = lab('SIM SPEED  x8',[0.33 0.075 0.14 0.025]);
uicontrol('Parent',fig,'Style','slider','Units','normalized','Position',[0.33 0.04 0.15 0.03], ...
    'Min',1,'Max',40,'Value',8,'SliderStep',[1/39 5/39], ...
    'Callback',@(s,e) onSpeed(fig,s,hSpd));
end

function ax = mkAxes(fig, pos, C, ttl, cfg)
ax = axes('Parent',fig,'Units','normalized','Position',pos,'Color',C.panel, ...
    'XColor',C.dim,'YColor',C.dim,'FontSize',7,'Box','on','Layer','top');
hold(ax,'on');
set(ax,'XLim',[cfg.tStart cfg.tEnd]/60,'XTick',6:3:24);
title(ax,ttl,'Color',C.txt,'FontSize',8,'FontWeight','bold');
end

%% ------------------------------ main loop ----------------------------
function runLive(fig, hG, S, M, cfg)
frame = 0;
while ishandle(fig)
    try
        ctrl = getappdata(fig,'ctrl');
        if ctrl.reset
            setCtrl(fig,'reset',false);
            cfg.algo = ctrl.algo;  cfg.dynPricing = ctrl.dyn;
            S = initSim(cfg, M, makeScenario(cfg));
            hG = resetScene(hG);
        end
        S.cfg.algo = ctrl.algo;  S.cfg.dynPricing = ctrl.dyn;
        if ctrl.toggleBlock
            setCtrl(fig,'toggleBlock',false);
            if any(S.blocked)
                S.blocked(:) = false;
                S = pushEvent(S,'Lane released - routes recomputed');
            else
                e = M.candBlock(randi(numel(M.candBlock)));
                S.blocked(e) = true;
                S = pushEvent(S,'LANE BLOCKED - cars re-routed (Dijkstra)');
            end
            S = refreshGraph(S);
            S = replanCars(S);
        end
        if ~ctrl.paused && ~S.done
            for k = 1:ctrl.spf
                S = stepSim(S);
                if S.done, break; end
            end
        end
        frame = frame + 1;
        hG = updateGraphics(hG, S, ctrl, frame);
        setappdata(fig,'S',S);
        drawnow limitrate;
        if ctrl.paused || S.done, pause(0.05); end
    catch ME
        if ishandle(fig), rethrow(ME); end
        break;
    end
end
end

function hG = resetScene(hG)
for i = 1:numel(hG.body)
    set(hG.body(i),'Visible','off'); set(hG.win(i),'Visible','off'); set(hG.rt(i),'Visible','off');
end
hG.carOn(:) = false;  hG.slotState(:) = -1;
for e = 1:numel(hG.block), set(hG.block(e),'Visible','off'); end
hG.blkShown(:) = false;
set(hG.banner,'Visible','off');
set([hG.lOcc hG.lPrice hG.lRev],'XData',NaN,'YData',NaN);
end

function v = slotVisual(S, i)
% 0 free | 1 reserved soon | 2 car on its way | 3 occupied
if S.sSt(i) == 2, v = 3; return; end
if S.sSt(i) == 1, v = 2; return; end
v = 0;
cal = S.sCal{i};
if ~isempty(cal)
    r = cal(:,3) > 0 & cal(:,1) - 25 <= S.t & S.t <= cal(:,1) + S.cfg.grace;
    if any(r), v = 1; end
end
end

function hG = updateGraphics(hG, S, ctrl, frame)
M = S.M;  C = hG.C;  cfg = S.cfg;  N = numel(M.sType);

% --- slots
for i = 1:N
    v = slotVisual(S, i);
    if v ~= hG.slotState(i)
        hG.slotState(i) = v;
        if v == 1, ec = C.amber; lw = 2.0; else, ec = C.vt(M.sType(i),:); lw = 1.1; end
        set(hG.slot(i),'FaceColor',C.slotFace(v+1,:),'EdgeColor',ec,'LineWidth',lw);
    end
end

% --- blocked lanes
if ~isequal(S.blocked(:), hG.blkShown(:))
    for e = 1:numel(hG.block)
        if S.blocked(e), set(hG.block(e),'Visible','on'); else, set(hG.block(e),'Visible','off'); end
    end
    hG.blkShown = S.blocked;
end

% --- cars
for ci = 1:numel(S.cars)
    c = S.cars(ci);
    if ~c.active
        if hG.carOn(ci)
            set(hG.body(ci),'Visible','off'); set(hG.win(ci),'Visible','off'); set(hG.rt(ci),'Visible','off');
            hG.carOn(ci) = false;
        end
        continue;
    end
    if ~hG.carOn(ci) || hG.carVT(ci) ~= c.vtype
        set(hG.body(ci),'FaceColor',C.vt(c.vtype,:),'Visible','on');
        set(hG.win(ci),'Visible','on');
        hG.carOn(ci) = true;  hG.carVT(ci) = c.vtype;
    end
    cs = cos(c.head);  sn = sin(c.head);  R = [cs sn; -sn cs];
    b = hG.baseBody{c.vtype}*R + repmat(c.pos, size(hG.baseBody{c.vtype},1), 1);
    w = hG.baseWin{c.vtype}*R  + repmat(c.pos, size(hG.baseWin{c.vtype},1), 1);
    set(hG.body(ci),'XData',b(:,1),'YData',b(:,2));
    set(hG.win(ci),'XData',w(:,1),'YData',w(:,2));
    if ctrl.routes && (c.state == 2 || c.state == 4) && ~c.stuck
        k = find(c.cum > c.s + 1e-9, 1);
        if ~isempty(k)
            if c.state == 2, rc = C.cyan; else, rc = C.amber; end
            set(hG.rt(ci),'XData',[c.pos(1); c.poly(k:end,1)],'YData',[c.pos(2); c.poly(k:end,2)], ...
                'Color',rc,'Visible','on');
        end
    else
        set(hG.rt(ci),'Visible','off');
    end
end

% --- focus car (highlighted route + destination + info bubble)
f = S.focus;
if f > 0 && S.cars(f).active && S.cars(f).state == 2 && ~S.cars(f).stuck
    c = S.cars(f);  k = find(c.cum > c.s + 1e-9, 1);
    if ~isempty(k)
        xr = [c.pos(1); c.poly(k:end,1)];  yr = [c.pos(2); c.poly(k:end,2)];
        set(hG.fGlow,'XData',xr,'YData',yr,'Visible','on');
        set(hG.fLine,'XData',xr,'YData',yr,'Visible','on');
    end
    cx = M.sXY(c.slot,1);  cy = M.sXY(c.slot,2);
    set(hG.fDest,'XData',cx+[-1.9 1.9 1.9 -1.9],'YData',cy+[-2.4 -2.4 2.4 2.4], ...
        'LineWidth',2 + 1.6*(mod(frame,16) < 8),'Visible','on');
    str = sprintf('#%d  %s  ->  %s\n%s%.1f / h', c.id, M.vtName{c.vtype}, M.sLabel{c.slot}, cfg.currency, c.price);
    set(hG.bubble,'String',str,'Position',[min(c.pos(1)+2.5, 52), min(c.pos(2)+3.0, 34), 0],'Visible','on');
else
    set(hG.fGlow,'Visible','off'); set(hG.fLine,'Visible','off');
    set(hG.fDest,'Visible','off'); set(hG.bubble,'Visible','off');
end

% --- KPIs
busy = nnz(S.sSt ~= 0);  occ = 100*busy/N;
nres = nnz(hG.slotState == 1);
nfree = nnz(S.sSt == 0) - nres;
mult = curMult(S);  price = cfg.basePrice*mult;
q = nnz([S.cars.active] & [S.cars.state]==1);
if occ < 30, oc = C.green; dl = 'LOW'; elseif occ < 60, oc = C.cyan; dl = 'MEDIUM';
elseif occ < 85, oc = C.amber; dl = 'HIGH'; else, oc = C.red; dl = 'VERY HIGH'; end
cur = cfg.currency;
set(hG.kv(1),'String',sprintf('%.0f%%',occ),'Color',oc);
set(hG.ks(1),'String',sprintf('%d of %d slots busy',busy,N));
set(hG.kv(2),'String',sprintf('%d / %d',nfree,nres));
set(hG.ks(2),'String','free / reserved soon');
set(hG.kv(3),'String',sprintf('%s%.1f',cur,price),'Color',oc);
set(hG.ks(3),'String',sprintf('x%.2f  %s',mult,iff(cfg.dynPricing,'dynamic','fixed')));
set(hG.kv(4),'String',sprintf('%s%.0f',cur,S.revenue));
set(hG.ks(4),'String','billed so far');
set(hG.kv(5),'String',sprintf('%d / %d',S.cnt.parked,S.cnt.exited));
set(hG.ks(5),'String','cars in / out');
set(hG.kv(6),'String',sprintf('%d / %d',q,S.cnt.lostWait+S.cnt.balk));
set(hG.ks(6),'String','waiting / lost customers');
set(hG.kv(7),'String',sprintf('%.1f min',safeMean(S.st.search)));
set(hG.ks(7),'String',sprintf('wait %.1f + drive %.1f',safeMean(S.st.wait),safeMean(S.st.drive)));
set(hG.kv(8),'String',sprintf('%d / %d',S.cnt.resOk,S.cnt.resFail));
set(hG.ks(8),'String',sprintf('honored %d  cancel %d  late %d',S.cnt.resHonor,S.cnt.resCancel,S.cnt.resExpire));
set(hG.kv(9),'String',sprintf('%.0f',S.cnt.cong));
set(hG.ks(9),'String',sprintf('car-min stopped | path %.0f m',safeMean(S.st.path)));

set(hG.clock,'String',clockStr(S.t));
set(hG.demand,'String',['DEMAND: ' dl],'Color',oc);
an = {'First Available','Nearest Slot','Smart Weighted'};
set(hG.sub,'String',sprintf('ALGORITHM: %s   |   PRICING: %s   |   ROUTING: Dijkstra', ...
    an{cfg.algo}, iff(cfg.dynPricing,'dynamic','fixed')));

% --- event log (newest on top)
ev = S.events;
for k = 1:7
    idx = numel(ev) - k + 1;
    if idx >= 1, set(hG.log(k),'String',ev{idx},'Color',iff(k==1,C.txt,C.dim));
    else,        set(hG.log(k),'String',''); end
end

% --- charts
if mod(frame,3) == 0 && S.hist.n > 0
    n = S.hist.n;  tt = S.hist.t(1:n)/60;
    set(hG.lOcc,'XData',tt,'YData',S.hist.occ(1:n));
    set(hG.lPrice,'XData',tt,'YData',S.hist.price(1:n));
    set(hG.lRev,'XData',tt,'YData',S.hist.rev(1:n));
end
if S.done, set(hG.banner,'Visible','on'); end
end

%% =====================================================================
%%  FINAL REPORT  (single run)
%% =====================================================================
function col = heatColor(v)
v = min(max(v,0),1);
x = [0 0.33 0.66 1];
Y = [0.10 0.15 0.30; 0.00 0.80 0.80; 1.00 0.85 0.10; 0.95 0.20 0.25];
col = [interp1(x,Y(:,1),v), interp1(x,Y(:,2),v), interp1(x,Y(:,3),v)];
end

function showReport(S)
C = palette();  M = S.M;  cfg = S.cfg;  R = summarize(S);
f = figure('Name','Final Report','NumberTitle','off','Color',C.bg,'Units','normalized','Position',[0.08 0.1 0.84 0.8]);
n = max(S.hist.n,1);  tt = S.hist.t(1:n)/60;
sty = @(ax,t) set(ax,'Color',C.panel,'XColor',C.dim,'YColor',C.dim,'FontSize',8,'Box','on');

a1 = axes('Parent',f,'Position',[0.06 0.58 0.40 0.34]); hold(a1,'on'); sty(a1,'');
plot(a1,tt,S.hist.occ(1:n),'Color',C.cyan,'LineWidth',2);
plot(a1,tt,S.hist.q(1:n)*5,'Color',C.red,'LineWidth',1);
xlim(a1,[cfg.tStart cfg.tEnd]/60); ylim(a1,[0 105]);
title(a1,'Occupancy % (cyan)  and  queue x5 (red)','Color',C.txt,'FontSize',10);
xlabel(a1,'hour','Color',C.dim);

a2 = axes('Parent',f,'Position',[0.56 0.58 0.38 0.34]); hold(a2,'on'); sty(a2,'');
yyaxis(a2,'left');  plot(a2,tt,S.hist.price(1:n),'Color',C.amber,'LineWidth',2);
ylabel(a2,'price / hour','Color',C.amber); set(a2,'YColor',C.amber);
yyaxis(a2,'right'); plot(a2,tt,S.hist.rev(1:n),'Color',C.green,'LineWidth',2);
ylabel(a2,'cumulative revenue','Color',C.green); set(a2,'YColor',C.green);
xlim(a2,[cfg.tStart cfg.tEnd]/60);
title(a2,'Dynamic price and revenue','Color',C.txt,'FontSize',10);
xlabel(a2,'hour','Color',C.dim);

a3 = axes('Parent',f,'Position',[0.05 0.08 0.45 0.40]); hold(a3,'on'); axis(a3,[-2 62 -2 38]); daspect(a3,[1 1 1]);
set(a3,'Color',C.bg,'XTick',[],'YTick',[],'XColor',C.bg,'YColor',C.bg);
for i = 1:numel(M.sType)
    cx = M.sXY(i,1); cy = M.sXY(i,2);
    patch('Parent',a3,'XData',cx+[-1.8 1.8 1.8 -1.8],'YData',cy+[-2.3 -2.3 2.3 2.3], ...
        'FaceColor',heatColor(R.util(i)),'EdgeColor',C.bg);
    text(cx,cy,sprintf('%s\n%.0f%%',M.sLabel{i},100*R.util(i)),'Parent',a3,'Color','w','FontSize',6,'HorizontalAlignment','center');
end
title(a3,'Slot utilisation heat-map (share of time occupied)','Color',C.txt,'FontSize',10);

a4 = axes('Parent',f,'Position',[0.56 0.08 0.17 0.40]); hold(a4,'on'); sty(a4,'');
if ~isempty(S.st.search)
    hist(a4,S.st.search,12); %#ok<HIST>
    h = findobj(a4,'Type','patch'); set(h,'FaceColor',C.cyan,'EdgeColor',C.bg);
end
title(a4,'Search time (min)','Color',C.txt,'FontSize',10);

a5 = axes('Parent',f,'Position',[0.77 0.08 0.19 0.40]); hold(a5,'on'); sty(a5,'');
vals = [R.resOk R.resFail R.resCancel R.resExpire R.resHonor];
cols = [C.green; C.red; C.amber; C.amber*0.6; C.cyan];
for k = 1:5, bar(a5,k,vals(k),'FaceColor',cols(k,:),'EdgeColor','none'); end
set(a5,'XTick',1:5,'XTickLabel',{'OK','Fail','Cancel','Late','Honor'});
title(a5,'Reservations','Color',C.txt,'FontSize',10);

annotation(f,'textbox',[0.05 0.93 0.9 0.06],'String', ...
    sprintf('Revenue %s%.0f  |  parked %d  exited %d  |  lost %d  |  avg search %.1f min  |  avg path %.0f m  |  congestion %.0f car-min  |  avg occupancy %.0f%%', ...
    cfg.currency,R.revenue,R.parked,R.exited,R.lost,R.avgSearch,R.avgPath,R.cong,R.occAvg), ...
    'Color',C.txt,'EdgeColor','none','FontSize',10,'FontWeight','bold','FitBoxToText','off');
end

%% =====================================================================
%%  COMPARISON OF STRATEGIES
%% =====================================================================
function runComparison(cfg)
C = palette();
wb = waitbar(0,'Running 4 simulations on the same traffic scenario ...');
[R, names] = runAll(cfg, wb);
if ishandle(wb), close(wb); end
printTable(R, names);

f = figure('Name','Strategy comparison','NumberTitle','off','Color',C.bg,'Units','normalized','Position',[0.05 0.1 0.9 0.8]);
short = {'First','Nearest','Smart','Smart+$'};
col = [0.55 0.62 0.70; 0.95 0.70 0.20; 0.00 0.85 0.88; 0.30 1.00 0.55];
M = { 'Avg search time (min)  - lower is better', [R.avgSearch];
      'Avg queue wait (min)  - lower is better',  [R.avgWait];
      'Avg path length (m)  - lower is better',   [R.avgPath];
      'Congestion (car-min stopped)',             [R.cong];
      'Total revenue',                            [R.revenue];
      'Lost customers (balk + gave up)',          [R.lost];
      'Average occupancy %',                      [R.occAvg];
      'Reservation success %',                    [R.resPct] };
for k = 1:8
    r = ceil(k/4);  c = mod(k-1,4);
    ax = axes('Parent',f,'Position',[0.05+0.24*c, 0.58-0.42*(r-1)+0.0, 0.19, 0.30]); hold(ax,'on');
    set(ax,'Color',C.panel,'XColor',C.dim,'YColor',C.dim,'FontSize',8,'Box','on');
    v = M{k,2};
    for j = 1:4
        bar(ax,j,v(j),'FaceColor',col(j,:),'EdgeColor','none');
        text(j,v(j),sprintf('%.4g',v(j)),'Parent',ax,'Color',C.txt,'FontSize',8, ...
            'HorizontalAlignment','center','VerticalAlignment','bottom');
    end
    set(ax,'XTick',1:4,'XTickLabel',short);
    ylim(ax,[0 max(v)*1.2 + eps]);
    title(ax,M{k,1},'Color',C.txt,'FontSize',9);
end
pct = @(a,b) 100*(a-b)/max(abs(b),eps);
annotation(f,'textbox',[0.05 0.92 0.9 0.07],'EdgeColor','none','Color',C.txt,'FontSize',11,'FontWeight','bold','String', ...
    sprintf('Smart + Dynamic pricing vs First Available:   search time %+.1f%%   |   path %+.1f%%   |   congestion %+.1f%%   |   revenue %+.1f%%', ...
    pct(R(4).avgSearch,R(1).avgSearch), pct(R(4).avgPath,R(1).avgPath), pct(R(4).cong,R(1).cong), pct(R(4).revenue,R(1).revenue)));
end