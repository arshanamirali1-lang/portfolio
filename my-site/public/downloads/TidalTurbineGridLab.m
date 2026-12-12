function TidalTurbineGridLab(varargin)
%TIDALTURBINEGRIDLAB  Grid-connected tidal turbine laboratory (Simulink + GUI)
%
%   Tidal stream turbine -> PMSG -> machine-side converter (MSC) -> DC link
%   (+ chopper) -> grid-side converter (GSC) -> L filter -> grid.
%
%   The Simulink model is generated automatically (averaged converter model,
%   dq frame) with a dark "control-room" canvas.  All figures, plots and the
%   GUI use a WHITE background.
%
%   USAGE
%       TidalTurbineGridLab            % open the GUI (recommended)
%       TidalTurbineGridLab('build')   % only (re)build and open the model
%       TidalTurbineGridLab('run')     % headless: build + simulate + report
%
%   REQUIREMENTS
%       MATLAB R2023b or newer (tested design target: R2025b), Simulink.
%       Only base Simulink blocks are used (no Simscape needed), so the
%       model is portable and simulates quickly.
%
%   MAIN FEATURES
%       * every physical / control / solver parameter editable in the GUI
%       * simulation duration, solver, max step, plot resolution, pacing
%         (simulation speed relative to wall clock)
%       * scenario library (spring/neap tide, gust, turbulence, voltage sag,
%         weak grid, reactive support) + parameter sweeps + self test
%       * 6 sets of white-background plots, KPIs, HTML/PDF/PNG/CSV/XLSX/MAT
%         reports
%       * full list of equations in the "Equations" tab and in the report
%
%   All files are written to the folder  TidalGridLab_Output  (next to this
%   file).  See equationsText() at the end of the file for all equations.

mode = 'gui';
if nargin >= 1, mode = lower(char(string(varargin{1}))); end

cfg.model = 'TidalTurbine_GridConnected';
here = fileparts(mfilename('fullpath'));
if isempty(here), here = pwd; end
cfg.outDir = fullfile(here,'TidalGridLab_Output');
if ~exist(cfg.outDir,'dir'), mkdir(cfg.outDir); end
addpath(cfg.outDir);

defs = paramDefs();
P    = defaultParams(defs);
SCN  = scenarioLibrary();
R    = [];
H    = struct();

switch mode
    case 'build'
        buildModel(cfg,P,@(m) fprintf('%s\n',m));
        open_system(cfg.model);
        return
    case 'run'
        R = simulateModel(cfg,P,@(m) fprintf('%s\n',m));
        printKPIs(R.K);
        hf = makeReport(cfg,R,@(m) fprintf('%s\n',m));
        web(hf,'-browser');
        return
    otherwise
        createGUI();
end

%% ======================================================================
%                              GUI (nested)
% =======================================================================
    function createGUI()
        navy = [0.04 0.10 0.22];
        fig = uifigure('Name','Tidal Turbine Grid Connection Lab', ...
            'Position',[30 30 1640 920],'Color','w');
        H.fig = fig;
        root = uigridlayout(fig,[4 1],'RowHeight',{58,42,'1x',26}, ...
            'Padding',[0 0 0 0],'RowSpacing',0,'BackgroundColor','w');

        % ---- header banner
        hp = uipanel(root,'BackgroundColor',navy,'BorderType','none');
        hg = uigridlayout(hp,[1 2],'ColumnWidth',{'1x',520}, ...
            'BackgroundColor',navy,'Padding',[14 6 14 6]);
        uilabel(hg,'Text','Tidal Turbine  >  PMSG  >  Back-to-Back Converter  >  Grid', ...
            'FontSize',21,'FontWeight','bold','FontColor','w');
        uilabel(hg,'Text',sprintf('MATLAB %s  |  Simulink averaged-model laboratory', ...
            version('-release')),'FontSize',12,'FontColor',[0.7 0.85 1], ...
            'HorizontalAlignment','right');

        % ---- toolbar
        tb = uigridlayout(root,[1 10],'BackgroundColor',[0.94 0.96 0.99], ...
            'Padding',[8 6 8 6],'ColumnSpacing',6);
        mkBtn(tb,'Build model',@(~,~) onBuild(),[0.10 0.40 0.70]);
        mkBtn(tb,'Open model',@(~,~) onOpen(),[0.10 0.40 0.70]);
        mkBtn(tb,'RUN SIMULATION',@(~,~) onRun(),[0.05 0.55 0.25]);
        mkBtn(tb,'Self test',@(~,~) onSelfTest(),[0.55 0.35 0.75]);
        mkBtn(tb,'HTML/PDF report',@(~,~) onReport(),[0.80 0.40 0.05]);
        mkBtn(tb,'Export figures',@(~,~) onExportFigs(),[0.80 0.40 0.05]);
        mkBtn(tb,'Export data',@(~,~) onExportData(),[0.80 0.40 0.05]);
        mkBtn(tb,'Save config',@(~,~) onSaveCfg(),[0.35 0.40 0.50]);
        mkBtn(tb,'Load config',@(~,~) onLoadCfg(),[0.35 0.40 0.50]);
        mkBtn(tb,'Defaults',@(~,~) onDefaults(),[0.70 0.15 0.20]);

        % ---- main area
        mainG = uigridlayout(root,[1 2],'ColumnWidth',{450,'1x'}, ...
            'BackgroundColor','w','Padding',[6 6 6 6]);
        H.ptabs = uitabgroup(mainG);
        buildParamTabs();
        H.rtabs = uitabgroup(mainG);
        buildResultTabs();

        H.status = uilabel(root,'Text','  Ready.','FontColor',[0.15 0.15 0.15], ...
            'BackgroundColor',[0.92 0.94 0.97]);
        logmsg('GUI started. Press "Build model" then "RUN SIMULATION".');
    end

    function b = mkBtn(parent,txt,cb,clr)
        b = uibutton(parent,'push','Text',txt,'ButtonPushedFcn',cb, ...
            'BackgroundColor',clr,'FontColor','w','FontWeight','bold','FontSize',12);
    end

    function buildParamTabs()
        groups = unique({defs.group},'stable');
        H.ctl = struct();
        for g = 1:numel(groups)
            tab = uitab(H.ptabs,'Title',groups{g},'BackgroundColor','w');
            idx = find(strcmp({defs.group},groups{g}));
            gl = uigridlayout(tab,[numel(idx) 3],'ColumnWidth',{200,110,70}, ...
                'RowHeight',repmat({26},1,numel(idx)),'Scrollable','on', ...
                'BackgroundColor','w','RowSpacing',4);
            for r = 1:numel(idx)
                d = defs(idx(r));
                lb = uilabel(gl,'Text',d.label,'FontSize',12);
                lb.Layout.Row = r; lb.Layout.Column = 1;
                if islogical(d.def)
                    h = uicheckbox(gl,'Text','','Value',d.def);
                elseif ischar(d.def)
                    h = uidropdown(gl,'Items',d.items,'Value',d.def);
                else
                    h = uieditfield(gl,'numeric','Value',d.def, ...
                        'Limits',[d.lo d.hi],'ValueDisplayFormat','%.6g');
                end
                h.Layout.Row = r; h.Layout.Column = 2;
                h.Tooltip = sprintf('%s  [%s]   range: %g ... %g',d.label,d.unit,d.lo,d.hi);
                H.ctl.(d.name) = h;
                ul = uilabel(gl,'Text',d.unit,'FontColor',[0.4 0.4 0.4]);
                ul.Layout.Row = r; ul.Layout.Column = 3;
            end
        end
    end

    function buildResultTabs()
        % ---------------- Results tab
        t1 = uitab(H.rtabs,'Title','Results','BackgroundColor','w');
        g = uigridlayout(t1,[2 1],'RowHeight',{32,'1x'},'BackgroundColor','w', ...
            'Padding',[4 4 4 4]);
        top = uigridlayout(g,[1 3],'ColumnWidth',{80,320,'1x'}, ...
            'BackgroundColor','w','Padding',[0 0 0 0]);
        uilabel(top,'Text','Plot set:','FontWeight','bold');
        sets = plotSetNames();
        H.setDD = uidropdown(top,'Items',sets,'ItemsData',1:numel(sets),'Value',1, ...
            'ValueChangedFcn',@(~,~) refreshPlots());
        uilabel(top,'Text','   (all axes use a white background)','FontColor',[0.4 0.4 0.4]);
        ag = uigridlayout(g,[3 2],'BackgroundColor','w','Padding',[0 0 0 0]);
        for k = 1:6
            H.ax(k) = uiaxes(ag);
            styleAx(H.ax(k));
        end

        % ---------------- KPI tab
        t2 = uitab(H.rtabs,'Title','KPIs','BackgroundColor','w');
        g2 = uigridlayout(t2,[1 1],'BackgroundColor','w');
        H.kpiTbl = uitable(g2,'ColumnName',{'Indicator','Value','Unit'}, ...
            'ColumnWidth',{380,140,90},'FontSize',13,'RowStriping','on');

        % ---------------- Experiments tab
        t3 = uitab(H.rtabs,'Title','Experiments','BackgroundColor','w');
        g3 = uigridlayout(t3,[1 2],'ColumnWidth',{340,'1x'},'BackgroundColor','w');
        cp = uipanel(g3,'Title','Experiment control','BackgroundColor','w','FontWeight','bold');
        cg = uigridlayout(cp,[11 2],'RowHeight',{22,170,30,26,26,26,26,26,26,34,'1x'}, ...
            'ColumnWidth',{110,'1x'},'BackgroundColor','w','RowSpacing',5);
        l1 = uilabel(cg,'Text','Scenario library (multi-select)','FontWeight','bold');
        l1.Layout.Row = 1; l1.Layout.Column = [1 2];
        H.lstScn = uilistbox(cg,'Items',{SCN.name},'ItemsData',1:numel(SCN), ...
            'Multiselect','on','Value',1);
        H.lstScn.Layout.Row = 2; H.lstScn.Layout.Column = [1 2];
        b1 = uibutton(cg,'push','Text','Load first selected','ButtonPushedFcn',@(~,~) onLoadScenario());
        b1.Layout.Row = 3; b1.Layout.Column = 1;
        b2 = uibutton(cg,'push','Text','Run && compare','FontWeight','bold', ...
            'ButtonPushedFcn',@(~,~) onRunCompare());
        b2.Layout.Row = 3; b2.Layout.Column = 2;
        l2 = uilabel(cg,'Text','Parameter sweep','FontWeight','bold');
        l2.Layout.Row = 4; l2.Layout.Column = [1 2];

        isnum = arrayfun(@(d) isnumeric(d.def),defs);
        swIdx = find(isnum);
        swNames = {defs(swIdx).name};
        swLabels = arrayfun(@(d) sprintf('%s [%s]',d.label,d.unit),defs(swIdx),'UniformOutput',false);
        a = uilabel(cg,'Text','Parameter'); a.Layout.Row = 5; a.Layout.Column = 1;
        H.swParam = uidropdown(cg,'Items',swLabels,'ItemsData',swNames,'Value','Vmean', ...
            'ValueChangedFcn',@(~,~) onSweepParam());
        H.swParam.Layout.Row = 5; H.swParam.Layout.Column = 2;
        a = uilabel(cg,'Text','From'); a.Layout.Row = 6; a.Layout.Column = 1;
        H.swFrom = uieditfield(cg,'numeric','Value',1.2); H.swFrom.Layout.Row = 6; H.swFrom.Layout.Column = 2;
        a = uilabel(cg,'Text','To'); a.Layout.Row = 7; a.Layout.Column = 1;
        H.swTo = uieditfield(cg,'numeric','Value',2.4); H.swTo.Layout.Row = 7; H.swTo.Layout.Column = 2;
        a = uilabel(cg,'Text','Points'); a.Layout.Row = 8; a.Layout.Column = 1;
        H.swN = uieditfield(cg,'numeric','Value',5,'Limits',[2 25],'RoundFractionalValues','on');
        H.swN.Layout.Row = 8; H.swN.Layout.Column = 2;
        kd = kpiDefs();
        a = uilabel(cg,'Text','Indicator'); a.Layout.Row = 9; a.Layout.Column = 1;
        H.swKpi = uidropdown(cg,'Items',kd(:,2)','ItemsData',kd(:,1)','Value','Eg_kWh');
        H.swKpi.Layout.Row = 9; H.swKpi.Layout.Column = 2;
        b3 = uibutton(cg,'push','Text','Run sweep','FontWeight','bold', ...
            'BackgroundColor',[0.05 0.55 0.25],'FontColor','w','ButtonPushedFcn',@(~,~) onRunSweep());
        b3.Layout.Row = 10; b3.Layout.Column = [1 2];

        rp = uigridlayout(g3,[3 1],'RowHeight',{'1x','1x',200},'BackgroundColor','w');
        H.exAx1 = uiaxes(rp); styleAx(H.exAx1);
        H.exAx2 = uiaxes(rp); styleAx(H.exAx2);
        H.exTbl = uitable(rp);

        % ---------------- Equations tab
        t4 = uitab(H.rtabs,'Title','Equations','BackgroundColor','w');
        g4 = uigridlayout(t4,[1 1],'BackgroundColor','w');
        uitextarea(g4,'Value',equationsText(),'Editable','off','FontName','Consolas','FontSize',13);

        % ---------------- Log tab
        t5 = uitab(H.rtabs,'Title','Log','BackgroundColor','w');
        g5 = uigridlayout(t5,[1 1],'BackgroundColor','w');
        H.log = uitextarea(g5,'Value',{'Log started.'},'Editable','off','FontName','Consolas');
    end

    function setStatus(msg)
        H.status.Text = ['  ' msg];
        drawnow limitrate;
    end

    function logmsg(msg)
        line = sprintf('[%s] %s',datestr(now,'HH:MM:SS'),msg); %#ok<TNOW1,DATST>
        if isfield(H,'log') && isvalid(H.log)
            H.log.Value = [H.log.Value(:); {line}];
            try, scroll(H.log,'bottom'); catch, end
        else
            fprintf('%s\n',line);
        end
        drawnow limitrate;
    end

    function fail(ME)
        logmsg(['ERROR: ' ME.message]);
        try, logmsg(getReport(ME,'basic','hyperlinks','off')); catch, end
        uialert(H.fig,ME.message,'Error');
    end

    function readUI()
        for k = 1:numel(defs)
            P.(defs(k).name) = H.ctl.(defs(k).name).Value;
        end
    end

    function writeUI()
        for k = 1:numel(defs)
            try, H.ctl.(defs(k).name).Value = P.(defs(k).name); catch, end
        end
    end

