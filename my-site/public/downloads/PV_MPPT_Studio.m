function PV_MPPT_Studio()
%PV_MPPT_STUDIO  Photovoltaic + MPPT + Boost converter + Load  (single file)
%
%  Run:   >> PV_MPPT_Studio
%
%  What it does
%   * 3D animated scene: Sun -> PV array -> MPPT controller -> Boost converter -> Load
%   * Real-time I-V and P-V curves (single-diode model, Rs / Rsh / n as in Fig.1)
%   * Adjustable: sun intensity, sun elevation/azimuth, panel tilt/azimuth, ambient
%     temperature, panel model, Ns x Np array, MPPT algorithm, DC-bus voltage,
%     load power/profile, switching frequency, battery size
%   * Live MPPT tracking animation (P&O, variable-step P&O, Incremental Conductance)
%   * One-button long-term simulation: 24 hours / 1 month / 1 year
%   * Export report (CSV time-series + TXT summary + PNG figure)
%
%  Needs only base MATLAB (R2016b or newer; R2019b+ recommended). No toolboxes.

DB        = panelDB();
mn        = {'Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'};
cumDays   = [0 31 59 90 120 151 181 212 243 273 304 334];
algoNames = {'Classic P-and-O (fixed step)','Variable-step P-and-O (differential)','Incremental Conductance'};

C = struct('bg',[0.02 0.03 0.06],'pan',[0.06 0.09 0.14],'fg',[0.86 0.93 1], ...
           'acc',[0 0.85 1],'warm',[1 0.72 0.12],'red',[1 0.25 0.2]);
[SPX,SPY,SPZ] = sphere(28);
PW = 6.4; PH = 4.0; PXC = -7.0; NX = 10; NY = 6;      % panel geometry in the 3D scene

h = struct('fam',[],'rays',[]);
S = struct();
st = struct('speed',0,'path',[],'cl',[],'sunPos',[0 0 0],'bulb',0);
lastRun = []; animRun = false; phase = 0; tcount = 0; busy = false; tmr = [];

%% ======================================================================
%  FIGURE + CONTROLS
%% ======================================================================
fig = figure('Name','PV System Studio  |  Sun - PV - MPPT - Boost - Load','NumberTitle','off', ...
    'Color',C.bg,'Units','normalized','Position',[0.02 0.04 0.96 0.88], ...
    'MenuBar','none','ToolBar','none','CloseRequestFcn',@onClose);

uicontrol(fig,'Style','text','Units','normalized','Position',[0 0.962 1 0.037], ...
    'String','   PV SYSTEM STUDIO   |   SUN  >  PV ARRAY  >  MPPT  >  BOOST CONVERTER  >  LOAD', ...
    'BackgroundColor',[0.03 0.12 0.2],'ForegroundColor',C.acc,'FontSize',14,'FontWeight','bold', ...
    'HorizontalAlignment','left');

tg = uitabgroup(fig,'Units','normalized','Position',[0.675 0.30 0.318 0.658]);
t1 = uitab(tg,'Title','Sun & Panel','BackgroundColor',C.pan);
t2 = uitab(tg,'Title','MPPT & Load','BackgroundColor',C.pan);
t3 = uitab(tg,'Title','Long-term','BackgroundColor',C.pan);

% ---- Tab 1 : sun & panel
S.panel = pop(t1,1,'Panel model',{DB.name},1);
S.sun   = sld(t1,2,'Sun intensity (W/m2)',0,1200,1000,'%.0f');
S.elev  = sld(t1,3,'Sun elevation (deg)',5,90,55,'%.0f');
S.sazi  = sld(t1,4,'Sun azimuth (0=south, +west)',-150,150,0,'%.0f');
S.tilt  = sld(t1,5,'Panel tilt (deg)',0,90,35,'%.0f');
S.pazi  = sld(t1,6,'Panel azimuth (0=south, 180=north)',-180,180,0,'%.0f');
S.Tamb  = sld(t1,7,'Ambient temperature (C)',-10,50,25,'%.0f');
S.fam   = pop(t1,8,'Curve family',{'vs irradiance (200..1200 W/m2)','vs cell temperature (0..75 C)'},1);
S.Ns    = edt(t1,9,'Series modules  Ns','10');
S.Np    = edt(t1,10,'Parallel strings Np','4');
uicontrol(t1,'Style','pushbutton','Units','normalized','Position',[0.03 0.06 0.94 0.06], ...
    'String','Set optimal fixed tilt from latitude','BackgroundColor',[0.05 0.3 0.45], ...
    'ForegroundColor','w','FontWeight','bold','Callback',@optTilt);

% ---- Tab 2 : MPPT & load
S.algo  = pop(t2,1,'MPPT algorithm',algoNames,2);
S.dv    = sld(t2,2,'Perturbation step (% of Voc)',0.1,3,1,'%.2f %%');
S.Vbus  = sld(t2,3,'DC bus voltage (V)',24,800,400,'%.0f V');
S.Pload = sld(t2,4,'Load power (W)',100,30000,1500,'%.0f W');
S.fsw   = sld(t2,5,'Switching frequency (kHz)',5,100,20,'%.0f kHz');
S.lprof = pop(t2,6,'Load profile (long-term runs)',{'Constant','Residential (evening peak)','Daytime (08-18 office)'},2);
S.Cb    = edt(t2,7,'Battery capacity (kWh, 0 = none)','10');
S.btnTrk = uicontrol(t2,'Style','pushbutton','Units','normalized','Position',[0.03 0.30 0.94 0.08], ...
    'String','>> RUN live MPPT tracking','BackgroundColor',[0.05 0.45 0.3],'ForegroundColor','w', ...
    'FontWeight','bold','FontSize',11,'Callback',@runTrack);
h.btnTrk = S.btnTrk;

% ---- Tab 3 : long-term
S.lat   = edt(t3,1,'Latitude (deg, north +)','35.7');
S.month = pop(t3,2,'Start month',mn,1);
S.clr   = sld(t3,3,'Atmosphere clearness',0.6,1.1,1.0,'%.2f');
S.cld   = sld(t3,4,'Cloudiness (0 clear .. 1 very cloudy)',0,1,0.25,'%.2f');
S.Tm    = edt(t3,5,'Mean annual temperature (C)','15');
S.Ta    = edt(t3,6,'Seasonal amplitude (C)','12');
mkBtn(t3,0.40,'SIMULATE  24 HOURS',@(~,~) runLong(1),[0.05 0.35 0.55]);
mkBtn(t3,0.30,'SIMULATE  1 MONTH',@(~,~) runLong(2),[0.05 0.40 0.45]);
mkBtn(t3,0.20,'SIMULATE  1 YEAR',@(~,~) runLong(3),[0.10 0.42 0.30]);
mkBtn(t3,0.08,'EXPORT REPORT (CSV + TXT + PNG)',@exportReport,[0.45 0.25 0.05]);

% ---- KPI panel
h.kpi = uicontrol(fig,'Style','text','Units','normalized','Position',[0.675 0.012 0.318 0.278], ...
    'BackgroundColor',[0.03 0.06 0.1],'ForegroundColor',[0.7 1 0.85],'FontName','Consolas', ...
    'FontSize',9,'HorizontalAlignment','left','String',{'initializing...'});

