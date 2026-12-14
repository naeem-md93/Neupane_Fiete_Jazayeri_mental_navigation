function out = NegLogLikeNoncounter(ts_exp, tp_exp, params, ints)

wm = params(1); wp = params(2); offset = params(3);
out = -sum(log(Ptp(tp_exp-offset, ts_exp, wm, wp, ints)));
if wm < 0 || wp <0
    out = out +1000;
end


end

%%%%%%%% Low-level functions: calculating probabilities

function p = Ptp(tp, ts, wm, wp, ints)
% Calculate p(tp|ts,wm,wp)
lower = 0;
upper = max(ints)*2;
fun = @(x) Ptpte(fbls(ts, x, wm), tp, wp).*Ptmts(ts, x, wm);
p = integral(fun, lower, upper, 'ArrayValued', true, 'AbsTol', 1e-10, 'RelTol', 1e-6);
end

function te = fbls(ts, tm, wm)
c = .5846;
m= -0.1026;

   numer = integral(@(ts)(c+m*ts).*ts.*Ptmts(ts, tm, wm), min(ts), max(ts), 'ArrayValued', true, 'AbsTol', 1e-10, 'RelTol', 1e-6);
   denom = integral(@(ts)(c+m*ts).*Ptmts(ts, tm, wm), min(ts), max(ts), 'ArrayValued', true, 'AbsTol', 1e-10, 'RelTol', 1e-6);
% numer = integral(@(ts)ts.*Ptmts(ts, tm, wm), min(ts), max(ts), 'ArrayValued', true);
% denom = integral(@(ts)Ptmts(ts, tm, wm), min(ts), max(ts), 'ArrayValued', true);

te = numer./denom;

end

function p = Ptmts(ts, tm, wm)
% Calculate p(tm|ts,wm)
x = (ts-tm).^2;
  wmts2 = (wm*ts).^2;
% wmts2 = (wm*sqrt(ts)).^2;
p = 1./sqrt(2*pi*wmts2).*exp(-0.5*x./wmts2);

end

function p = Ptpte(te, tp, wp)
% Calculate p(tp|te,wp)
x = (te-tp).^2;
  wpte2 = (wp*te).^2;
% wpte2 = (wp*sqrt(te)).^2;
p = 1./sqrt(2*pi*wpte2).*exp(-0.5*x./wpte2);

end