%% ---------------------------- callbacks --------------------------------
    function onBuild()
        try
            readUI();
            d = uiprogressdlg(H.fig,'Title','Building','Message','Creating Simulink model ...','Indeterminate','on');
            cl = onCleanup(@() close(d)); %#ok<NASGU>
            buildModel(cfg,P,@logmsg);
            setStatus('Simulink model built and saved.');
            open_system(cfg.model);
        catch ME
            fail(ME);
        end
    end

    function onOpen()
        try
            ensureModel(cfg,P,@logmsg);
            open_system(cfg.model);
        catch ME
            fail(ME);
        end
    end

    function onRun()
        try
            readUI();
            d = uiprogressdlg(H.fig,'Title','Simulating','Message','Running Simulink simulation ...','Indeterminate','on');
            cl = onCleanup(@() close(d)); %#ok<NASGU>
            R = simulateModel(cfg,P,@logmsg);
            showKPIs();
            refreshPlots();
            H.rtabs.SelectedTab = H.rtabs.Children(1);
            setStatus(sprintf('Done in %.1f s (wall).  Energy to grid = %.2f kWh,  chain efficiency = %.1f %%', ...
                R.wall,R.K.Eg_kWh,R.K.eta_pct));
        catch ME
            fail(ME);
        end
    end

    function showKPIs()
        H.kpiTbl.Data = kpiRows(R.K);
    end

    function refreshPlots()
        if isempty(R), return; end
        drawSet(H.ax,H.setDD.Value,R,R.P);
    end

    function onReport()
        if isempty(R), uialert(H.fig,'Run a simulation first.','No results'); return; end
        try
            d = uiprogressdlg(H.fig,'Title','Report','Message','Rendering figures and HTML ...','Indeterminate','on');
            cl = onCleanup(@() close(d)); %#ok<NASGU>
            hf = makeReport(cfg,R,@logmsg);
            web(hf,'-browser');
            setStatus(['Report written: ' hf]);
        catch ME
            fail(ME);
        end
    end

    function onExportFigs()
        if isempty(R), uialert(H.fig,'Run a simulation first.','No results'); return; end
        try
            folder = exportAllFigures(cfg,R,@logmsg);
            setStatus(['Figures (PNG + multi-page PDF) saved in ' folder]);
        catch ME
            fail(ME);
        end
    end

    function onExportData()
        if isempty(R), uialert(H.fig,'Run a simulation first.','No results'); return; end
        try
            folder = exportData(cfg,R,@logmsg);
            setStatus(['Data (CSV, XLSX, MAT) saved in ' folder]);
        catch ME
            fail(ME);
        end
    end

    function onSaveCfg()
        readUI();
        [f,p] = uiputfile('*.mat','Save configuration',fullfile(cfg.outDir,'TidalConfig.mat'));
        if isequal(f,0), return; end
        Psave = P; %#ok<NASGU>
        save(fullfile(p,f),'Psave');
        logmsg(['Configuration saved: ' fullfile(p,f)]);
    end

    function onLoadCfg()
        [f,p] = uigetfile('*.mat','Load configuration',cfg.outDir);
        if isequal(f,0), return; end
        S = load(fullfile(p,f));
        if ~isfield(S,'Psave'), uialert(H.fig,'File does not contain a saved configuration.','Load'); return; end
        fn = fieldnames(S.Psave);
        for k = 1:numel(fn)
            if isfield(P,fn{k}), P.(fn{k}) = S.Psave.(fn{k}); end
        end
        writeUI();
        logmsg(['Configuration loaded: ' fullfile(p,f)]);
    end

    function onDefaults()
        P = defaultParams(defs);
        writeUI();
        logmsg('All parameters reset to defaults.');
    end

    function onSelfTest()
        try
            readUI();
            Pt = P; Pt.t_stop = 6; Pt.Vtide = 0; Pt.Vstep = 0; Pt.sag_on = false; Pt.dt_plot = 5e-3;
            d = uiprogressdlg(H.fig,'Title','Self test','Message','Running 6 s validation run ...','Indeterminate','on');
            cl = onCleanup(@() close(d)); %#ok<NASGU>
            Rt = simulateModel(cfg,Pt,@logmsg);
            m = Rt.t > 1.0;
            c = false(1,5); txt = cell(1,5);
            c(1) = all(isfinite(Rt.Pg)) && all(isfinite(Rt.Vdc));
            txt{1} = 'All signals finite (no numerical blow-up)';
            e = max(abs(Rt.Vdc(m)-Pt.Vdc_ref))/Pt.Vdc_ref;
            c(2) = e < 0.08;
            txt{2} = sprintf('DC-link regulation  max|dVdc| = %.2f %%  (limit 8 %%)',100*e);
            c(3) = Rt.K.eta_pct > 88 && Rt.K.eta_pct < 101.5;
            txt{3} = sprintf('Power-chain efficiency = %.1f %%  (expected 88...101)',Rt.K.eta_pct);
            fe = max(abs(Rt.f_pll(m)-Pt.f_grid));
            c(4) = fe < 0.5;
            txt{4} = sprintf('PLL frequency error = %.3f Hz  (limit 0.5)',fe);
            er = mean(abs(Rt.rpm(m)-Rt.rpm_ref(m)))/max(mean(Rt.rpm_ref(m)),1e-3);
            c(5) = er < 0.05;
            txt{5} = sprintf('Mean speed-tracking error = %.2f %%  (limit 5 %%)',100*er);
            msg = cell(1,5);
            for k = 1:5, msg{k} = sprintf('[%s] %s',passStr(c(k)),txt{k}); logmsg(msg{k}); end
            if all(c), sty = 'success'; ttl = 'Self test PASSED'; else, sty = 'warning'; ttl = 'Self test: some checks failed'; end
            uialert(H.fig,strjoin(msg,newline),ttl,'Icon',sty);
        catch ME
            fail(ME);
        end
    end

    function onLoadScenario()
        readUI();
        idx = H.lstScn.Value;
        if isempty(idx), return; end
        sc = SCN(idx(1));
        P = scenarioParams(defs,P,sc);
        writeUI();
        logmsg(sprintf('Scenario loaded: %s - %s',sc.name,sc.desc));
        setStatus(sprintf('Scenario "%s" loaded into the parameter tabs.',sc.name));
    end

    function onSweepParam()
        v = H.ctl.(H.swParam.Value).Value;
        if v == 0, H.swFrom.Value = 0; H.swTo.Value = 1;
        else, H.swFrom.Value = 0.5*v; H.swTo.Value = 1.5*v; end
    end

    function onRunCompare()
        try
            readUI();
            idx = H.lstScn.Value;
            if isempty(idx), return; end
            d = uiprogressdlg(H.fig,'Title','Scenario comparison','Cancelable','on','Message','Starting ...');
            cl = onCleanup(@() close(d)); %#ok<NASGU>
            cla(H.exAx1,'reset'); cla(H.exAx2,'reset');
            hold(H.exAx1,'on'); hold(H.exAx2,'on');
            cols = palette(); rows = cell(numel(idx),8); leg = cell(1,numel(idx)); cnt = 0;
            for i = 1:numel(idx)
                if d.CancelRequested, break; end
                sc = SCN(idx(i));
                d.Value = (i-1)/numel(idx); d.Message = sprintf('Running: %s',sc.name);
                Pk = scenarioParams(defs,P,sc);
                Rk = simulateModel(cfg,Pk,@(m) []);
                c = cols(mod(i-1,size(cols,1))+1,:);
                plot(H.exAx1,Rk.t,Rk.Pg_kW,'Color',c,'LineWidth',1.5);
                plot(H.exAx2,Rk.t,Rk.Vdc,'Color',c,'LineWidth',1.5);
                cnt = cnt+1; leg{cnt} = sc.name;
                rows(cnt,:) = {sc.name,Rk.K.Eg_kWh,Rk.K.eta_pct,Rk.K.Pg_peak_kW, ...
                    Rk.K.Vdc_max,Rk.K.rpm_max,Rk.K.beta_max,Rk.K.Vg_min_pu};
                logmsg(sprintf('Scenario %-40s  Egrid = %8.2f kWh',sc.name,Rk.K.Eg_kWh));
            end
            hold(H.exAx1,'off'); hold(H.exAx2,'off');
            styleAx(H.exAx1); styleAx(H.exAx2);
            title(H.exAx1,'Grid active power - scenario comparison','FontWeight','bold');
            ylabel(H.exAx1,'P_{grid} [kW]'); xlabel(H.exAx1,'Time [s]');
            title(H.exAx2,'DC-link voltage - scenario comparison','FontWeight','bold');
            ylabel(H.exAx2,'V_{dc} [V]'); xlabel(H.exAx2,'Time [s]');
            if cnt > 0
                lg = legend(H.exAx1,leg(1:cnt),'Location','best','Box','off'); lg.TextColor = [0.1 0.1 0.1];
            end
            H.exTbl.ColumnName = {'Scenario','E grid [kWh]','Eff [%]','P peak [kW]','Vdc max [V]','Speed max [rpm]','Pitch max [deg]','Vg min [pu]'};
            H.exTbl.Data = rows(1:cnt,:);
            setStatus(sprintf('%d scenario(s) compared.',cnt));
        catch ME
            fail(ME);
        end
    end

    function onRunSweep()
        try
            readUI();
            pn = H.swParam.Value; kf = H.swKpi.Value;
            n = round(H.swN.Value);
            vals = linspace(H.swFrom.Value,H.swTo.Value,n);
            kd = kpiDefs(); kl = kd{strcmp(kd(:,1),kf),2};
            d = uiprogressdlg(H.fig,'Title','Parameter sweep','Cancelable','on','Message','Starting ...');
            cl = onCleanup(@() close(d)); %#ok<NASGU>
            cla(H.exAx1,'reset'); cla(H.exAx2,'reset'); hold(H.exAx2,'on');
            cols = palette(); y = nan(1,n); leg = cell(1,n); rows = cell(n,6);
            for i = 1:n
                if d.CancelRequested, break; end
                d.Value = (i-1)/n; d.Message = sprintf('%s = %.5g  (%d/%d)',pn,vals(i),i,n);
                Pk = P; Pk.(pn) = vals(i);
                Rk = simulateModel(cfg,Pk,@(m) []);
                y(i) = Rk.K.(kf);
                plot(H.exAx2,Rk.t,Rk.Pg_kW,'Color',cols(mod(i-1,size(cols,1))+1,:),'LineWidth',1.4);
                leg{i} = sprintf('%s = %.4g',pn,vals(i));
                rows(i,:) = {vals(i),Rk.K.Eg_kWh,Rk.K.eta_pct,Rk.K.Pg_peak_kW,Rk.K.Vdc_max,Rk.K.rpm_max};
                logmsg(sprintf('Sweep %s = %.5g -> %s = %.5g',pn,vals(i),kf,y(i)));
            end
            hold(H.exAx2,'off');
            ok = ~isnan(y);
            plot(H.exAx1,vals(ok),y(ok),'-o','LineWidth',2,'MarkerSize',7, ...
                'Color',[0 0.45 0.74],'MarkerFaceColor',[0.85 0.33 0.1]);
            styleAx(H.exAx1); styleAx(H.exAx2);
            title(H.exAx1,['Sweep of ' pn ' : ' kl],'FontWeight','bold','Interpreter','none');
            xlabel(H.exAx1,pn,'Interpreter','none'); ylabel(H.exAx1,kl,'Interpreter','none');
            title(H.exAx2,'Grid power for every sweep point','FontWeight','bold');
            xlabel(H.exAx2,'Time [s]'); ylabel(H.exAx2,'P_{grid} [kW]');
            if any(ok)
                lg = legend(H.exAx2,leg(ok),'Location','best','Box','off','Interpreter','none'); lg.TextColor = [0.1 0.1 0.1];
            end
            H.exTbl.ColumnName = {pn,'E grid [kWh]','Eff [%]','P peak [kW]','Vdc max [V]','Speed max [rpm]'};
            H.exTbl.Data = rows(ok,:);
            setStatus('Sweep finished.');
        catch ME
            fail(ME);
        end
    end