% ---- I-V and P-V axes
h.axIV = axes('Parent',fig,'Units','normalized','Position',[0.05 0.07 0.275 0.19]);
h.axPV = axes('Parent',fig,'Units','normalized','Position',[0.375 0.07 0.275 0.19]);
styleAx(h.axIV); styleAx(h.axPV); hold(h.axIV,'on'); hold(h.axPV,'on');
h.ivNow  = plot(h.axIV,NaN,NaN,'Color',C.acc,'LineWidth',2.6);
h.pvNow  = plot(h.axPV,NaN,NaN,'Color',C.warm,'LineWidth',2.6);
h.trailIV = plot(h.axIV,NaN,NaN,'.-','Color',[1 0.4 0.8],'MarkerSize',6,'LineWidth',0.8);
h.trailPV = plot(h.axPV,NaN,NaN,'.-','Color',[1 0.4 0.8],'MarkerSize',6,'LineWidth',0.8);
h.mppIV = plot(h.axIV,NaN,NaN,'p','MarkerSize',13,'MarkerFaceColor',C.red,'MarkerEdgeColor','w');
h.mppPV = plot(h.axPV,NaN,NaN,'p','MarkerSize',13,'MarkerFaceColor',C.red,'MarkerEdgeColor','w');
h.opIV  = plot(h.axIV,NaN,NaN,'o','MarkerSize',8,'MarkerFaceColor',[0.3 1 0.5],'MarkerEdgeColor','k');
h.opPV  = plot(h.axPV,NaN,NaN,'o','MarkerSize',8,'MarkerFaceColor',[0.3 1 0.5],'MarkerEdgeColor','k');
xlabel(h.axIV,'Array voltage (V)','Color',C.fg); ylabel(h.axIV,'Current (A)','Color',C.fg);
xlabel(h.axPV,'Array voltage (V)','Color',C.fg); ylabel(h.axPV,'Power (W)','Color',C.fg);
title(h.axIV,'I-V characteristic','Color',C.fg); title(h.axPV,'P-V characteristic  (red star = MPP)','Color',C.fg);
h.trkTxt = text(h.axPV,0.02,0.97,'','Units','normalized','Color',C.fg,'VerticalAlignment','top', ...
    'FontName','Consolas','FontSize',9);

buildScene();
updateAll([],[]);

tmr = timer('ExecutionMode','fixedRate','Period',0.05,'BusyMode','drop','TimerFcn',@tick);
start(tmr);

%% ======================================================================
%  NESTED: UI HELPERS
%% ======================================================================
    function s = sld(parent,row,name,mnv,mxv,v,fmt)
        y = 1-0.082*row;
        s.fmt = fmt;
        s.lbl = uicontrol(parent,'Style','text','Units','normalized','Position',[0.03 y-0.01 0.62 0.04], ...
            'String',name,'ForegroundColor',C.fg,'BackgroundColor',C.pan,'HorizontalAlignment','left','FontSize',10);
        s.val = uicontrol(parent,'Style','text','Units','normalized','Position',[0.65 y-0.01 0.32 0.04], ...
            'String',sprintf(fmt,v),'ForegroundColor',C.warm,'BackgroundColor',C.pan, ...
            'HorizontalAlignment','right','FontSize',10,'FontWeight','bold');
        s.sl = uicontrol(parent,'Style','slider','Units','normalized','Position',[0.03 y-0.045 0.94 0.035], ...
            'Min',mnv,'Max',mxv,'Value',v,'BackgroundColor',[0.2 0.3 0.4],'Callback',@updateAll);
        try, addlistener(s.sl,'ContinuousValueChange',@updateAll); catch, end
    end

    function p = pop(parent,row,name,items,v)
        y = 1-0.082*row;
        uicontrol(parent,'Style','text','Units','normalized','Position',[0.03 y-0.01 0.94 0.04], ...
            'String',name,'ForegroundColor',C.fg,'BackgroundColor',C.pan,'HorizontalAlignment','left','FontSize',10);
        p = uicontrol(parent,'Style','popupmenu','Units','normalized','Position',[0.03 y-0.045 0.94 0.04], ...
            'String',items,'Value',v,'FontSize',10,'Callback',@updateAll);
    end

    function e = edt(parent,row,name,def)
        y = 1-0.082*row;
        uicontrol(parent,'Style','text','Units','normalized','Position',[0.03 y-0.012 0.62 0.04], ...
            'String',name,'ForegroundColor',C.fg,'BackgroundColor',C.pan,'HorizontalAlignment','left','FontSize',10);
        e = uicontrol(parent,'Style','edit','Units','normalized','Position',[0.68 y-0.012 0.29 0.05], ...
            'String',def,'FontSize',10,'Callback',@updateAll);
    end

    function mkBtn(parent,y,str,cb,col)
        uicontrol(parent,'Style','pushbutton','Units','normalized','Position',[0.05 y 0.90 0.085], ...
            'String',str,'BackgroundColor',col,'ForegroundColor','w','FontWeight','bold','FontSize',12,'Callback',cb);
    end

    function U = readUI()
        U.pidx = get(S.panel,'Value');
        U.sun  = get(S.sun.sl,'Value');   U.elev = get(S.elev.sl,'Value');
        U.sazi = get(S.sazi.sl,'Value');  U.tilt = get(S.tilt.sl,'Value');
        U.pazi = get(S.pazi.sl,'Value');  U.Tamb = get(S.Tamb.sl,'Value');
        U.fam  = get(S.fam,'Value');
        U.Ns   = numEdit(S.Ns,10,1,300,true);   U.Np = numEdit(S.Np,4,1,300,true);
        U.algo = get(S.algo,'Value');     U.dvp  = get(S.dv.sl,'Value');
        U.Vbus = get(S.Vbus.sl,'Value');  U.Pload = get(S.Pload.sl,'Value');
        U.fsw  = get(S.fsw.sl,'Value');   U.lprof = get(S.lprof,'Value');
        U.Cb   = numEdit(S.Cb,10,0,2000,false);
        U.lat  = numEdit(S.lat,35.7,-90,90,false);
        U.month = get(S.month,'Value');
        U.clr  = get(S.clr.sl,'Value');   U.cld = get(S.cld.sl,'Value');
        U.Tm   = numEdit(S.Tm,15,-30,45,false); U.Ta = numEdit(S.Ta,12,0,30,false);
        lst = {S.sun,S.elev,S.sazi,S.tilt,S.pazi,S.Tamb,S.dv,S.Vbus,S.Pload,S.fsw,S.clr,S.cld};
        for k = 1:numel(lst)
            set(lst{k}.val,'String',sprintf(lst{k}.fmt,get(lst{k}.sl,'Value')));
        end
    end

    function optTilt(~,~)
        U = readUI();
        set(S.tilt.sl,'Value',min(max(0.76*abs(U.lat)+3.1,0),90));
        if U.lat >= 0, set(S.pazi.sl,'Value',0); else, set(S.pazi.sl,'Value',180); end
        updateAll([],[]);
    end