end % ===================== end of main function ==========================


%% ======================================================================
%                        PARAMETERS AND DERIVED DATA
% =======================================================================
function defs = paramDefs()
% {group, name, label, unit, default, min, max, items}
solv = {'ode23tb','ode15s','ode23t','ode45'};
T = {
 'Tide','Vmean','Mean flow speed','m/s',1.9,0.3,4,[]
 'Tide','Vtide','Tidal amplitude (M2 component)','m/s',0.8,0,2,[]
 'Tide','Ttide','Tide period (time compressed)','s',40,2,3600,[]
 'Tide','phi_tide_deg','Tide phase','deg',0,-180,180,[]
 'Tide','Vstep','Flow step / gust size','m/s',0,-2,2,[]
 'Tide','tStep','Flow step time','s',12,0,1e4,[]
 'Tide','sigmaTurb','Turbulence std deviation','m/s',0.05,0,1,[]
 'Tide','Tturb','Turbulence time constant','s',1,0.05,30,[]
 'Tide','seedTurb','Noise seed','-',23341,1,1e6,[]
 'Tide','Vmin_flow','Flow clip (min)','m/s',0.3,0.05,1,[]
 'Tide','Vmax_flow','Flow clip (max)','m/s',4,1,8,[]
 'Turbine','rho','Water density','kg/m3',1025,900,1100,[]
 'Turbine','Rr','Rotor radius','m',9,2,30,[]
 'Turbine','Jtot','Total inertia (drive train)','kg m2',3e5,1e3,1e8,[]
 'Turbine','Bfric','Viscous friction','N m s/rad',2000,0,1e6,[]
 'Turbine','v_rated','Rated flow speed','m/s',2.5,0.5,6,[]
 'Turbine','Prated','Rated power','W',1e6,1e4,1e8,[]
 'Turbine','w_max_ratio','Max speed / rated speed','-',1.05,1,1.5,[]
 'Turbine','w_min_ratio','Min speed / rated speed','-',0.35,0.05,1,[]
 'Turbine','Tmax_ratio','Max torque / rated torque','-',1.10,1,2,[]
 'Turbine','Tmot_frac','Motoring torque limit (fraction)','-',0.05,0,0.3,[]
 'Turbine','pitch_on','Enable pitch control','',true,0,1,[]
 'Turbine','beta_max_deg','Max pitch angle','deg',25,0,45,[]
 'Turbine','beta_rate_deg','Pitch rate limit','deg/s',6,0.5,30,[]
 'Turbine','tau_pitch','Pitch actuator time constant','s',0.4,0.01,5,[]
 'Turbine','wn_pitch','Pitch loop bandwidth','rad/s',0.8,0.1,5,[]
 'Turbine','cp1','Cp coefficient c1','-',0.5176,0,5,[]
 'Turbine','cp2','Cp coefficient c2','-',116,0,500,[]
 'Turbine','cp3','Cp coefficient c3','-',0.4,0,5,[]
 'Turbine','cp4','Cp coefficient c4','-',5,0,50,[]
 'Turbine','cp5','Cp coefficient c5','-',21,0,100,[]
 'Turbine','cp6','Cp coefficient c6','-',0.0068,0,1,[]
 'PMSG','pp','Pole pairs','-',30,1,200,[]
 'PMSG','psi_m','PM flux linkage','Wb',7.4,0.1,50,[]
 'PMSG','Rs','Stator resistance','Ohm',0.004,1e-5,1,[]
 'PMSG','Ld','d-axis inductance','H',2e-3,1e-5,1,[]
 'PMSG','Lq','q-axis inductance','H',2e-3,1e-5,1,[]
 'MSC','fsw','Switching frequency','Hz',5000,500,50000,[]
 'MSC','alpha_m','Current loop bandwidth','rad/s',1500,100,8000,[]
 'MSC','wn_speed','Speed loop natural freq.','rad/s',4,0.2,30,[]
 'MSC','zeta_speed','Speed loop damping','-',0.9,0.3,3,[]
 'MSC','id_ref_const','d-axis current reference','A',0,-2000,2000,[]
 'MSC','eta_conv','Converter efficiency (each)','-',0.985,0.8,1,[]
 'DC-link','Cdc','DC-link capacitance','F',0.03,0.001,2,[]
 'DC-link','Vdc_ref','DC-link voltage reference','V',1200,600,2000,[]
 'DC-link','chop_on','Enable brake chopper','',true,0,1,[]
 'DC-link','Vch_on','Chopper start voltage','V',1300,700,2200,[]
 'DC-link','Vch_band','Chopper voltage band','V',50,1,500,[]
 'DC-link','Rch','Chopper resistor','Ohm',1.4,0.1,100,[]
 'DC-link','wn_dc','DC-voltage loop natural freq.','rad/s',60,5,300,[]
 'DC-link','zeta_dc','DC-voltage loop damping','-',0.8,0.3,2,[]
 'Grid','Vg_ll','Grid line-line voltage (rms)','V',690,200,3000,[]
 'Grid','f_grid','Grid frequency','Hz',50,40,70,[]
 'Grid','Lf','Converter filter inductance','H',3e-4,1e-5,0.1,[]
 'Grid','Rf','Converter filter resistance','Ohm',1.5e-3,0,1,[]
 'Grid','Lg','Grid inductance (strength)','H',2e-4,0,0.1,[]
 'Grid','Rg','Grid resistance','Ohm',1e-3,0,1,[]
 'Grid','alpha_g','GSC current loop bandwidth','rad/s',1200,100,8000,[]
 'Grid','Q_ref','Reactive power reference','var',0,-1e6,1e6,[]
 'Grid','k_lvrt','LVRT reactive current gain','pu/pu',2,0,5,[]
 'Grid','Imax_ratio','GSC current limit / rated','-',1.3,1,2,[]
 'Grid','pll_wn','PLL natural frequency','rad/s',100,10,500,[]
 'Grid','pll_zeta','PLL damping','-',0.707,0.3,2,[]
 'Events','sag_on','Enable grid voltage sag','',false,0,1,[]
 'Events','sag_depth','Sag depth (0..0.95)','pu',0.5,0,0.95,[]
 'Events','t_sag','Sag start time','s',15,0,1e4,[]
 'Events','d_sag','Sag duration','s',0.5,0.02,100,[]
 'Events','sag_phase_deg','Phase jump during sag','deg',0,-180,180,[]
 'Sim','t_stop','Simulation duration','s',30,1,3600,[]
 'Sim','solver','Solver','','ode23tb',0,0,solv
 'Sim','MaxStep','Max solver step','s',1e-3,1e-5,0.1,[]
 'Sim','RelTol','Relative tolerance','-',1e-4,1e-6,1e-2,[]
 'Sim','dt_plot','Plot / report resolution','s',5e-3,1e-4,1,[]
 'Sim','pacing_on','Real-time pacing (slow motion)','',false,0,1,[]
 'Sim','pacing_rate','Pacing: sim-seconds per second','-',1,0.01,1000,[]
};
defs = struct('group',T(:,1),'name',T(:,2),'label',T(:,3),'unit',T(:,4), ...
    'def',T(:,5),'lo',T(:,6),'hi',T(:,7),'items',T(:,8));
defs = defs(:)';
end

function P = defaultParams(defs)
P = struct();
for k = 1:numel(defs), P.(defs(k).name) = defs(k).def; end
end

function y = clip(x,lo,hi)
y = min(max(x,lo),hi);
end

function cp = cpFun(lam,beta,P)
li = 1./(lam+0.08*beta) - 0.035./(beta.^3+1);
cp = P.cp1*(P.cp2*li - P.cp3*beta - P.cp4).*exp(-P.cp5*li) + P.cp6*lam;
cp = min(max(cp,0),0.593);
end

function [lam,cpmax] = cpOptimum(P)
[lam,fv] = fminsearch(@(x) -cpFun(x,0,P),8);
cpmax = -fv;
end

function S = deriveParams(P)
% Convert the GUI parameters into the full set of Simulink model variables:
% unit conversions, controller gains (analytic tuning) and consistent
% steady-state initial conditions.
S = P;
fn = fieldnames(S);
for k = 1:numel(fn)
    if islogical(S.(fn{k})), S.(fn{k}) = double(S.(fn{k})); end
end
S.phi_tide  = deg2rad(P.phi_tide_deg);
S.sag_phase = deg2rad(P.sag_phase_deg);
S.turb_on   = double(P.sigmaTurb > 0);
S.Ts_turb   = min(0.05,P.Tturb/5);
S.Cov_turb  = 2*P.Tturb*max(P.sigmaTurb,1e-6)^2;      % output std = sigmaTurb

% ---- hydrodynamics / drive train
[S.lam_opt,S.Cp_max] = cpOptimum(P);
S.w_rated = S.lam_opt*P.v_rated/P.Rr;
S.w_max   = P.w_max_ratio*S.w_rated;
S.w_min   = P.w_min_ratio*S.w_rated;
S.T_rated = P.Prated/S.w_rated;
S.T_max   = P.Tmax_ratio*S.T_rated;
S.T_min   = -P.Tmot_frac*S.T_max;
S.Kt      = 1.5*P.pp*P.psi_m;
S.Kt_eff  = S.Kt - 1.5*P.pp*(P.Ld-P.Lq)*P.id_ref_const;
S.Kp_w    = 2*P.zeta_speed*P.wn_speed*P.Jtot;
S.Ki_w    = P.wn_speed^2*P.Jtot;
Kbeta     = 1.8*S.T_rated;                              % |dT/dbeta| estimate
S.Kp_pitch = 2*0.8*P.wn_pitch*P.Jtot/Kbeta*180/pi;      % deg per rad/s
S.Ki_pitch = P.wn_pitch^2*P.Jtot/Kbeta*180/pi;

% ---- machine-side converter
S.Kp_id = P.alpha_m*P.Ld;  S.Ki_id = P.alpha_m*P.Rs;
S.Kp_iq = P.alpha_m*P.Lq;  S.Ki_iq = P.alpha_m*P.Rs;
S.tau_pwm = 1.5/P.fsw;
S.Vlim_m  = P.Vdc_ref/sqrt(3);
S.Vlim_g  = S.Vlim_m;

% ---- grid side
S.Vg_pk = P.Vg_ll*sqrt(2/3);
S.w_g   = 2*pi*P.f_grid;
S.Ltot  = P.Lf + P.Lg;
S.Rtot  = P.Rf + P.Rg;
S.I_rated_g = P.Prated/(1.5*S.Vg_pk);
S.I_max_g   = P.Imax_ratio*S.I_rated_g;
Kdc = 1.5*S.Vg_pk/(P.Cdc*P.Vdc_ref);
S.Kp_vdc = 2*P.zeta_dc*P.wn_dc/Kdc;
S.Ki_vdc = P.wn_dc^2/Kdc;
S.Kp_ig  = P.alpha_g*P.Lf;
S.Ki_ig  = P.alpha_g*P.Rf;
S.Kp_pll = 2*P.pll_zeta*P.pll_wn/S.Vg_pk;
S.Ki_pll = P.pll_wn^2/S.Vg_pk;
S.pll_lim = 2*pi*20;

% ---- consistent initial conditions (steady state at t = 0)
v0   = clip(P.Vmean + P.Vtide*sin(S.phi_tide),P.Vmin_flow,P.Vmax_flow);
S.w0 = clip(S.lam_opt*v0/P.Rr,S.w_min,S.w_max);
lam0 = S.w0*P.Rr/v0;
Tm0  = 0.5*P.rho*pi*P.Rr^3*v0^2*cpFun(lam0,0,P)/lam0;
Te0  = clip(Tm0 - P.Bfric*S.w0,S.T_min,S.T_max);
S.T_int0 = Te0;
S.id0_m  = P.id_ref_const;
S.iq0_m  = Te0/S.Kt_eff;
we0 = P.pp*S.w0;
S.vd0_m = -P.Rs*S.id0_m + we0*P.Lq*S.iq0_m;
S.vq0_m = -P.Rs*S.iq0_m - we0*P.Ld*S.id0_m + we0*P.psi_m;
S.ud_m0 = P.Rs*S.id0_m;
S.uq_m0 = P.Rs*S.iq0_m;
Pe0 = 1.5*(S.vd0_m*S.id0_m + S.vq0_m*S.iq0_m);
if Pe0 > 0, Pin0 = P.eta_conv*Pe0; else, Pin0 = Pe0/P.eta_conv; end
if Pin0 > 0, Pc0 = P.eta_conv*Pin0; else, Pc0 = Pin0/P.eta_conv; end
S.iq_g0 = -P.Q_ref/(1.5*S.Vg_pk);
a = 1.5*S.Rtot; b = 1.5*S.Vg_pk; c = 1.5*S.Rtot*S.iq_g0^2 - Pc0;
if a > 0, S.id_g0 = (-b + sqrt(b^2-4*a*c))/(2*a); else, S.id_g0 = Pc0/b; end
S.vcd0_g = S.Vg_pk + S.Rtot*S.id_g0 - S.w_g*S.Ltot*S.iq_g0;
S.vcq0_g = S.Rtot*S.iq_g0 + S.w_g*S.Ltot*S.id_g0;
S.ud_g0  = S.Rtot*S.id_g0 - S.w_g*P.Lg*S.iq_g0;
S.uq_g0  = S.Rtot*S.iq_g0 + S.w_g*P.Lg*S.id_g0;
S.E0     = 0.5*P.Cdc*P.Vdc_ref^2;
end

function applyParams(mdl,P)
S  = deriveParams(P);
mw = get_param(mdl,'ModelWorkspace');
fn = fieldnames(S);
for k = 1:numel(fn)
    v = S.(fn{k});
    if isnumeric(v) && isscalar(v) && isreal(v)
        assignin(mw,fn{k},double(v));
    end
end
end

function configureSolver(mdl,P)
set_param(mdl,'SolverType','Variable-step','Solver',P.solver, ...
    'StartTime','0','StopTime',num2str(P.t_stop,'%.10g'), ...
    'MaxStep',num2str(P.MaxStep,'%.10g'),'RelTol',num2str(P.RelTol,'%.10g'), ...
    'AbsTol','auto','ZeroCrossControl','DisableAll', ...
    'SaveTime','off','SaveOutput','off','ReturnWorkspaceOutputs','on');
try
    if P.pacing_on
        set_param(mdl,'EnablePacing','on','PacingRate',num2str(P.pacing_rate,'%.10g'));
    else
        set_param(mdl,'EnablePacing','off');
    end
catch
end
end

function names = logNames()
names = {'v','wm','w_ref','Tm','Te','T_ref','Cp','lam','beta','Pm', ...
         'id_m','iq_m','vd_m','vq_m','we','Pe','Pdc_in','Pch','Vdc','Pdc_out', ...
         'id_g','iq_g','id_ref_g','iq_ref_g','vcd_g','vcq_g','Pc','Pg','Qg','Vg', ...
         'w_pll','th_pll'};
end


%% ======================================================================
%                     SIMULINK MODEL GENERATION
% =======================================================================
function ensureModel(cfg,P,logfn)
mdl = cfg.model;
if bdIsLoaded(mdl), return; end
f = fullfile(cfg.outDir,[mdl '.slx']);
if exist(f,'file')
    load_system(f);
else
    buildModel(cfg,P,logfn);
end
end

function buildModel(cfg,P,logfn)
mdl = cfg.model;
logfn('Creating Simulink model (this takes a few seconds) ...');
if bdIsLoaded(mdl), close_system(mdl,0); end
mf = fullfile(cfg.outDir,[mdl '.slx']);
if exist(mf,'file'), delete(mf); end
new_system(mdl);
applyParams(mdl,P);          % variables first, then blocks
configureSolver(mdl,P);
placeNext([],true);
set_param(mdl,'ScreenColor','[0.04, 0.06, 0.11]','Description', ...
    'Grid-connected tidal turbine: PMSG + back-to-back converter (averaged model)');

% name, column, row, inputs, outputs, colour, builder
spec = {
 'Tidal_Resource',1,1,{},{'v'},[0.00 0.55 0.75],@buildTidal
 'Turbine',2,1,{'v','Te','beta'},{'wm','Tm','Cp','lam'},[0.05 0.42 0.80],@buildTurbine
 'PMSG',3,1,{'wm','vd','vq'},{'id','iq','Te','we','Pe'},[0.80 0.38 0.05],@buildPMSG
 'MSC_PWM',4,1,{'vd_ref','vq_ref','Vdc','Pe'},{'vd','vq','Pdc_in'},[0.85 0.55 0.05],@buildMSCpwm
 'DC_Link',5,1,{'Pin','Pout'},{'Vdc'},[0.75 0.15 0.20],@buildDC
 'GSC_PWM',6,1,{'vcd_ref','vcq_ref','Vdc','Pc'},{'vcd','vcq','Pdc_out'},[0.10 0.58 0.35],@buildGSCpwm
 'Grid_Filter',7,1,{'vcd','vcq','vgd','vgq','w'},{'id','iq','Pc'},[0.12 0.62 0.55],@buildGridFilter
 'Pitch_Control',2,2,{'wm'},{'beta'},[0.25 0.35 0.78],@buildPitch
 'MSC_Control',3,2,{'v','wm','id','iq','we'},{'vd_ref','vq_ref'},[0.55 0.30 0.75],@buildMSCctrl
 'GSC_Control',6,2,{'Vdc','id','iq','w','vgd','vgq'},{'vcd_ref','vcq_ref'},[0.30 0.55 0.20],@buildGSCctrl
 'PLL',7,2,{'Vg','thg'},{'vgd','vgq','w','th'},[0.45 0.35 0.70],@buildPLL
 'Grid_Source',7,3,{},{'Vg','thg'},[0.22 0.50 0.28],@buildGridSource
 'Live_Scopes',1,3,{},{},[0.30 0.34 0.46],@buildScopes
 'Data_Logger',2,3,{},{},[0.30 0.34 0.46],@buildLogger
};
for k = 1:size(spec,1)
    npt = max(numel(spec{k,4}),numel(spec{k,5}));
    sys = addSub(mdl,spec{k,1},topPos(spec{k,2},spec{k,3},npt),spec{k,4},spec{k,5},spec{k,6});
    spec{k,7}(sys);
    arrangeSub(sys);
end

% ---- top-level signal flow
conn = {
 'Tidal_Resource/1','Turbine/1'
 'Tidal_Resource/1','MSC_Control/1'
 'Turbine/1','PMSG/1'
 'Turbine/1','MSC_Control/2'
 'Turbine/1','Pitch_Control/1'
 'Pitch_Control/1','Turbine/3'
 'PMSG/3','Turbine/2'
 'PMSG/1','MSC_Control/3'
 'PMSG/2','MSC_Control/4'
 'PMSG/4','MSC_Control/5'
 'PMSG/5','MSC_PWM/4'
 'MSC_Control/1','MSC_PWM/1'
 'MSC_Control/2','MSC_PWM/2'
 'MSC_PWM/1','PMSG/2'
 'MSC_PWM/2','PMSG/3'
 'MSC_PWM/3','DC_Link/1'
 'DC_Link/1','MSC_PWM/3'
 'DC_Link/1','GSC_PWM/3'
 'DC_Link/1','GSC_Control/1'
 'GSC_Control/1','GSC_PWM/1'
 'GSC_Control/2','GSC_PWM/2'
 'GSC_PWM/1','Grid_Filter/1'
 'GSC_PWM/2','Grid_Filter/2'
 'GSC_PWM/3','DC_Link/2'
 'Grid_Filter/3','GSC_PWM/4'
 'Grid_Filter/1','GSC_Control/2'
 'Grid_Filter/2','GSC_Control/3'
 'Grid_Source/1','PLL/1'
 'Grid_Source/2','PLL/2'
 'PLL/1','Grid_Filter/3'
 'PLL/2','Grid_Filter/4'
 'PLL/3','Grid_Filter/5'
 'PLL/1','GSC_Control/5'
 'PLL/2','GSC_Control/6'
 'PLL/3','GSC_Control/4'
};
for k = 1:size(conn,1)
    wire(mdl,conn{k,1},conn{k,2});
end

buildDashboard(mdl);
styleAll(mdl);
for k = 1:size(spec,1)          % re-apply subsystem colours (styleAll skips them)
    set_param([mdl '/' spec{k,1}],'BackgroundColor',rgbStr(spec{k,6}), ...
        'ForegroundColor','white','FontSize','13','FontWeight','bold');
end
addTitle(mdl);
save_system(mdl,mf);
try, set_param(mdl,'ZoomFactor','FitSystem'); catch, end
logfn(['Model saved: ' mf]);
end

function pos = topPos(col,row,n)
x = 40 + (col-1)*300;  y = 80 + (row-1)*280;
h = max(80,34*n+30);
pos = [x y x+190 y+h];
end

function s = rgbStr(c)
s = sprintf('[%.3f, %.3f, %.3f]',c(1),c(2),c(3));
end

function arrangeSub(sys)
try, Simulink.BlockDiagram.arrangeSystem(sys); catch, end
end

function pos = placeNext(sys,reset)
persistent M
if isempty(M), M = containers.Map('KeyType','char','ValueType','double'); end
if nargin > 1 && reset
    M = containers.Map('KeyType','char','ValueType','double');
    pos = []; return
end
if isKey(M,sys), n = M(sys); else, n = 0; end
M(sys) = n + 1;
col = floor(n/9);  row = mod(n,9);
x = 40 + col*170;  y = 30 + row*58;
pos = [x y x+75 y+34];
end

function sys = addSub(parent,name,pos,ins,outs,rgb)
sys = [parent '/' name];
add_block('simulink/Ports & Subsystems/Subsystem',sys,'Position',pos);
try, delete_line(sys,'In1/1','Out1/1'); catch, end
delete_block([sys '/In1']);
delete_block([sys '/Out1']);
for k = 1:numel(ins)
    add_block('simulink/Sources/In1',[sys '/' ins{k}],'Port',num2str(k),'Position',placeNext(sys));
end
for k = 1:numel(outs)
    add_block('simulink/Sinks/Out1',[sys '/' outs{k}],'Port',num2str(k),'Position',placeNext(sys));
end
set_param(sys,'BackgroundColor',rgbStr(rgb),'ForegroundColor','white', ...
    'FontSize','13','FontWeight','bold');
end

function out = addb(sys,lib,name,varargin)
% add a library block and return its (first) output port string 'name/1'
add_block(['simulink/' lib],[sys '/' name],'Position',placeNext(sys),varargin{:});
out = [name '/1'];
end

function wire(sys,src,dst)
add_line(sys,src,dst,'autorouting','on');
end

function out = fcnb(sys,name,expr,ins)
% Fcn block fed by one signal or by a Mux of several signals
if numel(ins) > 1
    mx = [name '_mx'];
    addb(sys,'Signal Routing/Mux',mx,'Inputs',num2str(numel(ins)));
    for k = 1:numel(ins), wire(sys,ins{k},sprintf('%s/%d',mx,k)); end
    src = [mx '/1'];
else
    src = ins{1};
end
addb(sys,'User-Defined Functions/Fcn',name,'Expr',expr);
wire(sys,src,[name '/1']);
out = [name '/1'];
end

function out = lagb(sys,name,in,tauVar,ic)
% first-order lag  y' = (u - y)/tau   with initial value ic
addb(sys,'Math Operations/Sum',[name '_e'],'Inputs','+-');
addb(sys,'Math Operations/Gain',[name '_g'],'Gain',['1/(' tauVar ')']);
addb(sys,'Continuous/Integrator',[name '_y'],'InitialCondition',ic);
wire(sys,in,[name '_e/1']);
wire(sys,[name '_y/1'],[name '_e/2']);
wire(sys,[name '_e/1'],[name '_g/1']);
wire(sys,[name '_g/1'],[name '_y/1']);
out = [name '_y/1'];
end

function out = addPI(sys,name,in,kp,ki,ic,lo,hi)
% PI controller with a clamped integrator (anti-windup)
addb(sys,'Math Operations/Gain',[name '_kp'],'Gain',kp);
addb(sys,'Math Operations/Gain',[name '_ki'],'Gain',ki);
addb(sys,'Continuous/Integrator',[name '_i'],'InitialCondition',ic,'LimitOutput','on', ...
    'UpperSaturationLimit',hi,'LowerSaturationLimit',lo);
addb(sys,'Math Operations/Sum',[name '_s'],'Inputs','++');
wire(sys,in,[name '_kp/1']);
wire(sys,in,[name '_ki/1']);
wire(sys,[name '_ki/1'],[name '_i/1']);
wire(sys,[name '_kp/1'],[name '_s/1']);
wire(sys,[name '_i/1'],[name '_s/2']);
out = [name '_s/1'];
end

function tagOut(sys,src,tag)
addb(sys,'Signal Routing/Goto',['G_' tag],'GotoTag',tag,'TagVisibility','global');
wire(sys,src,['G_' tag '/1']);
end

function e = limExpr(k)
% circular voltage limit  |v| <= Vdc/sqrt(3)   (linear SVPWM range)
r  = 'sqrt(u(1)^2+u(2)^2+1e-6)';
vm = '(u(3)/1.7320508)';
e  = sprintf('u(%d)*((%s<=%s)+(%s>%s)*%s/%s)',k,r,vm,r,vm,vm,r);
end

% ------------------------------ subsystems --------------------------------
function buildTidal(sys)
cst = addb(sys,'Sources/Constant','Vmean_c','Value','Vmean');
sn  = addb(sys,'Sources/Sine Wave','Tide_M2','Amplitude','Vtide', ...
    'Frequency','2*3.14159265358979/Ttide','Phase','phi_tide','SampleTime','0');