%% ======================================================================
%  NESTED: 3D SCENE
%% ======================================================================
    function buildScene()
        ax = axes('Parent',fig,'Units','normalized','Position',[0.005 0.29 0.665 0.67],'Color',C.bg);
        h.ax = ax; hold(ax,'on');
        set(ax,'Visible','off','XLim',[-16 12],'YLim',[-12 6],'ZLim',[0 15], ...
            'DataAspectRatio',[1 1 1],'Projection','perspective');
        view(ax,-28,17); camzoom(ax,1.12);

        % ground
        [gx,gy] = meshgrid(-16:2:12,-12:2:6);
        surf(ax,gx,gy,zeros(size(gx)),'FaceColor',[0.03 0.05 0.09],'EdgeColor',[0.10 0.25 0.35], ...
            'FaceAlpha',0.95,'FaceLighting','none');

        % sun + glow
        h.sunCore = surf(ax,SPX,SPY,SPZ,'FaceColor',[1 0.82 0.2],'EdgeColor','none','FaceLighting','none');
        gcol = [1 0.65 0.1; 1 0.55 0.05; 1 0.45 0.05];
        h.glow = gobjects(1,3);
        for k = 1:3
            h.glow(k) = surf(ax,SPX,SPY,SPZ,'FaceColor',gcol(k,:),'EdgeColor','none','FaceAlpha',0.2/k, ...
                'FaceLighting','none');
        end

        % panel
        rs = RandStream('mt19937ar','Seed',3);
        cv = 0.88+0.24*rand(rs,NY+1,NX+1);
        h.baseC = cat(3,0.04+0.05*cv,0.16+0.16*cv,0.45+0.40*cv);
        [X,Y,Z] = panelGeom(35,0);
        h.panel = surf(ax,X,Y,Z,h.baseC,'FaceColor','flat','EdgeColor',[0.7 0.8 0.95],'LineWidth',0.7, ...
            'FaceLighting','gouraud','SpecularStrength',0.9,'SpecularExponent',30, ...
            'AmbientStrength',0.6,'DiffuseStrength',0.6);
        h.frame = plot3(ax,NaN,NaN,NaN,'-','Color',[0.82 0.86 0.92],'LineWidth',2.5);
        h.legs = gobjects(1,4);
        for k = 1:4
            h.legs(k) = plot3(ax,[0 0],[0 0],[0 0],'-s','Color',[0.7 0.75 0.8],'LineWidth',3, ...
                'MarkerIndices',2,'MarkerSize',9,'MarkerFaceColor',[0.55 0.58 0.62]);
        end

        % lights
        h.light = light(ax,'Style','infinite','Position',[0 -1 1],'Color',[1 1 0.95]);
        light(ax,'Style','infinite','Position',[-0.3 -1 0.4],'Color',[0.25 0.3 0.45]);

        % wires
        h.redA = plot3(ax,NaN,NaN,NaN,'-','Color',[1 0.15 0.15],'LineWidth',3);
        h.negA = plot3(ax,NaN,NaN,NaN,'-','Color',[0.55 0.55 0.6],'LineWidth',3);
        redB = [3.8 0 1.6; 4.6 0 1.6; 5.4 0 1.6; 5.8 0 1.6; 8.2 0 1.6; 8.2 0 0.8; 9.2 0 0.8];
        plot3(ax,redB(:,1),redB(:,2),redB(:,3),'-','Color',[1 0.15 0.15],'LineWidth',3);
        negB = [-0.2 0.4 0.6; 0.8 0.4 0.6; 0.8 0.4 0.2; 0.8 0 0.2; 9.6 0 0.2; 9.6 0 0.4];
        plot3(ax,negB(:,1),negB(:,2),negB(:,3),'-','Color',[0.55 0.55 0.6],'LineWidth',3);
        % branches to MOSFET / capacitor
        plot3(ax,[4.2 4.2],[0 0],[1.6 1.3],'-','Color',[1 0.15 0.15],'LineWidth',3);
        plot3(ax,[4.2 4.2],[0 0],[0.7 0.2],'-','Color',[0.55 0.55 0.6],'LineWidth',3);
        plot3(ax,[5.8 5.8],[0 0],[1.6 1.4],'-','Color',[1 0.15 0.15],'LineWidth',3);
        plot3(ax,[5.8 5.8],[0 0],[0.5 0.2],'-','Color',[0.55 0.55 0.6],'LineWidth',3);
        plot3(ax,[4.2 5.8 3.8 2.2],[0 0 0 0],[1.6 1.6 1.6 1.6],'o','MarkerSize',6, ...
            'MarkerFaceColor',[0.8 0.85 0.9],'MarkerEdgeColor','none');

        % MPPT controller box
        drawBox(ax,[-1.0 0 1.7],[1.6 1.6 2.4],[0.72 0.75 0.8]);
        patch(ax,'XData',[-1.55 -0.45 -0.45 -1.55],'YData',-0.81*ones(1,4),'ZData',[1.55 1.55 2.55 2.55], ...
            'FaceColor',[0.02 0.08 0.12],'EdgeColor',C.acc,'LineWidth',1.5,'FaceLighting','none');
        h.scrLine = plot3(ax,NaN,NaN,NaN,'-','Color',[0.2 1 0.8],'LineWidth',1.6);
        h.scrTxt  = text(ax,-1.0,-0.83,1.68,'Pmax = 0 W','Color',[0.5 1 0.7],'FontSize',8, ...
            'FontWeight','bold','HorizontalAlignment','center','Clipping','off');
        plot3(ax,[-1.4 -1.0 -0.6],-0.82*ones(1,3),[1.15 1.15 1.15],'o','MarkerSize',7, ...
            'MarkerFaceColor',C.acc,'MarkerEdgeColor','k');
        lab3(ax,[-1.0 0 3.45],'MPPT Controller');

        % boost converter
        fx = [1.6 6.7 6.7 1.6 1.6]; fz = [0.05 0.05 2.55 2.55 0.05];
        plot3(ax,fx,zeros(1,5),fz,'--','Color',C.acc,'LineWidth',1.6);
        lab3(ax,[4.15 0 3.0],'Boost Converter');
        t = linspace(0,2*pi*6,240);
        plot3(ax,2.2+1.6*t/(2*pi*6),0.32*cos(t),1.6+0.32*sin(t),'-','Color',[0.95 0.5 0.2],'LineWidth',3.2);
        lab3(ax,[3.0 0 2.25],'L');
        drawCyl(ax,[5.0 0 1.6],0.8,0.16,'x',[0.12 0.12 0.15]);
        drawCyl(ax,[5.30 0 1.6],0.12,0.17,'x',[0.85 0.85 0.9]);
        lab3(ax,[5.0 0 2.1],'D');
        drawBox(ax,[4.2 0 1.0],[0.5 0.3 0.6],[0.82 0.82 0.86]);
        lab3(ax,[4.2 -0.3 0.5],'MOSFET');
        drawCyl(ax,[5.8 0 0.95],0.9,0.28,'z',[0.1 0.15 0.45]);
        lab3(ax,[5.8 0 2.1],'C');

        % load (bulb)
        drawCyl(ax,[9.6 0 0.75],0.7,0.35,'z',[0.8 0.82 0.88]);
        h.bulb = surf(ax,SPX*0.9+9.6,SPY*0.9,SPZ*0.9+2.0,'FaceColor',[0.35 0.38 0.45],'EdgeColor','none', ...
            'FaceAlpha',0.6,'FaceLighting','none');
        h.bulbGlow = gobjects(1,2);
        for k = 1:2
            h.bulbGlow(k) = surf(ax,SPX*(0.9+0.5*k)+9.6,SPY*(0.9+0.5*k),SPZ*(0.9+0.5*k)+2.0, ...
                'FaceColor',[1 0.85 0.3],'EdgeColor','none','FaceAlpha',0,'FaceLighting','none');
        end
        h.loadLbl = lab3(ax,[9.6 0 3.55],'Load');

        % current pulses
        h.pulse = plot3(ax,NaN,NaN,NaN,'o','MarkerSize',6,'MarkerFaceColor',[1 0.95 0.3],'MarkerEdgeColor','none');
    end

    function updateScene(U,cd,Pm,Vv,Pv,Pdel,Pl)
        [X,Y,Z,Cn,u,v] = panelGeom(U.tilt,U.pazi);
        br = 0.35+0.65*min(cd.Geff/1000,1);
        set(h.panel,'XData',X,'YData',Y,'ZData',Z,'CData',min(h.baseC*br,1));
        cor = @(a,b) Cn + a*PW/2*u + b*PH/2*v;
        cc = [-1 -1; 1 -1; 1 1; -1 1; -1 -1];
        FR = zeros(5,3);
        for k = 1:5, FR(k,:) = cor(cc(k,1),cc(k,2)); end
        set(h.frame,'XData',FR(:,1),'YData',FR(:,2),'ZData',FR(:,3));
        lp = [-0.7 -1; 0.7 -1; -0.7 1; 0.7 1];
        for k = 1:4
            p = cor(lp(k,1),lp(k,2));
            set(h.legs(k),'XData',[p(1) p(1)],'YData',[p(2) p(2)],'ZData',[p(3) 0]);
        end

        % sun
        sv = cd.s; sunPos = Cn + 12*sv; st.sunPos = sunPos;
        setSphere(h.sunCore,sunPos,1.0);
        sc = min(U.sun/1000,1.2);
        rr = [1.45 2.0 2.7];
        for k = 1:3
            setSphere(h.glow(k),sunPos,rr(k));
            set(h.glow(k),'FaceAlpha',min(0.28/k*sc,0.5));
        end
        set(h.light,'Position',sv);
        if ishandle(h.rays), delete(h.rays); end
        h.rays = [];
        if U.sun > 20
            P = zeros(6,3); q = 0;
            for a = [-0.6 0 0.6]
                for b = [-0.5 0.5]
                    q = q+1; P(q,:) = cor(a,b);
                end
            end
            dv = P - sunPos; dv = dv./sqrt(sum(dv.^2,2));
            S0 = sunPos + 1.6*dv; VV = P - S0;
            if dot(cd.s,cd.n) > 0, rc = [1 0.88 0.2]; else, rc = [0.55 0.35 0.1]; end
            h.rays = quiver3(h.ax,S0(:,1),S0(:,2),S0(:,3),VV(:,1),VV(:,2),VV(:,3),0, ...
                'Color',rc,'LineWidth',0.8+2.2*min(sc,1.2),'MaxHeadSize',0.35);
        end

        % wires
        Pb = Cn - v*PH/2; Pn = Pb + 0.5*u;
        redIn = [Pb; Pb(1) Pb(2) 0.35; -2.6 0 0.35; -2.6 0 1.0; -1.8 0 1.0];
        rA = [redIn; -0.2 0 1.0; 0.8 0 1.0; 0.8 0 1.6; 2.2 0 1.6];
        set(h.redA,'XData',rA(:,1),'YData',rA(:,2),'ZData',rA(:,3));
        nA = [Pn; Pn(1) Pn(2) 0.2; -2.2 0.4 0.2; -2.2 0.4 0.6; -1.8 0.4 0.6];
        set(h.negA,'XData',nA(:,1),'YData',nA(:,2),'ZData',nA(:,3));
        pth = [redIn; -0.2 0 1.0; 0.8 0 1.0; 0.8 0 1.6; 2.0 0 1.6; 3.8 0 1.6; 5.8 0 1.6; ...
               8.2 0 1.6; 8.2 0 0.8; 9.2 0 0.8];
        st.path = pth;
        st.cl = [0; cumsum(sqrt(sum(diff(pth).^2,2)))];

        % MPPT screen
        k2 = 1:8:numel(Vv);
        set(h.scrLine,'XData',-1.55+1.1*Vv(k2)/Vv(end),'YData',-0.83*ones(numel(k2),1), ...
            'ZData',1.78+0.7*Pv(k2)/max(max(Pv),1));
        set(h.scrTxt,'String',sprintf('Pmax = %.0f W',Pm));

        % bulb
        b = st.bulb;
        set(h.bulb,'FaceColor',(1-b)*[0.35 0.38 0.45]+b*[1 0.88 0.4],'FaceAlpha',0.55+0.4*b);
        set(h.bulbGlow(1),'FaceAlpha',0.20*b); set(h.bulbGlow(2),'FaceAlpha',0.09*b);
        set(h.loadLbl,'String',sprintf('Load  %.2f kW',Pdel/1000));
    end

    function tick(~,~)
        if ~ishandle(fig), return; end
        try
            tcount = tcount+1;
            if st.speed > 0 && ~isempty(st.path)
                phase = mod(phase+st.speed,1);
                sp = mod((0:15)'/16+phase,1)*st.cl(end);
                pts = interp1(st.cl,st.path,sp);
                set(h.pulse,'XData',pts(:,1),'YData',pts(:,2),'ZData',pts(:,3));
            else
                set(h.pulse,'XData',NaN,'YData',NaN,'ZData',NaN);
            end
            pf = 1+0.05*sin(tcount/5);
            setSphere(h.glow(1),st.sunPos,1.45*pf);
            drawnow limitrate;
        catch
        end
    end

    function setSphere(hs,c,r)
        set(hs,'XData',SPX*r+c(1),'YData',SPY*r+c(2),'ZData',SPZ*r+c(3));
    end

    function [X,Y,Z,Cn,u,v] = panelGeom(tilt,pazi)
        u = [cosd(pazi), -sind(pazi), 0];
        v = [sind(pazi)*cosd(tilt), cosd(pazi)*cosd(tilt), sind(tilt)];
        Cn = [PXC, 0, 1.0+PH/2*sind(tilt)];
        [Um,Vm] = meshgrid(linspace(-PW/2,PW/2,NX+1),linspace(-PH/2,PH/2,NY+1));
        X = Cn(1)+Um*u(1)+Vm*v(1);
        Y = Cn(2)+Um*u(2)+Vm*v(2);
        Z = Cn(3)+Um*u(3)+Vm*v(3);
    end

%% ======================================================================
%  NESTED: MAIN UPDATE
%% ======================================================================
    function updateAll(~,~)
        if busy || ~ishandle(fig), return; end
        busy = true; guard = onCleanup(@() setBusy(false)); %#ok<NASGU>
        U = readUI(); par = DB(U.pidx);
        cd = conditions(U);
        Ns = U.Ns; Np = U.Np;
        [Pm,Vm,Im] = mppGS(cd.Geff,cd.Tc,par,Ns,Np);

        Vmax = 1.18*Ns*par.Voc; Vv = linspace(0,Vmax,400)';
        Iv = arrayI(Vv,cd.Geff,cd.Tc,par,Ns,Np); Pv = Vv.*Iv;

        % curve family
        if ~isempty(h.fam), delete(h.fam(ishandle(h.fam))); end
        if U.fam == 1
            Gs = [200 400 600 800 1000 1200]; Ts = cd.Tc*ones(size(Gs));
        else
            Ts = [0 25 50 75]; Gs = cd.Geff*ones(size(Ts));
        end
        cols = cool(numel(Gs)); hf = []; hfp = []; labs = cell(1,numel(Gs));
        ym = max(Iv); pm = max(Pv);
        for k = 1:numel(Gs)
            Ik = arrayI(Vv,Gs(k),Ts(k),par,Ns,Np);
            hf(end+1)  = plot(h.axIV,Vv,Ik,'Color',cols(k,:)*0.85,'LineWidth',1);        %#ok<AGROW>
            hfp(end+1) = plot(h.axPV,Vv,Vv.*Ik,'Color',cols(k,:)*0.85,'LineWidth',1);    %#ok<AGROW>
            ym = max(ym,max(Ik)); pm = max(pm,max(Vv.*Ik));
            if U.fam == 1, labs{k} = sprintf('%d W/m2',Gs(k)); else, labs{k} = sprintf('%d C',Ts(k)); end
        end
        h.fam = [hf hfp];
        set(h.ivNow,'XData',Vv,'YData',Iv); set(h.pvNow,'XData',Vv,'YData',Pv);
        set(h.mppIV,'XData',Vm,'YData',Im); set(h.mppPV,'XData',Vm,'YData',Pm);
        set([h.opIV h.opPV h.trailIV h.trailPV],'XData',NaN,'YData',NaN);
        set(h.opIV,'XData',Vm,'YData',Im); set(h.opPV,'XData',Vm,'YData',Pm);
        uistack(h.ivNow,'top'); uistack(h.pvNow,'top'); uistack(h.mppIV,'top'); uistack(h.mppPV,'top');
        uistack(h.opIV,'top'); uistack(h.opPV,'top');
        xlim(h.axIV,[0 Vmax]); ylim(h.axIV,[0 max(1.1*ym,0.5)]);
        xlim(h.axPV,[0 Vmax]); ylim(h.axPV,[0 max(1.15*pm,10)]);
        try
            legend(h.axIV,[hf h.ivNow],[labs {'current'}],'Location','southwest', ...
                'TextColor',C.fg,'Color',[0.05 0.08 0.12],'FontSize',7);
        catch
        end
        set(h.trkTxt,'String','');

        % converter + KPIs
        Isc = Iv(1); idx = find(Iv > 1e-3*max(Iv(1),1e-9),1,'last'); if isempty(idx), idx = 1; end
        Voc = Vv(idx); FF = Pm/max(Voc*Isc,1e-9);
        [Pout,D,eta,okc] = boostConv(Vm,Im,U.Vbus,U.fsw);
        Pl = U.Pload; Pdel = min(Pout,Pl);
        kp = {};
        kp{end+1} = sprintf(' PANEL  : %s',par.name);
        kp{end+1} = sprintf(' ARRAY  : %d x %d modules = %.2f kWp',Ns,Np,Ns*Np*par.Pmax/1000);
        kp{end+1} = sprintf(' SUN    : %.0f W/m2   incidence %.1f deg   Geff %.0f W/m2',U.sun,cd.inc,cd.Geff);
        kp{end+1} = sprintf(' CELL T : %.1f C   (ambient %.0f C)',cd.Tc,U.Tamb);
        kp{end+1} = ' --------------------------------------------------';
        kp{end+1} = sprintf(' Pmpp   : %.1f W   Vmp %.1f V   Imp %.2f A',Pm,Vm,Im);
        kp{end+1} = sprintf(' Voc/Isc: %.1f V / %.2f A     FF = %.3f',Voc,Isc,FF);
        kp{end+1} = sprintf(' MPPT   : %s',algoNames{U.algo});
        if okc
            kp{end+1} = sprintf(' BOOST  : %.0f V -> %.0f V   duty D = %.3f',Vm,U.Vbus,D);
            kp{end+1} = sprintf(' EFF    : converter %.2f %%   Pout %.1f W',100*eta,Pout);
            Lm = Vm*D/(0.2*Im*U.fsw*1e3)*1e3; Cu = (Pm/U.Vbus)*D/(0.01*U.Vbus*U.fsw*1e3)*1e6;
            kp{end+1} = sprintf(' DESIGN : L >= %.2f mH (20%% ripple)  C >= %.0f uF (1%%)',Lm,Cu);
            if Pout >= Pl
                kp{end+1} = sprintf(' LOAD   : %.0f W fully supplied, surplus %.0f W',Pl,Pout-Pl);
            else
                kp{end+1} = sprintf(' LOAD   : %.0f W demanded, only %.0f W available (%.0f %%)',Pl,Pout,100*Pout/max(Pl,1));
            end
        else
            kp{end+1} = ' !! BOOST CANNOT OPERATE: DC bus must be above array Vmp.';
            kp{end+1} = sprintf('    Vmp = %.0f V, Vbus = %.0f V  -> raise Vbus or reduce Ns.',Vm,U.Vbus);
            kp{end+1} = sprintf(' LOAD   : %.0f W demanded, 0 W delivered',Pl);
        end
        set(h.kpi,'String',kp);

        st.bulb = min(Pdel/max(Pl,1),1)*(Pm > 0);
        if okc && Pm > 0
            st.speed = 0.006+0.018*min(Im/(Np*par.Isc),1.3);
        else
            st.speed = 0;
        end
        updateScene(U,cd,Pm,Vv,Pv,Pdel,Pl);
        drawnow limitrate;
    end

    function setBusy(v), busy = v; end

%% ======================================================================
%  NESTED: LIVE MPPT TRACKING ANIMATION
%% ======================================================================
    function runTrack(~,~)
        if animRun, animRun = false; return; end
        U = readUI(); par = DB(U.pidx); cd = conditions(U);
        if cd.Geff <= 5
            msgbox('Sun intensity / incidence is too low for tracking.','MPPT'); return;
        end
        updateAll([],[]);
        [~,~,~,Vh,Ph] = trackMPP(cd.Geff,cd.Tc,par,U.Ns,U.Np,U.algo,U.dvp);
        Ih = Ph./Vh;
        animRun = true; set(h.btnTrk,'String','|| STOP tracking');
        for k = 1:size(Vh,1)
            if ~animRun || ~ishandle(fig), break; end
            set(h.opIV,'XData',Vh(k),'YData',Ih(k)); set(h.opPV,'XData',Vh(k),'YData',Ph(k));
            set(h.trailIV,'XData',Vh(1:k),'YData',Ih(1:k)); set(h.trailPV,'XData',Vh(1:k),'YData',Ph(1:k));
            set(h.trkTxt,'String',sprintf('step %3d  V=%.1f V  P=%.0f W  D=%.3f',k,Vh(k),Ph(k),1-Vh(k)/U.Vbus));
            pause(0.035);
        end
        if ishandle(fig)
            animRun = false; set(h.btnTrk,'String','>> RUN live MPPT tracking');
        end
    end

%% ======================================================================
%  NESTED: LONG-TERM SIMULATION  (24 h / 1 month / 1 year)
%% ======================================================================
    function runLong(mode)
        animRun = false;
        U = readUI(); par = DB(U.pidx);
        switch mode
            case 1, nD = 1;   dt = 5;  ttl = '24 hours';
            case 2, nD = 30;  dt = 15; ttl = '1 month (30 days)';
            otherwise, nD = 365; dt = 60; ttl = '1 year';
        end
        startDay = cumDays(U.month)+1;
        hb = waitbar(0.05,'Building sun and weather model ...','Name','PV Simulation');
        guard = onCleanup(@() closeIf(hb)); %#ok<NASGU>

        [tH,G,Tamb,~,hod] = makeProfile(startDay,nD,dt,U.lat,U.tilt,U.pazi,U.clr,U.cld,U.Tm,U.Ta);
        Tc = Tamb+(45-20)/800*G;
        N = numel(G); dH = dt/60;

        waitbar(0.20,hb,'Running MPPT algorithm on every time step ...');
        [Vav,Iav,Pav] = trackMPP(G,Tc,par,U.Ns,U.Np,U.algo,U.dvp);
        waitbar(0.55,hb,'Computing ideal MPP reference ...');
        Pm = mppGS(G,Tc,par,U.Ns,U.Np);
        [Pgen,~,~,okc] = boostConv(Vav,Iav,U.Vbus,U.fsw);

        waitbar(0.80,hb,'Load and battery balance ...');
        Pload = U.Pload*loadFactor(hod,U.lprof);
        Cb = U.Cb; s0 = 0.5*Cb; eC = 0.95; eD = 0.95;
        soc = zeros(N,1); served = zeros(N,1); curt = zeros(N,1); unmet = zeros(N,1);
        for i = 1:N
            sur = Pgen(i)-Pload(i);
            if sur >= 0
                ch = min(sur,max(Cb-s0,0)*1000/(dH*eC));
                s0 = s0+ch*eC*dH/1000;
                served(i) = Pload(i); curt(i) = sur-ch;
            else
                de = -sur; dis = min(de,s0*1000*eD/dH);
                s0 = s0-dis/eD*dH/1000;
                served(i) = Pgen(i)+dis; unmet(i) = de-dis;
            end
            soc(i) = s0;
        end

        % statistics
        Eav = sum(Pm)*dH/1000;     Egen = sum(Pgen)*dH/1000;  Eld = sum(Pload)*dH/1000;
        Esrv = sum(served)*dH/1000; Ecu = sum(curt)*dH/1000;   Eun = sum(unmet)*dH/1000;
        Hpoa = sum(G)*dH/1000;     Pr = U.Ns*U.Np*par.Pmax/1000;
        PR = 100*Egen/max(Hpoa*Pr,1e-9); CF = 100*Egen/max(Pr*N*dH,1e-9);
        trk = 100*sum(Pav)/max(sum(Pm),1e-9); cnv = 100*sum(Pgen)/max(sum(Vav.*Iav),1e-9);
        ss = 100*(1-Eun/max(Eld,1e-9));
        day = G > 5; infeas = 100*sum(~okc & day)/max(sum(day),1);

        kp = {};
        kp{end+1} = sprintf('PERIOD            : %s',ttl);
        kp{end+1} = sprintf('ARRAY             : %dx%d %s',U.Ns,U.Np,par.name(1:min(end,22)));
        kp{end+1} = sprintf('RATED POWER       : %.2f kWp',Pr);
        kp{end+1} = sprintf('IRRADIATION (POA) : %.1f kWh/m2',Hpoa);
        kp{end+1} = sprintf('MPP AVAILABLE     : %.1f kWh',Eav);
        kp{end+1} = sprintf('GENERATED (bus)   : %.1f kWh',Egen);
        kp{end+1} = sprintf('LOAD DEMAND       : %.1f kWh',Eld);
        kp{end+1} = sprintf('LOAD SERVED       : %.1f kWh',Esrv);
        kp{end+1} = sprintf('CURTAILED         : %.1f kWh',Ecu);
        kp{end+1} = sprintf('UNMET LOAD        : %.1f kWh',Eun);
        kp{end+1} = sprintf('SELF-SUFFICIENCY  : %.1f %%',ss);
        kp{end+1} = sprintf('MPPT EFFICIENCY   : %.2f %%',trk);
        kp{end+1} = sprintf('CONVERTER EFF.    : %.2f %%',cnv);
        kp{end+1} = sprintf('PERFORMANCE RATIO : %.1f %%',PR);
        kp{end+1} = sprintf('CAPACITY FACTOR   : %.1f %%',CF);
        kp{end+1} = sprintf('PEAK POWER        : %.2f kW',max(Pgen)/1000);
        kp{end+1} = sprintf('CO2 AVOIDED (~)   : %.0f kg  (0.4 kg/kWh)',0.4*Esrv);
        if infeas > 1
            kp{end+1} = sprintf('!! Boost infeasible in %.0f %% of daylight steps (Vbus vs Vmp)',infeas);
        end

        t0 = datetime(2023,1,1)+days(startDay-1);
        R.t = t0+hours(tH); R.tH = tH; R.hod = hod; R.G = G; R.Tc = Tc; R.Tamb = Tamb;
        R.Pm = Pm; R.Pgen = Pgen; R.Pload = Pload; R.served = served; R.soc = soc;
        R.nD = nD; R.dt = dt; R.dH = dH; R.Cb = Cb; R.ttl = ttl; R.kp = kp;
        R.vals = [Eav Egen Esrv Ecu Eun];
        waitbar(1,hb,'Done');
        R.fig = showResults(R);
        R.tbl = table(R.t,G,Tamb,Tc,Pm,Pgen,Pload,served,soc, ...
            'VariableNames',{'Time','POA_Wm2','T_amb_C','T_cell_C','P_MPP_W','P_bus_W','P_load_W','P_served_W','Battery_kWh'});
        lastRun = R;
    end

    function f2 = showResults(R)
        f2 = figure('Name',['PV Simulation - ' R.ttl],'NumberTitle','off','Color',C.bg, ...
            'Units','normalized','Position',[0.05 0.06 0.9 0.86],'InvertHardcopy','off');
        colormap(f2,hot(256));
        a1 = subplot(2,3,1,'Parent',f2); styleAx(a1); hold(a1,'on');
        plot(a1,R.t,R.Pgen/1000,'Color',C.warm,'LineWidth',1.2);
        plot(a1,R.t,R.Pload/1000,'Color',C.acc,'LineWidth',1.2);
        title(a1,'PV power delivered to DC bus vs load','Color',C.fg); ylabel(a1,'kW','Color',C.fg);
        legCol(a1,{'PV to bus','Load'});

        a2 = subplot(2,3,2,'Parent',f2); styleAx(a2); hold(a2,'on');
        if R.Cb > 0
            plot(a2,R.t,R.soc/R.Cb*100,'Color',[0.2 0.95 0.55],'LineWidth',1.4);
            ylim(a2,[0 100]); ylabel(a2,'State of charge (%)','Color',C.fg);
            title(a2,sprintf('Battery state of charge (%.0f kWh)',R.Cb),'Color',C.fg);
        else
            title(a2,'Battery','Color',C.fg);
            text(a2,0.5,0.5,'No battery installed','Units','normalized','HorizontalAlignment','center','Color',C.fg);
        end

        a3 = subplot(2,3,3,'Parent',f2); styleAx(a3); hold(a3,'on');
        if R.nD == 1
            yyaxis(a3,'left'); plot(a3,R.t,R.G,'Color',C.warm,'LineWidth',1.4);
            ylabel(a3,'POA irradiance (W/m2)','Color',C.warm); set(a3,'YColor',C.warm);
            yyaxis(a3,'right'); plot(a3,R.t,R.Tc,'Color',C.red,'LineWidth',1.4);
            ylabel(a3,'Cell temperature (C)','Color',C.red); set(a3,'YColor',C.red);
            title(a3,'Irradiance and cell temperature','Color',C.fg);
        else
            spd = 24*60/R.dt;
            imagesc(a3,1:R.nD,(0:spd-1)*R.dt/60,reshape(R.Pgen/1000,spd,R.nD));
            set(a3,'YDir','normal'); xlabel(a3,'Day of run','Color',C.fg); ylabel(a3,'Hour of day','Color',C.fg);
            cb = colorbar(a3); set(cb,'Color',C.fg); ylabel(cb,'kW');
            title(a3,'Power heat-map (hour x day)','Color',C.fg);
        end

        a4 = subplot(2,3,4,'Parent',f2); styleAx(a4); hold(a4,'on');
        switch R.nD
            case 1,  grp = floor(R.hod)+1; ng = 24; xl = 'Hour of day';
            case 30, grp = floor(R.tH/24)+1; ng = 30; xl = 'Day';
            otherwise
                [~,mm,~] = ymd(R.t); grp = double(mm); ng = 12; xl = 'Month';
        end
        Eg = accumarray(grp(:),R.Pgen(:),[ng 1])*R.dH/1000;
        El = accumarray(grp(:),R.Pload(:),[ng 1])*R.dH/1000;
        bb = bar(a4,[Eg El],'grouped'); bb(1).FaceColor = C.warm; bb(2).FaceColor = C.acc;
        xlabel(a4,xl,'Color',C.fg); ylabel(a4,'Energy (kWh)','Color',C.fg);
        title(a4,'Energy: generated vs demanded','Color',C.fg);
        if ng == 12, set(a4,'XTick',1:12,'XTickLabel',mn); end
        legCol(a4,{'Generated','Load'});

        a5 = subplot(2,3,5,'Parent',f2); styleAx(a5); hold(a5,'on');
        b5 = bar(a5,R.vals); b5.FaceColor = 'flat';
        b5.CData = [1 0.72 0.12; 0.95 0.5 0.15; 0.2 0.9 0.5; 0.6 0.6 0.9; 1 0.25 0.2];
        set(a5,'XTick',1:5,'XTickLabel',{'MPP avail.','To bus','Served','Curtailed','Unmet'},'XTickLabelRotation',20);
        for k = 1:5
            text(a5,k,R.vals(k),sprintf('%.1f',R.vals(k)),'HorizontalAlignment','center', ...
                'VerticalAlignment','bottom','Color',C.fg,'FontSize',9);
        end
        ylabel(a5,'kWh','Color',C.fg); title(a5,'Energy balance','Color',C.fg);

        a6 = subplot(2,3,6,'Parent',f2); set(a6,'Visible','off');
        text(a6,0,1,R.kp,'Units','normalized','VerticalAlignment','top','Color',[0.7 1 0.85], ...
            'FontName','Consolas','FontSize',9,'Interpreter','none');
    end

    function legCol(ax,items)
        try
            legend(ax,items,'TextColor',C.fg,'Color',[0.05 0.08 0.12],'Location','best');
        catch
            legend(ax,items);
        end
    end

    function exportReport(~,~)
        if isempty(lastRun)
            warndlg('Run a simulation first (24 h / month / year).','Export'); return;
        end
        d = uigetdir(pwd,'Select folder for the report');
        if isequal(d,0), return; end
        stamp = datestr(now,'yyyymmdd_HHMMSS');
        writetable(lastRun.tbl,fullfile(d,['PV_timeseries_' stamp '.csv']));
        fid = fopen(fullfile(d,['PV_summary_' stamp '.txt']),'w');
        fprintf(fid,'%s\n',lastRun.kp{:}); fclose(fid);
        if ishandle(lastRun.fig)
            saveas(lastRun.fig,fullfile(d,['PV_results_' stamp '.png']));
        end
        msgbox(['Report saved in: ' d],'Export');
    end

    function onClose(~,~)
        animRun = false;
        try
            if ~isempty(tmr) && isvalid(tmr), stop(tmr); delete(tmr); end
        catch
        end
        delete(fig);
    end

end   % ======================= end of main function =======================

%% ======================================================================
%  LOCAL FUNCTIONS (pure numerics + drawing helpers)
%% ======================================================================
function P = panelDB()
% name, Pmax, Isc, Voc, Vmp, Imp, Ncs, ki(A/C), kv(V/C), n, Rs, Rsh
k = 1.380649e-23; q = 1.602176634e-19;
d = { ...
 'Generic 200 W (Fig.1 data)',            200, 8.21, 32.9, 26.3, 7.60, 54, 3.18e-3, -0.123, 1.3417, 0.2172, 951.9317; ...
 'Trina TSM-250PA05.08 250 W (Fig.2)',    250, 8.74, 37.6, 30.7, 8.15, 60, 4.4e-3,  -0.120, 1.30,   0.28,   400; ...
 'Poly 320 W (72 cells)',                 320, 9.05, 45.5, 36.8, 8.70, 72, 4.5e-3,  -0.141, 1.25,   0.25,   500; ...
 'Mono 400 W (72 cells)',                 400, 10.4, 49.5, 41.2, 9.71, 72, 5.2e-3,  -0.134, 1.15,   0.30,   800};
for i = 1:size(d,1)
    p.name = d{i,1}; p.Pmax = d{i,2}; p.Isc = d{i,3}; p.Voc = d{i,4}; p.Vmp = d{i,5};
    p.Imp = d{i,6}; p.Ncs = d{i,7}; p.ki = d{i,8}; p.kv = d{i,9};
    p.n = d{i,10}; p.Rs = d{i,11}; p.Rsh = d{i,12};
    a = p.n*p.Ncs*k*298.15/q;
    p.Iph = p.Isc*(p.Rsh+p.Rs)/p.Rsh;
    p.I0  = (p.Iph-p.Voc/p.Rsh)/(exp(p.Voc/a)-1);
    p.Eg  = 1.12;
    P(i) = p; %#ok<AGROW>
end
end

function I = modI(Vm,G,T,p)
% single-diode module current, vectorised Newton solver
kB = 1.380649e-23; q = 1.602176634e-19;
Tk = T+273.15;
a  = p.n*p.Ncs*kB*Tk/q;
Iph = max(p.Iph+p.ki*(T-25),0).*G/1000;
I0  = p.I0*(Tk/298.15).^3.*exp((q*p.Eg/(p.n*kB))*(1/298.15-1./Tk));
Rsh = p.Rsh*1000./max(G,10);
I  = Iph+zeros(size(Vm+G+T));
Vm = Vm+zeros(size(I));
for it = 1:45
    e  = exp(min((Vm+I*p.Rs)./a,80));
    f  = Iph-I0.*(e-1)-(Vm+I*p.Rs)./Rsh-I;
    df = -I0.*e*p.Rs./a-p.Rs./Rsh-1;
    I  = I-f./df;
end
I = max(I,0);
end

function I = arrayI(V,G,T,par,Ns,Np)
I = Np*modI(V/Ns,G,T,par);
end

function [Pm,Vm,Im] = mppGS(G,T,par,Ns,Np)
% exact maximum power point by vectorised golden-section search
G = G(:); T = T(:)+zeros(size(G)); N = numel(G);
Pm = zeros(N,1); Vm = Pm; Im = Pm;
ok = G > 5; if ~any(ok), return; end
g = G(ok); t = T(ok);
a = zeros(size(g)); b = 1.2*Ns*par.Voc*ones(size(g));
gr = (sqrt(5)-1)/2;
c = b-gr*(b-a); d = a+gr*(b-a);
for k = 1:32
    Pc = c.*arrayI(c,g,t,par,Ns,Np); Pd = d.*arrayI(d,g,t,par,Ns,Np);
    left = Pc > Pd;
    b(left) = d(left); a(~left) = c(~left);
    c = b-gr*(b-a); d = a+gr*(b-a);
end
v = (a+b)/2; i = arrayI(v,g,t,par,Ns,Np);
Vm(ok) = v; Im(ok) = i; Pm(ok) = v.*i;
end

function [Vav,Iav,Pav,Vh,Ph] = trackMPP(G,T,par,Ns,Np,algo,dvPct)
% Vectorised MPPT: runs the chosen algorithm for every time step simultaneously.
G = G(:); T = T(:)+zeros(size(G)); N = numel(G);
Vav = zeros(N,1); Iav = Vav; Pav = Vav; Vh = []; Ph = [];
ok = G > 5; if ~any(ok), return; end
g = G(ok); t = T(ok); n = numel(g);
Vocn = Ns*par.Voc; dv = dvPct/100*Vocn; vmin = 0.05*Vocn; vmax = 1.15*Vocn;
V = 0.70*Vocn*ones(n,1); Vp = V-dv;
I = arrayI(V,g,t,par,Ns,Np); Ip = arrayI(Vp,g,t,par,Ns,Np);
P = V.*I; Pp = Vp.*Ip; dirn = ones(n,1);
nIt = 150; nAvg = 40; sV = zeros(n,1); sI = sV; sP = sV;
if nargout > 3, Vh = zeros(nIt,n); Ph = zeros(nIt,n); end
for k = 1:nIt
    switch algo
        case 1                                   % classic P&O
            Vn = min(max(V+dirn*dv,vmin),vmax);
        case 2                                   % variable-step (differential) P&O
            dVv = V-Vp; dVv(abs(dVv) < 1e-9) = 1e-9;
            sl = (P-Pp)./dVv;
            sg = sign(sl); sg(sg == 0) = 1;
            gk = abs(sl).*Vocn./max(P,1);
            stp = dv*min(max(2*gk,0.15),4);
            Vn = min(max(V+sg.*stp,vmin),vmax);
        otherwise                                % incremental conductance
            dVv = V-Vp; z = abs(dVv) < 1e-9; dVv(z) = 1e-9;
            err = (I-Ip)./dVv+I./max(V,1e-3);
            err(z) = 0;
            tol = 2e-3*I./max(V,1e-3);
            Vn = V+dv*((err > tol)-(err < -tol));
            Vn = min(max(Vn,vmin),vmax);
    end
    In = arrayI(Vn,g,t,par,Ns,Np); Pn = Vn.*In;
    if algo == 1
        fl = Pn < P; dirn(fl) = -dirn(fl);
    end
    Vp = V; Ip = I; Pp = P; V = Vn; I = In; P = Pn;
    if k > nIt-nAvg, sV = sV+V; sI = sI+I; sP = sP+P; end
    if nargout > 3, Vh(k,:) = V'; Ph(k,:) = P'; end
end
Vav(ok) = sV/nAvg; Iav(ok) = sI/nAvg; Pav(ok) = sP/nAvg;
end

function [Pout,D,eta,ok] = boostConv(Vin,Iin,Vbus,fsw)
% boost converter loss model (conduction, diode, switching, controller)
D  = 1-Vin./Vbus;
ok = (D >= 0.02) & (D <= 0.95) & (Iin > 0);
RL = 0.025; Rds = 0.03; Vf = 0.7; tsw = 80e-9;
Pin  = Vin.*Iin;
loss = Iin.^2.*(RL+D.*Rds)+Vf*Iin.*(1-D)+0.5*Vbus.*Iin*tsw*fsw*1e3+5;
Pout = max(Pin-loss,0).*ok;
eta  = Pout./max(Pin,1e-9);
end

function cd = conditions(U)
cd.s = sunVec(U.elev,U.sazi);
cd.n = panelNrm(U.tilt,U.pazi);
dp = dot(cd.s,cd.n);
cd.inc = acosd(min(max(dp,-1),1));
cd.Geff = U.sun*(max(dp,0)+0.08*(1+cosd(U.tilt))/2);
cd.Tc = U.Tamb+(45-20)/800*cd.Geff;
end

function s = sunVec(el,az)
% x east, y north, z up ; azimuth from south, positive towards west
s = [-sind(az)*cosd(el), -cosd(az)*cosd(el), sind(el)];
end

function n = panelNrm(tilt,pazi)
n = [-sind(pazi)*sind(tilt), -cosd(pazi)*sind(tilt), cosd(tilt)];
end

function [tH,G,Tamb,doy,hod] = makeProfile(startDay,nD,dt,lat,tilt,pazi,clr,cld,Tm,Ta)
N = nD*24*60/dt;
tH = (0:N-1)'*dt/60;
dayIdx = floor(tH/24)+1;
doy = mod(startDay-1+floor(tH/24),365)+1;
hod = mod(tH,24);
rs = RandStream('mt19937ar','Seed',7);
rd = rand(rs,nD,1); nd = randn(rs,nD,1);
kd = 1-cld*0.85*rd.^1.3;
kt = kd(dayIdx).*(1-0.35*cld*rand(rs,N,1));
G0 = solarPOA(doy,hod,lat,tilt,pazi,clr);
G = min(G0.*kt,1300);
sg = sign(lat); if sg == 0, sg = 1; end
Tmean = Tm+sg*Ta*sin(2*pi*(doy-105)/365)+1.5*nd(dayIdx);
Tamb = Tmean+6*(1-0.5*cld)*sin(2*pi*(hod-9)/24);
end

function G = solarPOA(doy,hod,lat,tilt,pazi,clr)
% clear-sky (Meinel) irradiance on a tilted plane
d = 23.45*sind(360*(284+doy)/365);
w = 15*(hod-12);
cz = sind(lat)*sind(d)+cosd(lat)*cosd(d).*cosd(w);
ci = sind(d).*sind(lat)*cosd(tilt) ...
   - sind(d).*cosd(lat)*sind(tilt)*cosd(pazi) ...
   + cosd(d).*cosd(lat)*cosd(tilt).*cosd(w) ...
   + cosd(d).*sind(lat)*sind(tilt)*cosd(pazi).*cosd(w) ...
   + cosd(d).*sind(tilt)*sind(pazi).*sind(w);
AM  = 1./max(cz,0.01);
DNI = clr*1353*0.7.^(AM.^0.678).*(cz > 0.01);
G = DNI.*max(ci,0)+0.1*DNI*(1+cosd(tilt))/2;
end

function f = loadFactor(hod,prof)
switch prof
    case 1
        f = ones(size(hod));
    case 2
        hh = [0 3 6 8 12 17 19 22 24]; ff = [0.5 0.4 0.7 1.0 0.9 1.1 1.8 1.2 0.5];
        f = interp1(hh,ff,hod)/mean(interp1(hh,ff,0:0.05:24));
    otherwise
        g = @(x) 0.2+1.6*(x >= 8 & x < 18);
        f = g(hod)/mean(g(0:0.05:24));
end
end

function v = numEdit(hh,def,lo,hi,isInt)
v = str2double(get(hh,'String'));
if isnan(v), v = def; end
v = min(max(v,lo),hi);
if isInt, v = round(v); end
set(hh,'String',num2str(v));
end

function closeIf(hh)
if ishandle(hh), delete(hh); end
end

function styleAx(ax)
set(ax,'Color',[0.04 0.06 0.10],'XColor',[0.75 0.85 0.95],'YColor',[0.75 0.85 0.95], ...
    'GridColor',[0.5 0.7 0.9],'GridAlpha',0.25,'FontSize',9,'Box','on','LineWidth',0.8);
grid(ax,'on');
end

function t = lab3(ax,pos,str)
t = text(ax,pos(1),pos(2),pos(3),str,'Color',[0.9 1 1],'BackgroundColor',[0.03 0.18 0.28], ...
    'EdgeColor',[0 0.85 1],'Margin',3,'FontSize',10,'FontWeight','bold', ...
    'HorizontalAlignment','center','Clipping','off');
end

function p = drawBox(ax,c,d,col)
x = c(1)+d(1)/2*[-1 1 1 -1 -1 1 1 -1];
y = c(2)+d(2)/2*[-1 -1 1 1 -1 -1 1 1];
z = c(3)+d(3)/2*[-1 -1 -1 -1 1 1 1 1];
F = [1 2 3 4; 5 6 7 8; 1 2 6 5; 2 3 7 6; 3 4 8 7; 4 1 5 8];
p = patch(ax,'Vertices',[x' y' z'],'Faces',F,'FaceColor',col,'EdgeColor',col*0.5, ...
    'FaceLighting','flat','AmbientStrength',0.55,'DiffuseStrength',0.7,'SpecularStrength',0.6);
end

function s = drawCyl(ax,c,len,r,dirn,col)
[X,Y,Z] = cylinder(r,24); Z = (Z-0.5)*len;
if dirn == 'x'
    XX = c(1)+Z; YY = c(2)+X; ZZ = c(3)+Y;
else
    XX = c(1)+X; YY = c(2)+Y; ZZ = c(3)+Z;
end
s = surf(ax,XX,YY,ZZ,'FaceColor',col,'EdgeColor','none','FaceLighting','gouraud', ...
    'AmbientStrength',0.5,'SpecularStrength',0.8);
end