stp = addb(sys,'Sources/Step','Gust_step','Time','tStep','Before','0','After','Vstep','SampleTime','0');
nz  = addb(sys,'Sources/Band-Limited White Noise','Turb_noise','Cov','Cov_turb','Ts','Ts_turb','seed','[seedTurb]');
flt = addb(sys,'Continuous/Transfer Fcn','Turb_filter','Numerator','1','Denominator','[Tturb 1]');
tg  = addb(sys,'Math Operations/Gain','Turb_gain','Gain','turb_on');
smv = addb(sys,'Math Operations/Sum','Sum_v','Inputs','++++');
sat = addb(sys,'Discontinuities/Saturation','Flow_clip','UpperLimit','Vmax_flow','LowerLimit','Vmin_flow');
wire(sys,nz,'Turb_filter/1');
wire(sys,flt,'Turb_gain/1');
wire(sys,cst,'Sum_v/1');
wire(sys,sn,'Sum_v/2');
wire(sys,stp,'Sum_v/3');
wire(sys,tg,'Sum_v/4');
wire(sys,smv,'Flow_clip/1');
wire(sys,sat,'v/1');
tagOut(sys,sat,'v');
end

function buildTurbine(sys)
addb(sys,'Continuous/Integrator','I_wm','InitialCondition','w0');
lr = fcnb(sys,'Lam_raw','Rr*u(1)/u(2)',{'I_wm/1','v/1'});
lm = fcnb(sys,'Lam_eff','(u(1)>0.2)*u(1)+(u(1)<=0.2)*0.2',{lr});
li = '(1/(u(1)+0.08*u(2))-0.035/(u(2)^3+1))';
cpe = ['cp1*(cp2*' li '-cp3*u(2)-cp4)*exp(-cp5*' li ')+cp6*u(1)'];
cr = fcnb(sys,'Cp_raw',cpe,{lm,'beta/1'});
cs = addb(sys,'Discontinuities/Saturation','Cp_clip','UpperLimit','0.593','LowerLimit','0');
wire(sys,cr,'Cp_clip/1');
tm = fcnb(sys,'Tm_f','0.5*rho*3.14159265358979*Rr^3*u(1)^2*u(2)/u(3)',{'v/1',cs,lm});
addb(sys,'Math Operations/Sum','Sum_T','Inputs','+--');
addb(sys,'Math Operations/Gain','Fric','Gain','Bfric');
addb(sys,'Math Operations/Gain','InvJ','Gain','1/Jtot');
wire(sys,tm,'Sum_T/1');
wire(sys,'Te/1','Sum_T/2');
wire(sys,'I_wm/1','Fric/1');
wire(sys,'Fric/1','Sum_T/3');
wire(sys,'Sum_T/1','InvJ/1');
wire(sys,'InvJ/1','I_wm/1');
pm = fcnb(sys,'Pm_f','u(1)*u(2)',{tm,'I_wm/1'});
wire(sys,'I_wm/1','wm/1');
wire(sys,tm,'Tm/1');
wire(sys,cs,'Cp/1');
wire(sys,lm,'lam/1');
tagOut(sys,'I_wm/1','wm');
tagOut(sys,tm,'Tm');
tagOut(sys,cs,'Cp');
tagOut(sys,lm,'lam');
tagOut(sys,pm,'Pm');
end

function buildPitch(sys)
addb(sys,'Sources/Constant','Wmax_c','Value','w_max');
addb(sys,'Math Operations/Sum','Err','Inputs','+-');
wire(sys,'wm/1','Err/1');
wire(sys,'Wmax_c/1','Err/2');
pi_ = addPI(sys,'PitchPI','Err/1','Kp_pitch','Ki_pitch','0','0','beta_max_deg');
sat = addb(sys,'Discontinuities/Saturation','Beta_sat','UpperLimit','beta_max_deg','LowerLimit','0');
wire(sys,pi_,'Beta_sat/1');
rl  = addb(sys,'Discontinuities/Rate Limiter','Beta_rate','RisingSlewLimit','beta_rate_deg', ...
    'FallingSlewLimit','-beta_rate_deg');
wire(sys,sat,'Beta_rate/1');
act = lagb(sys,'Act',rl,'tau_pitch','0');
en  = addb(sys,'Math Operations/Gain','Enable','Gain','pitch_on');
wire(sys,act,'Enable/1');
wire(sys,en,'beta/1');
tagOut(sys,en,'beta');
end

function buildPMSG(sys)
% generator convention, rotor dq frame
addb(sys,'Continuous/Integrator','I_id','InitialCondition','id0_m');
addb(sys,'Continuous/Integrator','I_iq','InitialCondition','iq0_m');
we = addb(sys,'Math Operations/Gain','We_gain','Gain','pp');
wire(sys,'wm/1','We_gain/1');
did = fcnb(sys,'dId','(-Rs*u(1)+u(3)*Lq*u(2)-u(4))/Ld',{'I_id/1','I_iq/1',we,'vd/1'});
diq = fcnb(sys,'dIq','(-Rs*u(2)-u(3)*Ld*u(1)-u(4)+u(3)*psi_m)/Lq',{'I_id/1','I_iq/1',we,'vq/1'});
wire(sys,did,'I_id/1');
wire(sys,diq,'I_iq/1');
te = fcnb(sys,'Te_f','1.5*pp*(psi_m*u(2)-(Ld-Lq)*u(1)*u(2))',{'I_id/1','I_iq/1'});
pe = fcnb(sys,'Pe_f','1.5*(u(1)*u(3)+u(2)*u(4))',{'vd/1','vq/1','I_id/1','I_iq/1'});
wire(sys,'I_id/1','id/1');
wire(sys,'I_iq/1','iq/1');
wire(sys,te,'Te/1');
wire(sys,we,'we/1');
wire(sys,pe,'Pe/1');
tagOut(sys,'I_id/1','id_m');
tagOut(sys,'I_iq/1','iq_m');
tagOut(sys,te,'Te');
tagOut(sys,we,'we');
tagOut(sys,pe,'Pe');
end

function buildMSCctrl(sys)
% MPPT speed control + field-oriented current control of the PMSG
wg = addb(sys,'Math Operations/Gain','Wref_gain','Gain','lam_opt/Rr');
wire(sys,'v/1','Wref_gain/1');
ws = addb(sys,'Discontinuities/Saturation','Wref_sat','UpperLimit','w_max','LowerLimit','w_min');
wire(sys,wg,'Wref_sat/1');
addb(sys,'Math Operations/Sum','W_err','Inputs','+-');
wire(sys,'wm/1','W_err/1');
wire(sys,ws,'W_err/2');
spi = addPI(sys,'SpeedPI','W_err/1','Kp_w','Ki_w','T_int0','T_min','T_max');
ts  = addb(sys,'Discontinuities/Saturation','T_sat','UpperLimit','T_max','LowerLimit','T_min');
wire(sys,spi,'T_sat/1');
iqr = addb(sys,'Math Operations/Gain','Iq_ref_gain','Gain','1/Kt_eff');
wire(sys,ts,'Iq_ref_gain/1');
idr = addb(sys,'Sources/Constant','Id_ref_c','Value','id_ref_const');
addb(sys,'Math Operations/Sum','Id_err','Inputs','+-');
addb(sys,'Math Operations/Sum','Iq_err','Inputs','+-');
wire(sys,idr,'Id_err/1');
wire(sys,'id/1','Id_err/2');
wire(sys,iqr,'Iq_err/1');
wire(sys,'iq/1','Iq_err/2');
pid = addPI(sys,'IdPI','Id_err/1','Kp_id','Ki_id','ud_m0','-Vlim_m','Vlim_m');
piq = addPI(sys,'IqPI','Iq_err/1','Kp_iq','Ki_iq','uq_m0','-Vlim_m','Vlim_m');
vdr = fcnb(sys,'Vd_ff','u(1)*Lq*u(2)-u(3)',{'we/1','iq/1',pid});
vqr = fcnb(sys,'Vq_ff','u(1)*psi_m-u(1)*Ld*u(2)-u(3)',{'we/1','id/1',piq});
wire(sys,vdr,'vd_ref/1');
wire(sys,vqr,'vq_ref/1');
tagOut(sys,ws,'w_ref');
tagOut(sys,ts,'T_ref');
end

function buildMSCpwm(sys)
% averaged PWM converter: voltage limit + 1.5 Tpwm delay + DC power
sd = fcnb(sys,'Lim_d',limExpr(1),{'vd_ref/1','vq_ref/1','Vdc/1'});
sq = fcnb(sys,'Lim_q',limExpr(2),{'vd_ref/1','vq_ref/1','Vdc/1'});
ld = lagb(sys,'Lag_d',sd,'tau_pwm','vd0_m');
lq = lagb(sys,'Lag_q',sq,'tau_pwm','vq0_m');
pd = fcnb(sys,'Pdc_f','(u(1)>0)*eta_conv*u(1)+(u(1)<=0)*u(1)/eta_conv',{'Pe/1'});
wire(sys,ld,'vd/1');
wire(sys,lq,'vq/1');
wire(sys,pd,'Pdc_in/1');
tagOut(sys,ld,'vd_m');
tagOut(sys,lq,'vq_m');
tagOut(sys,pd,'Pdc_in');
end

function buildDC(sys)
% energy balance:  dE/dt = Pin - Pout - Pchopper ,   Vdc = sqrt(2E/C)
addb(sys,'Continuous/Integrator','I_E','InitialCondition','E0');
addb(sys,'Math Operations/Sum','Sum_P','Inputs','+--');
vdc = fcnb(sys,'Vdc_f','sqrt(abs(2*u(1)/Cdc)+1e-6)',{'I_E/1'});
cx  = fcnb(sys,'Chop_x','(u(1)-Vch_on)/Vch_band',{vdc});
cs  = addb(sys,'Discontinuities/Saturation','Chop_sat','UpperLimit','1','LowerLimit','0');
wire(sys,cx,'Chop_sat/1');
pch = fcnb(sys,'Chop_P','chop_on*u(2)^2/Rch*u(1)',{cs,vdc});
wire(sys,'Pin/1','Sum_P/1');
wire(sys,'Pout/1','Sum_P/2');
wire(sys,pch,'Sum_P/3');
wire(sys,'Sum_P/1','I_E/1');
wire(sys,vdc,'Vdc/1');
tagOut(sys,vdc,'Vdc');
tagOut(sys,pch,'Pch');
end

function buildGSCpwm(sys)
sd = fcnb(sys,'Lim_d',limExpr(1),{'vcd_ref/1','vcq_ref/1','Vdc/1'});
sq = fcnb(sys,'Lim_q',limExpr(2),{'vcd_ref/1','vcq_ref/1','Vdc/1'});
ld = lagb(sys,'Lag_d',sd,'tau_pwm','vcd0_g');
lq = lagb(sys,'Lag_q',sq,'tau_pwm','vcq0_g');
po = fcnb(sys,'Pdc_f','(u(1)>0)*u(1)/eta_conv+(u(1)<=0)*u(1)*eta_conv',{'Pc/1'});
wire(sys,ld,'vcd/1');
wire(sys,lq,'vcq/1');
wire(sys,po,'Pdc_out/1');
tagOut(sys,ld,'vcd_g');
tagOut(sys,lq,'vcq_g');
tagOut(sys,po,'Pdc_out');
end

function buildGridFilter(sys)
% L filter + grid impedance in the PLL (grid-synchronous) dq frame
addb(sys,'Continuous/Integrator','I_id','InitialCondition','id_g0');
addb(sys,'Continuous/Integrator','I_iq','InitialCondition','iq_g0');
did = fcnb(sys,'dId_g','(u(4)-u(5)-Rtot*u(1)+u(3)*Ltot*u(2))/Ltot',{'I_id/1','I_iq/1','w/1','vcd/1','vgd/1'});
diq = fcnb(sys,'dIq_g','(u(4)-u(5)-Rtot*u(2)-u(3)*Ltot*u(1))/Ltot',{'I_id/1','I_iq/1','w/1','vcq/1','vgq/1'});
wire(sys,did,'I_id/1');
wire(sys,diq,'I_iq/1');
pc = fcnb(sys,'Pc_f','1.5*(u(1)*u(3)+u(2)*u(4))',{'vcd/1','vcq/1','I_id/1','I_iq/1'});
pg = fcnb(sys,'Pg_f','1.5*(u(1)*u(3)+u(2)*u(4))',{'vgd/1','vgq/1','I_id/1','I_iq/1'});
qg = fcnb(sys,'Qg_f','1.5*(u(2)*u(3)-u(1)*u(4))',{'vgd/1','vgq/1','I_id/1','I_iq/1'});
wire(sys,'I_id/1','id/1');
wire(sys,'I_iq/1','iq/1');
wire(sys,pc,'Pc/1');
tagOut(sys,'I_id/1','id_g');
tagOut(sys,'I_iq/1','iq_g');
tagOut(sys,pc,'Pc');
tagOut(sys,pg,'Pg');
tagOut(sys,qg,'Qg');
end

function buildGridSource(sys)
% balanced voltage sag (optional) with phase jump
s1 = addb(sys,'Sources/Step','Step_on','Time','t_sag','Before','0','After','1','SampleTime','0');
s2 = addb(sys,'Sources/Step','Step_off','Time','t_sag+d_sag','Before','0','After','1','SampleTime','0');
addb(sys,'Math Operations/Sum','Pulse','Inputs','+-');
wire(sys,s1,'Pulse/1');
wire(sys,s2,'Pulse/2');
vg = fcnb(sys,'Vg_f','Vg_pk*(1-sag_depth*sag_on*u(1))',{'Pulse/1'});
ck = addb(sys,'Sources/Clock','Clk');
th = fcnb(sys,'Th_f','w_g*u(1)+sag_phase*sag_on*u(2)',{ck,'Pulse/1'});
wire(sys,vg,'Vg/1');
wire(sys,th,'thg/1');
tagOut(sys,vg,'Vg');
end

function buildPLL(sys)
% synchronous-reference-frame PLL
addb(sys,'Continuous/Integrator','I_th','InitialCondition','0');
vgd = fcnb(sys,'Vgd_f','u(1)*cos(u(2)-u(3))',{'Vg/1','thg/1','I_th/1'});
vgq = fcnb(sys,'Vgq_f','u(1)*sin(u(2)-u(3))',{'Vg/1','thg/1','I_th/1'});
pl  = addPI(sys,'PllPI',vgq,'Kp_pll','Ki_pll','0','-pll_lim','pll_lim');
wf  = addb(sys,'Sources/Constant','W_ff','Value','w_g');
addb(sys,'Math Operations/Sum','W_sum','Inputs','++');
wire(sys,wf,'W_sum/1');
wire(sys,pl,'W_sum/2');
wire(sys,'W_sum/1','I_th/1');
wire(sys,vgd,'vgd/1');
wire(sys,vgq,'vgq/1');
wire(sys,'W_sum/1','w/1');
wire(sys,'I_th/1','th/1');
tagOut(sys,'W_sum/1','w_pll');
tagOut(sys,'I_th/1','th_pll');
end

function buildGSCctrl(sys)
% DC-voltage control (d axis), reactive power / LVRT support (q axis),
% decoupled PI current loops
vr = addb(sys,'Sources/Constant','Vdc_ref_c','Value','Vdc_ref');
addb(sys,'Math Operations/Sum','V_err','Inputs','+-');
wire(sys,'Vdc/1','V_err/1');
wire(sys,vr,'V_err/2');
vpi = addPI(sys,'VdcPI','V_err/1','Kp_vdc','Ki_vdc','id_g0','-I_max_g','I_max_g');
vm  = 'sqrt(u(1)^2+u(2)^2)';
iqe = ['-Q_ref/(1.5*Vg_pk)-k_lvrt*I_rated_g*((Vg_pk-' vm ')>0)*(Vg_pk-' vm ')/Vg_pk'];
iqr = fcnb(sys,'Iq_ref_f',iqe,{'vgd/1','vgq/1'});
iqs = addb(sys,'Discontinuities/Saturation','Iq_sat','UpperLimit','I_max_g','LowerLimit','-I_max_g');
wire(sys,iqr,'Iq_sat/1');
up  = fcnb(sys,'Id_lim','sqrt(abs(I_max_g^2-u(1)^2))',{iqs});
lo  = addb(sys,'Math Operations/Gain','Id_lim_neg','Gain','-1');
wire(sys,up,'Id_lim_neg/1');
ids = addb(sys,'Discontinuities/Saturation Dynamic','Id_sat');
wire(sys,up,'Id_sat/1');
wire(sys,vpi,'Id_sat/2');
wire(sys,lo,'Id_sat/3');
addb(sys,'Math Operations/Sum','Id_err','Inputs','+-');
addb(sys,'Math Operations/Sum','Iq_err','Inputs','+-');
wire(sys,ids,'Id_err/1');
wire(sys,'id/1','Id_err/2');
wire(sys,iqs,'Iq_err/1');
wire(sys,'iq/1','Iq_err/2');
pid = addPI(sys,'GdPI','Id_err/1','Kp_ig','Ki_ig','ud_g0','-Vlim_g','Vlim_g');
piq = addPI(sys,'GqPI','Iq_err/1','Kp_ig','Ki_ig','uq_g0','-Vlim_g','Vlim_g');
vcd = fcnb(sys,'Vcd_ff','u(1)-u(2)*Lf*u(3)+u(4)',{'vgd/1','w/1','iq/1',pid});
vcq = fcnb(sys,'Vcq_ff','u(1)+u(2)*Lf*u(3)+u(4)',{'vgq/1','w/1','id/1',piq});
wire(sys,vcd,'vcd_ref/1');
wire(sys,vcq,'vcq_ref/1');
tagOut(sys,ids,'id_ref_g');
tagOut(sys,iqs,'iq_ref_g');
end

function buildLogger(sys)
nm = logNames();  n = numel(nm);
addb(sys,'Signal Routing/Mux','Log_mux','Inputs',num2str(n));
for k = 1:n
    addb(sys,'Signal Routing/From',['F_' nm{k}],'GotoTag',nm{k});
    wire(sys,['F_' nm{k} '/1'],sprintf('Log_mux/%d',k));
end
addb(sys,'Sinks/To Workspace','Log_out','VariableName','logsig','SaveFormat','Timeseries', ...
    'MaxDataPoints','inf');
wire(sys,'Log_mux/1','Log_out/1');
end

function buildScopes(sys)
spec = {
 'Scope_Flow_Pitch',{'v','beta'}
 'Scope_Speed',{'wm','w_ref'}
 'Scope_Torque',{'Tm','Te'}
 'Scope_Power',{'Pm','Pe','Pg'}
 'Scope_DC_Link',{'Vdc','Pch'}
 'Scope_Grid_Current',{'id_g','iq_g'}
 'Scope_Reactive',{'Qg'}
};
for k = 1:size(spec,1)
    tags = spec{k,2};
    addb(sys,'Sinks/Scope',spec{k,1},'NumInputPorts',num2str(numel(tags)));
    for j = 1:numel(tags)
        fn = sprintf('S%d_%s',k,tags{j});
        addb(sys,'Signal Routing/From',fn,'GotoTag',tags{j});
        wire(sys,[fn '/1'],sprintf('%s/%d',spec{k,1},j));
    end
end
end

function buildDashboard(mdl)
% gauges (Simulink Dashboard library) with Display fallback
items = {'Grid power [MW]','Pg','1e-6',[0 1.5]
         'Rotor speed [rpm]','wm','60/(2*pi)',[0 30]
         'DC-link [V]','Vdc','1',[0 1500]
         'Flow speed [m/s]','v','1',[0 4]};
for k = 1:size(items,1)
    x = 640 + (k-1)*300;  y = 700;
    fnm = sprintf('Dash_From%d',k);  gnm = sprintf('Dash_Gain%d',k);  dnm = sprintf('Dash_%d',k);
    add_block('simulink/Signal Routing/From',[mdl '/' fnm],'GotoTag',items{k,2}, ...
        'Position',[x y x+60 y+22]);
    add_block('simulink/Math Operations/Gain',[mdl '/' gnm],'Gain',items{k,3}, ...
        'Position',[x+90 y x+150 y+22]);
    add_line(mdl,[fnm '/1'],[gnm '/1']);
    try
        add_block('simulink/Dashboard/Gauge',[mdl '/' dnm],'Minimum',num2str(items{k,4}(1)), ...
            'Maximum',num2str(items{k,4}(2)),'Position',[x+180 y-40 x+290 y+70]);
        add_line(mdl,[gnm '/1'],[dnm '/1']);
    catch
        try, delete_block([mdl '/' dnm]); catch, end
        add_block('simulink/Sinks/Display',[mdl '/' dnm],'Position',[x+180 y-5 x+280 y+30]);
        add_line(mdl,[gnm '/1'],[dnm '/1']);
    end
end
end

function styleAll(mdl)
% dark "control room" look for every inner block
blks = find_system(mdl,'LookUnderMasks','all','FollowLinks','off','Type','Block');
for k = 1:numel(blks)
    b = blks{k};
    try
        bt = get_param(b,'BlockType');
        if strcmp(bt,'SubSystem'), continue; end
        switch bt
            case 'Inport',     c = [0.10 0.50 0.25];
            case 'Outport',    c = [0.75 0.40 0.05];
            case {'Goto','From'}, c = [0.40 0.25 0.60];
            case 'Integrator', c = [0.05 0.45 0.50];
            case 'Fcn',        c = [0.15 0.30 0.60];
            case {'Scope','ToWorkspace','Display'}, c = [0.55 0.20 0.30];
            case {'Saturate','SaturationDynamic','RateLimiter'}, c = [0.45 0.35 0.15];
            otherwise,         c = [0.18 0.22 0.32];
        end
        set_param(b,'BackgroundColor',rgbStr(c),'ForegroundColor','white');
    catch
    end
end
end

function addTitle(mdl)
try
    a = Simulink.Annotation(mdl,'GRID-CONNECTED TIDAL STREAM TURBINE  |  PMSG + BACK-TO-BACK CONVERTER  |  AVERAGED dq MODEL');
    a.Position = [40 15];  a.FontSize = 22;  a.FontWeight = 'bold';  a.ForegroundColor = 'white';
    b = Simulink.Annotation(mdl,'Hydro-resource > turbine/pitch > PMSG > MSC (MPPT, FOC) > DC link + chopper > GSC (Vdc, Q/LVRT) > L filter > PLL/grid');
    b.Position = [40 50];  b.FontSize = 13;  b.ForegroundColor = [0.6 0.85 1];
    c = Simulink.Annotation(mdl,'Parameters live in the Model Workspace - edit them from TidalTurbineGridLab (GUI) or the Model Explorer.');
    c.Position = [640 840]; c.FontSize = 12; c.ForegroundColor = [0.8 0.8 0.8];
catch
end
end


%% ======================================================================
%                     SIMULATION AND POST-PROCESSING
% =======================================================================
function R = simulateModel(cfg,P,logfn)
mdl = cfg.model;
ensureModel(cfg,P,logfn);
applyParams(mdl,P);
configureSolver(mdl,P);
logfn(sprintf('Simulating %.3g s  (solver %s, MaxStep %.3g s) ...',P.t_stop,P.solver,P.MaxStep));
tic;
out = sim(mdl);
wall = toc;
R = postProcess(out,P);
R.wall = wall;
R.P = P;
logfn(sprintf('Simulation finished in %.2f s. Egrid = %.3f kWh, efficiency %.1f %%.', ...
    wall,R.K.Eg_kWh,R.K.eta_pct));
end

function R = postProcess(out,P)
nm = logNames();
ts = out.get('logsig');
t  = ts.Time(:);
X  = squeeze(ts.Data);
if size(X,1) ~= numel(t), X = X.'; end
[t,iu] = unique(t);
X = X(iu,:);
tu = (t(1):P.dt_plot:t(end)).';
R.t = tu;
for k = 1:numel(nm)
    R.(nm{k}) = interp1(t,X(:,k),tu,'linear');
end
% ---- derived and scaled signals
R.rpm = R.wm*30/pi;           R.rpm_ref = R.w_ref*30/pi;
R.Pm_kW = R.Pm/1e3;           R.Pe_kW = R.Pe/1e3;
R.Pdc_in_kW = R.Pdc_in/1e3;   R.Pdc_out_kW = R.Pdc_out/1e3;
R.Pg_kW = R.Pg/1e3;           R.Pch_kW = R.Pch/1e3;
R.Qg_kvar = R.Qg/1e3;
R.Tm_kNm = R.Tm/1e3;          R.Te_kNm = R.Te/1e3;   R.Tref_kNm = R.T_ref/1e3;
R.f_e = R.we/(2*pi);          R.f_pll = R.w_pll/(2*pi);
R.Vg_pu = R.Vg/(P.Vg_ll*sqrt(2/3));
R.Ig_mag = hypot(R.id_g,R.iq_g);
R.Is_mag = hypot(R.id_m,R.iq_m);
R.mod_m = hypot(R.vd_m,R.vq_m)./max(R.Vdc/sqrt(3),1);
R.mod_g = hypot(R.vcd_g,R.vcq_g)./max(R.Vdc/sqrt(3),1);
R.Em_cum = cumtrapz(R.t,R.Pm)/3.6e6;
R.Eg_cum = cumtrapz(R.t,R.Pg)/3.6e6;
win = max(3,round(1.0/P.dt_plot));
R.eta_t = clip(100*movmean(R.Pg,win)./max(movmean(R.Pm,win),1e3),0,110);
R.Ploss_kW = R.Pm_kW - R.Pg_kW - R.Pch_kW;
R.th_e = cumtrapz(R.t,R.we);
R.K = computeKPIs(R,P);
end

function K = computeKPIs(R,P)
t = R.t;  T = t(end) - t(1);
K.Eg_kWh  = trapz(t,R.Pg)/3.6e6;
K.Em_kWh  = trapz(t,R.Pm)/3.6e6;
K.Ech_kWh = trapz(t,R.Pch)/3.6e6;
K.eta_pct = 100*K.Eg_kWh/max(K.Em_kWh,eps);
K.Pg_mean_kW = mean(R.Pg)/1e3;
K.Pg_peak_kW = max(R.Pg)/1e3;
K.CF_pct = 100*K.Eg_kWh*3.6e6/(P.Prated*T);
K.Cp_mean = mean(R.Cp);
K.lam_mean = mean(R.lam);
K.rpm_max = max(R.rpm);
K.beta_max = max(R.beta);
K.Vdc_max = max(R.Vdc);
K.Vdc_min = min(R.Vdc);
K.Vdc_dev_pct = 100*max(abs(R.Vdc-P.Vdc_ref))/P.Vdc_ref;
K.Ig_peak = max(R.Ig_mag);
K.Is_peak = max(R.Is_mag);
K.Q_mean_kvar = mean(R.Qg)/1e3;
K.Vg_min_pu = min(R.Vg)/(P.Vg_ll*sqrt(2/3));
K.mod_m_max = max(R.mod_m);
K.mod_g_max = max(R.mod_g);
end

function D = kpiDefs()
D = {
 'Eg_kWh','Energy delivered to grid','kWh'
 'Em_kWh','Hydrodynamic energy captured','kWh'
 'Ech_kWh','Energy dumped in DC chopper','kWh'
 'eta_pct','Power-chain efficiency (incl. kinetic exchange)','%'
 'Pg_mean_kW','Mean grid power','kW'
 'Pg_peak_kW','Peak grid power','kW'
 'CF_pct','Capacity factor','%'
 'Cp_mean','Mean power coefficient Cp','-'
 'lam_mean','Mean tip-speed ratio','-'
 'rpm_max','Maximum rotor speed','rpm'
 'beta_max','Maximum pitch angle','deg'
 'Vdc_max','Maximum DC-link voltage','V'
 'Vdc_min','Minimum DC-link voltage','V'
 'Vdc_dev_pct','Maximum DC-link deviation','%'
 'Ig_peak','Peak grid current (dq magnitude)','A'
 'Is_peak','Peak stator current (dq magnitude)','A'
 'Q_mean_kvar','Mean reactive power to grid','kvar'
 'Vg_min_pu','Minimum grid voltage','pu'
 'mod_m_max','Max MSC modulation index','-'
 'mod_g_max','Max GSC modulation index','-'
};
end

function rows = kpiRows(K)
D = kpiDefs();
rows = cell(size(D,1),3);
for k = 1:size(D,1)
    rows(k,:) = {D{k,2},sprintf('%.4g',K.(D{k,1})),D{k,3}};
end
end

function printKPIs(K)
D = kpiDefs();
fprintf('\n---------------- KPIs ----------------\n');
for k = 1:size(D,1)
    fprintf('%-52s %12.4g  %s\n',D{k,2},K.(D{k,1}),D{k,3});
end
fprintf('--------------------------------------\n');
end

function s = passStr(c)
if c, s = 'PASS'; else, s = 'FAIL'; end
end


%% ======================================================================
%                            SCENARIOS
% =======================================================================
function S = scenarioLibrary()
S = [ ...
 scn('Nominal semi-diurnal tide','Default parameters, 30 s compressed tidal cycle',struct())
 scn('Spring tide (pitch regulation)','Strong flow, rated power exceeded, pitch limits speed', ...
     struct('Vmean',2.3,'Vtide',0.9,'sigmaTurb',0.08))
 scn('Neap tide (weak flow)','Low flow, speed clipped at minimum', ...
     struct('Vmean',1.4,'Vtide',0.35))
 scn('Turbulent flow','High turbulence intensity',struct('sigmaTurb',0.25,'Tturb',0.6))
 scn('Flow gust +0.7 m/s','Step increase of the flow speed at t = 10 s', ...
     struct('Vtide',0,'Vmean',1.8,'Vstep',0.7,'tStep',10))
 scn('Grid sag 50 % (LVRT)','Balanced 50 % voltage dip with reactive support', ...
     struct('sag_on',true,'sag_depth',0.5,'t_sag',15,'d_sag',0.5))
 scn('Deep sag 90 % + phase jump','Severe dip with 30 degree phase jump', ...
     struct('sag_on',true,'sag_depth',0.9,'t_sag',15,'d_sag',0.2,'sag_phase_deg',30))
 scn('Weak grid (large Lg)','Grid inductance x10 (low short-circuit ratio)', ...
     struct('Lg',2e-3))
 scn('Reactive support +300 kvar','Q reference = +300 kvar', ...
     struct('Q_ref',3e5))
 scn('Fast tide (T = 15 s)','Accelerated tidal period, stronger dynamics', ...
     struct('Ttide',15,'Vtide',0.9))
 ]';
end

function s = scn(name,desc,ov)
s = struct('name',name,'desc',desc,'ov',ov);
end

function Pk = scenarioParams(defs,Pcur,sc)
Pk = defaultParams(defs);
for k = 1:numel(defs)
    if strcmp(defs(k).group,'Sim'), Pk.(defs(k).name) = Pcur.(defs(k).name); end
end
fn = fieldnames(sc.ov);
for k = 1:numel(fn), Pk.(fn{k}) = sc.ov.(fn{k}); end
end


%% ======================================================================
%                        PLOTTING (white background)
% =======================================================================
function c = palette()
c = [0.00 0.45 0.74
     0.85 0.33 0.10
     0.47 0.67 0.19
     0.49 0.18 0.56
     0.93 0.69 0.13
     0.30 0.75 0.93
     0.64 0.08 0.18];
end

function styleAx(ax)
try, ax.BackgroundColor = 'w'; catch, end
ax.Color = 'w';
ax.XColor = [0.15 0.15 0.15];
ax.YColor = [0.15 0.15 0.15];
ax.GridColor = [0.55 0.55 0.55];
ax.GridAlpha = 0.35;
ax.Box = 'on';
ax.FontSize = 10;
ax.LineWidth = 0.8;
grid(ax,'on');
end

function names = plotSetNames()
names = {'1  Overview','2  Hydrodynamics and pitch','3  Generator and machine converter', ...
         '4  DC link and power flow','5  Grid side and PLL','6  Waveforms and modulation'};
end

function s = sp(ttl,yl,f,leg)
s = struct('title',ttl,'yl',yl,'f',{f},'leg',{leg});
end

function specs = plotSpecs(k)
switch k
    case 1
        specs = { sp('Tidal flow speed','v [m/s]',{'v'},{})
                  sp('Rotor speed','\omega_m [rpm]',{'rpm','rpm_ref'},{'Rotor','Reference'})
                  sp('Power chain','P [kW]',{'Pm_kW','Pe_kW','Pg_kW'},{'Hydrodynamic','Generator','Grid'})
                  sp('DC-link voltage','V_{dc} [V]',{'Vdc'},{})
                  sp('Grid dq currents','I [A]',{'id_g','iq_g'},{'i_d','i_q'})
                  sp('Power coefficient','C_p [-]',{'Cp'},{}) };
    case 2
        specs = { sp('Tidal flow speed','v [m/s]',{'v'},{})
                  sp('Tip-speed ratio','\lambda [-]',{'lam'},{})
                  sp('Power coefficient','C_p [-]',{'Cp'},{})
                  sp('Blade pitch angle','\beta [deg]',{'beta'},{})
                  sp('Torques','T [kN m]',{'Tm_kNm','Te_kNm','Tref_kNm'},{'Hydrodynamic','Electromagnetic','Reference'})
                  sp('Hydrodynamic power','P_m [kW]',{'Pm_kW'},{}) };
    case 3
        specs = { sp('Stator dq currents','I [A]',{'id_m','iq_m'},{'i_d','i_q'})
                  sp('Stator dq voltages','V [V]',{'vd_m','vq_m'},{'v_d','v_q'})
                  sp('Electromagnetic torque','T [kN m]',{'Te_kNm','Tref_kNm'},{'T_e','T_{ref}'})
                  sp('Electrical frequency','f_e [Hz]',{'f_e'},{})
                  sp('Generator electrical power','P_e [kW]',{'Pe_kW'},{})
                  sp('MSC modulation index','m [-]',{'mod_m'},{}) };
    case 4
        specs = { sp('DC-link voltage','V_{dc} [V]',{'Vdc'},{})
                  sp('Power balance','P [kW]',{'Pe_kW','Pdc_in_kW','Pdc_out_kW','Pg_kW'},{'Generator','DC in','DC out','Grid'})
                  sp('Brake chopper power','P_{ch} [kW]',{'Pch_kW'},{})
                  sp('Smoothed chain efficiency','\eta [%]',{'eta_t'},{})
                  sp('Cumulative energy','E [kWh]',{'Em_cum','Eg_cum'},{'Hydrodynamic','Grid'})
                  sp('Chain losses (incl. stored energy)','P_{loss} [kW]',{'Ploss_kW'},{}) };
    case 5
        specs = { sp('d-axis grid current','I_d [A]',{'id_g','id_ref_g'},{'Measured','Reference'})
                  sp('q-axis grid current','I_q [A]',{'iq_g','iq_ref_g'},{'Measured','Reference'})
                  sp('Active and reactive power','P [kW] / Q [kvar]',{'Pg_kW','Qg_kvar'},{'P','Q'})
                  sp('Grid voltage amplitude','V_g [pu]',{'Vg_pu'},{})
                  sp('PLL frequency','f [Hz]',{'f_pll'},{})
                  sp('GSC modulation index','m [-]',{'mod_g'},{}) };
    otherwise
        specs = {};
end
end

function shadeFault(ax,P)
if P.sag_on
    try
        xregion(ax,P.t_sag,P.t_sag+P.d_sag,'FaceColor',[1 0.75 0.75],'FaceAlpha',0.45,'HandleVisibility','off');
    catch
    end
end
end

function drawSet(axs,k,R,P)
if k == 6, drawWaves(axs,R,P); return; end
cols = palette();
specs = plotSpecs(k);
for j = 1:numel(specs)
    ax = axs(j);  s = specs{j};
    cla(ax,'reset'); hold(ax,'on');
    for q = 1:numel(s.f)
        plot(ax,R.t,R.(s.f{q}),'LineWidth',1.6,'Color',cols(mod(q-1,size(cols,1))+1,:));
    end
    hold(ax,'off');
    styleAx(ax);
    title(ax,s.title,'FontSize',11,'FontWeight','bold','Color',[0.05 0.10 0.30]);
    xlabel(ax,'Time [s]'); ylabel(ax,s.yl);
    xlim(ax,[R.t(1) R.t(end)]);
    if numel(s.f) > 1
        lg = legend(ax,s.leg,'Location','best','Box','off'); lg.TextColor = [0.1 0.1 0.1];
    end
    shadeFault(ax,P);
end
end

function [a,b,c] = invPark(d,q,th)
a = d.*cos(th) - q.*sin(th);
b = d.*cos(th-2*pi/3) - q.*sin(th-2*pi/3);
c = d.*cos(th+2*pi/3) - q.*sin(th+2*pi/3);
end

function drawWaves(axs,R,P)
cols = palette();
if P.sag_on, t0 = max(R.t(1),P.t_sag-0.03); else, t0 = R.t(1) + 0.5*(R.t(end)-R.t(1)); end
t0 = min(t0,R.t(end)-0.12);
tw = (t0:1e-4:t0+0.1).';
ip = @(y,tt) interp1(R.t,y,tt,'linear','extrap');
thg = ip(R.th_pll,tw);
[ia,ib,ic] = invPark(ip(R.id_g,tw),ip(R.iq_g,tw),thg);
vg = ip(R.Vg,tw);
va = vg.*cos(thg);  vb = vg.*cos(thg-2*pi/3);  vc = vg.*cos(thg+2*pi/3);
fe = max(ip(R.f_e,t0),1);
tm = (t0:2e-4:min(t0+3/fe,R.t(end))).';
[ma,mb,mc] = invPark(ip(R.id_m,tm),ip(R.iq_m,tm),ip(R.th_e,tm));

drawLines(axs(1),tw,{ia,ib,ic},{'a','b','c'},'Grid phase currents','I [A]','Time [s]',cols);
drawLines(axs(2),tw,{va,vb,vc},{'a','b','c'},'Grid phase voltages','V [V]','Time [s]',cols);
drawLines(axs(3),tm,{ma,mb,mc},{'a','b','c'},'Stator phase currents (3 electrical cycles)','I [A]','Time [s]',cols);
drawLines(axs(4),R.t,{R.f_e},{},'Electrical frequency of the PMSG','f_e [Hz]','Time [s]',cols);
drawLines(axs(5),R.t,{R.mod_m,R.mod_g},{'MSC','GSC'},'Modulation indices','m [-]','Time [s]',cols);
drawLines(axs(6),R.t,{R.Ig_mag,R.Is_mag},{'Grid','Stator'},'Current magnitudes (dq)','|I| [A]','Time [s]',cols);
shadeFault(axs(5),P); shadeFault(axs(6),P); shadeFault(axs(4),P);
end

function drawLines(ax,x,ys,leg,ttl,yl,xl,cols)
cla(ax,'reset'); hold(ax,'on');
for q = 1:numel(ys)
    plot(ax,x,ys{q},'LineWidth',1.4,'Color',cols(mod(q-1,size(cols,1))+1,:));
end
hold(ax,'off');
styleAx(ax);
title(ax,ttl,'FontSize',11,'FontWeight','bold','Color',[0.05 0.10 0.30]);
xlabel(ax,xl); ylabel(ax,yl);
xlim(ax,[x(1) x(end)]);
if ~isempty(leg)
    lg = legend(ax,leg,'Location','best','Box','off'); lg.TextColor = [0.1 0.1 0.1];
end
end


%% ======================================================================
%                          EXPORT AND REPORT
% =======================================================================
function s = sanitize(s)
s = regexprep(strtrim(s),'[^A-Za-z0-9]+','_');
end

function s = htmlEsc(s)
s = strrep(s,'&','&amp;');
s = strrep(s,'<','&lt;');
s = strrep(s,'>','&gt;');
end

function [folder,files] = exportAllFigures(cfg,R,logfn)
stamp  = datestr(now,'yyyymmdd_HHMMSS'); %#ok<TNOW1,DATST>
folder = fullfile(cfg.outDir,['Report_' stamp]);
mkdir(folder);
names = plotSetNames();
pdf   = fullfile(folder,'TidalTurbine_Results.pdf');
files = cell(1,numel(names));
for k = 1:numel(names)
    f = figure('Visible','off','Color','w','Position',[50 50 1500 950],'InvertHardcopy','off');
    tl = tiledlayout(f,3,2,'TileSpacing','compact','Padding','compact');
    ax = gobjects(1,6);
    for j = 1:6, ax(j) = nexttile(tl); end
    drawSet(ax,k,R,R.P);
    title(tl,['Tidal turbine grid connection - ' strtrim(names{k})],'FontWeight','bold','FontSize',15);
    png = sprintf('fig%02d_%s.png',k,sanitize(names{k}));
    exportgraphics(f,fullfile(folder,png),'Resolution',160,'BackgroundColor','white');
    try
        exportgraphics(f,pdf,'Append',k>1,'BackgroundColor','white');
    catch
    end
    files{k} = png;
    close(f);
    logfn(sprintf('Figure %d/%d exported.',k,numel(names)));
end
end

function folder = exportData(cfg,R,logfn)
stamp  = datestr(now,'yyyymmdd_HHMMSS'); %#ok<TNOW1,DATST>
folder = fullfile(cfg.outDir,['Data_' stamp]);
mkdir(folder);
T = table(R.t,'VariableNames',{'t_s'});
nm = logNames();
for k = 1:numel(nm), T.(nm{k}) = R.(nm{k}); end
extra = {'rpm','Pm_kW','Pe_kW','Pg_kW','Qg_kvar','Pch_kW','eta_t','Ig_mag','Is_mag','mod_m','mod_g'};
for k = 1:numel(extra), T.(extra{k}) = R.(extra{k}); end
writetable(T,fullfile(folder,'time_series.csv'));
rows = kpiRows(R.K);
try
    writecell([{'Indicator','Value','Unit'}; rows],fullfile(folder,'kpis.xlsx'));
catch
    writecell([{'Indicator','Value','Unit'}; rows],fullfile(folder,'kpis.csv'));
end
Rsave = rmfield(R,'P'); P = R.P; %#ok<NASGU>
save(fullfile(folder,'results.mat'),'Rsave','P');
logfn(['Data exported to ' folder]);
end

function htmlFile = makeReport(cfg,R,logfn)
[folder,files] = exportAllFigures(cfg,R,logfn);
names = plotSetNames();
defs  = paramDefs();
h = {};
h{end+1} = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Tidal Turbine Grid Connection Report</title>';
h{end+1} = ['<style>body{font-family:Segoe UI,Arial,sans-serif;background:#ffffff;color:#1a1a2e;margin:30px;}' ...
    'h1{color:#0a1a38;border-bottom:3px solid #0b5fa5;padding-bottom:6px;}h2{color:#0b5fa5;margin-top:34px;}' ...
    'table{border-collapse:collapse;margin:10px 0;}td,th{border:1px solid #c8d0dc;padding:4px 12px;font-size:14px;}' ...
    'th{background:#0a1a38;color:#fff;}tr:nth-child(even){background:#f3f6fb;}' ...
    'img{max-width:100%;border:1px solid #d0d7e2;margin:8px 0;}pre{background:#f6f8fb;padding:14px;border:1px solid #d0d7e2;font-size:13px;overflow-x:auto;}' ...
    '.meta{color:#556;font-size:13px;}</style></head><body>'];
h{end+1} = '<h1>Grid-connected tidal stream turbine - simulation report</h1>';
h{end+1} = sprintf('<p class="meta">Generated %s &nbsp;|&nbsp; MATLAB %s &nbsp;|&nbsp; model: %s &nbsp;|&nbsp; wall time %.1f s</p>', ...
    datestr(now,'yyyy-mm-dd HH:MM:SS'),version('-release'),cfg.model,R.wall); %#ok<TNOW1,DATST>
h{end+1} = '<h2>Key performance indicators</h2><table><tr><th>Indicator</th><th>Value</th><th>Unit</th></tr>';
rows = kpiRows(R.K);
for k = 1:size(rows,1)
    h{end+1} = sprintf('<tr><td>%s</td><td style="text-align:right">%s</td><td>%s</td></tr>',rows{k,1},rows{k,2},rows{k,3}); %#ok<AGROW>
end
h{end+1} = '</table>';
for k = 1:numel(names)
    h{end+1} = sprintf('<h2>%s</h2><img src="%s" alt="%s">',htmlEsc(names{k}),files{k},htmlEsc(names{k})); %#ok<AGROW>
end
h{end+1} = '<h2>Parameters used</h2><table><tr><th>Group</th><th>Parameter</th><th>Description</th><th>Value</th><th>Unit</th></tr>';
for k = 1:numel(defs)
    v = R.P.(defs(k).name);
    if islogical(v), vs = char(string(v)); elseif ischar(v), vs = v; else, vs = sprintf('%.6g',v); end
    h{end+1} = sprintf('<tr><td>%s</td><td>%s</td><td>%s</td><td style="text-align:right">%s</td><td>%s</td></tr>', ...
        defs(k).group,defs(k).name,htmlEsc(defs(k).label),vs,htmlEsc(defs(k).unit)); %#ok<AGROW>
end
h{end+1} = '</table>';
h{end+1} = '<h2>Mathematical model</h2><pre>';
h{end+1} = htmlEsc(strjoin(equationsText(),newline));
h{end+1} = '</pre></body></html>';
htmlFile = fullfile(folder,'TidalTurbine_Report.html');
fid = fopen(htmlFile,'w','n','UTF-8');
fprintf(fid,'%s\n',strjoin(h,newline));
fclose(fid);
logfn(['HTML report written: ' htmlFile]);
end


%% ======================================================================
%                          MATHEMATICAL MODEL
% =======================================================================
function c = equationsText()
c = {
'=================  MATHEMATICAL MODEL USED IN THIS PROJECT  ================='
''
'1) TIDAL RESOURCE'
'   v(t)    = Vmean + Vtide*sin(2*pi*t/Ttide + phi) + Vstep*u(t - tStep) + n(t)'
'   n(t)    : band-limited white noise through 1/(Tturb*s + 1),  std = sigmaTurb'
'   P_hyd   = 0.5*rho*pi*R^2*v^3                       (power in the stream)'
'   P_Betz  = (16/27)*P_hyd                              (theoretical limit)'
''
'2) HYDROKINETIC TURBINE'
'   lambda  = R*w_m / v                                  (tip-speed ratio)'
'   1/lambda_i = 1/(lambda + 0.08*beta) - 0.035/(beta^3 + 1)'
'   Cp(lambda,beta) = c1*(c2/lambda_i - c3*beta - c4)*exp(-c5/lambda_i) + c6*lambda'
'   P_m     = 0.5*rho*pi*R^2*Cp*v^3'
'   T_m     = P_m / w_m = 0.5*rho*pi*R^3*v^2*Cp/lambda'
'   J*dw_m/dt = T_m - T_e - B*w_m                         (drive-train, 1 mass)'
'   lambda_opt, Cp_max : found numerically from  d(Cp)/d(lambda) = 0 at beta = 0'
''
'3) PITCH CONTROL (over-speed / power limitation)'
'   e_b     = w_m - w_max'
'   beta*   = sat_[0,beta_max]( Kp_b*e_b + Ki_b*Int(e_b dt) ) ,  rate limited'
'   d(beta)/dt = (beta* - beta)/tau_pitch'
'   Kp_b = 2*zeta*wn*J/K_beta ,  Ki_b = wn^2*J/K_beta ,  K_beta ~ 1.8*T_rated'
''
'4) PMSG, rotor dq frame (generator convention, currents leaving the machine)'
'   w_e     = p*w_m'
'   vd = -Rs*id - Ld*did/dt + w_e*Lq*iq'
'   vq = -Rs*iq - Lq*diq/dt - w_e*Ld*id + w_e*psi_m'
'   T_e = 1.5*p*[ psi_m*iq - (Ld - Lq)*id*iq ]'
'   P_e = 1.5*(vd*id + vq*iq)'
''
'5) MACHINE-SIDE CONVERTER CONTROL (MPPT + FOC)'
'   w*      = sat_[w_min,w_max]( lambda_opt*v / R )                   (MPPT)'
'   T*      = sat( Kp_w*(w_m - w*) + Ki_w*Int(w_m - w*) dt )'
'   Kp_w = 2*zeta*wn*J ,  Ki_w = wn^2*J'
'   iq*     = T*/Kt ,   Kt = 1.5*p*psi_m ,   id* = const (0 = MTPA for SPM)'
'   vd*     = w_e*Lq*iq - ud ,   ud = PI(id* - id)'
'   vq*     = w_e*psi_m - w_e*Ld*id - uq ,   uq = PI(iq* - iq)'
'   current PI: Kp = alpha_c*L ,  Ki = alpha_c*Rs   (pole-zero cancellation)'
''
'6) AVERAGED PWM CONVERTER'
'   |v| <= Vdc/sqrt(3)                (linear SVPWM, circular limit)'
'   tau_pwm*dv/dt = v* - v ,   tau_pwm = 1.5/f_sw         (computation + PWM delay)'
'   P_dc,MSC = eta*P_e (P_e>0) ,  P_dc,GSC = P_c/eta (P_c>0)  (conduction/switching loss)'
''
'7) DC LINK AND BRAKE CHOPPER'
'   E = 0.5*C*Vdc^2 ,   dE/dt = P_dc,MSC - P_dc,GSC - P_chop'
'   P_chop = chop_on*(Vdc^2/Rch)*sat_[0,1]( (Vdc - Vch_on)/Vch_band )'
''
'8) GRID, L FILTER AND GRID-SIDE CONVERTER (dq frame of the PLL)'
'   Vg_pk = Vll*sqrt(2/3) ,  w_g = 2*pi*f ,  Lt = Lf + Lg ,  Rt = Rf + Rg'
'   Lt*did/dt = vcd - vgd - Rt*id + w*Lt*iq'
'   Lt*diq/dt = vcq - vgq - Rt*iq - w*Lt*id'
'   P_g = 1.5*(vgd*id + vgq*iq) ,   Q_g = 1.5*(vgq*id - vgd*iq)'
'   P_c = 1.5*(vcd*id + vcq*iq)                      (converter terminal power)'
'   vcd* = vgd - w*Lf*iq + ud ,   vcq* = vgq + w*Lf*id + uq'
'   DC-voltage loop : id* = Kpv*(Vdc - Vdc*) + Kiv*Int(Vdc - Vdc*) dt'
'       K = 1.5*Vg_pk/(C*Vdc*) ,  Kpv = 2*zeta*wn/K ,  Kiv = wn^2/K'
'   reactive loop   : iq* = -Q*/(1.5*Vg_pk) - k_lvrt*I_rated*max(0,(Vg_pk - |vg|)/Vg_pk)'
'   priority limit : |id*| <= sqrt(Imax^2 - iq*^2)'
''
'9) GRID VOLTAGE EVENT AND PLL'
'   Vg(t)   = Vg_pk*(1 - sag_depth*[u(t - t_sag) - u(t - t_sag - d_sag)])'
'   theta_g = w_g*t + phi_jump*[u(t - t_sag) - u(t - t_sag - d_sag)]'
'   vgd = Vg*cos(theta_g - theta) ,   vgq = Vg*sin(theta_g - theta)'
'   w_pll = w_g + Kp_pll*vgq + Ki_pll*Int(vgq dt) ,  d(theta)/dt = w_pll'
'   Kp_pll = 2*zeta*wn/Vg_pk ,  Ki_pll = wn^2/Vg_pk'
''
'10) INVERSE PARK TRANSFORM (used for the abc waveforms)'
'   ia = id*cos(th) - iq*sin(th)'
'   ib = id*cos(th - 2*pi/3) - iq*sin(th - 2*pi/3)'
'   ic = id*cos(th + 2*pi/3) - iq*sin(th + 2*pi/3)'
''
'11) INDICATORS'
'   E_grid = Int(P_g dt) ,  E_hyd = Int(P_m dt) ,  eta = E_grid/E_hyd'
'   CF = E_grid/(P_rated*T) ,   m = |v_dq|/(Vdc/sqrt(3))'
};
end
