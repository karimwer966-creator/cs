//+------------------------------------------------------------------+
//|  QSMC_Trader.mq5 — تنفيذ إشارات QuantumSMC v13.37                |
//|  يُنسخ إلى: MQL5/Experts/QSMC_Trader.mq5                          |
//|  يحتاج:     MQL5/Include/QSMC/QSMC_Core.mqh                       |
//|                                                                  |
//|  ⚠️ التداول معطّل افتراضياً (InpEAEnableTrading = false).          |
//|     اختبره على Demo أولاً — الكود لم يُشغَّل على حساب حقيقي.       |
//+------------------------------------------------------------------+
#property copyright "Quantum SMC Gold AI Enterprise"
#property version   "13.37"
#property description "QuantumSMC execution shell — يستهلك إشارات QSMC_Core ويحوّلها لأوامر حقيقية."

#include <Trade\Trade.mqh>
#include <QSMC/QSMC_Core.mqh>

CTrade ea_trade;

input group "====== EA EXECUTION (opt-in) ======"
input bool   InpEAEnableTrading   = false;   // تفعيل التنفيذ الحقيقي
input ulong  InpEAMagic           = 20270101;
input double InpEAFixedLots       = 0.0;     // 0 = حجم المحرك المحسوب
input int    InpEAMaxPositions    = 1;
input double InpEABEAtR           = 2.0;     // نقل الوقف للتعادل عند 2R (يطابق TP1)
input double InpEATrailATR        = 0.0;     // تتبّع بعد التعادل (0 = معطّل)
input int    InpEASlippagePoints  = 20;
input double InpEAMaxSpreadATR    = 0.40;    // سقف سبريد إضافي خاص بالـ EA

#define EA_MAX_TRACK 32
ulong  ea_tk[EA_MAX_TRACK];
double ea_tk_risk[EA_MAX_TRACK];
double ea_tk_be[EA_MAX_TRACK];
int    ea_tk_n = 0;

ulong    g_ea_last_sig  = 0;
bool     g_ea_ready     = false;   // بعد أول بناء للسجل نتجاهل إشاراته التاريخية
int      g_ea_prev_calc = 0;
datetime g_ea_anchor    = 0;
datetime g_ea_last_bar  = 0;

//==================== TRACKING HELPERS ====================
int EA_FindTracked(const ulong ticket)
{
   for(int k = 0; k < ea_tk_n; k++)
      if(ea_tk[k] == ticket) return k;
   return -1;
}
void EA_TrackAdd(const ulong ticket, const double risk, const double be_trigger)
{
   if(EA_FindTracked(ticket) >= 0) return;
   if(ea_tk_n >= EA_MAX_TRACK) return;
   ea_tk[ea_tk_n]      = ticket;
   ea_tk_risk[ea_tk_n] = risk;
   ea_tk_be[ea_tk_n]   = be_trigger;
   ea_tk_n++;
}
void EA_TrackRemove(const int idx)
{
   if(idx < 0 || idx >= ea_tk_n) return;
   for(int k = idx; k < ea_tk_n - 1; k++)
   {
      ea_tk[k]      = ea_tk[k + 1];
      ea_tk_risk[k] = ea_tk_risk[k + 1];
      ea_tk_be[k]   = ea_tk_be[k + 1];
   }
   ea_tk_n--;
}
int EA_CountOwnPositions()
{
   int cnt = 0;
   for(int k = PositionsTotal() - 1; k >= 0; k--)
   {
      ulong tk = PositionGetTicket(k);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpEAMagic) continue;
      cnt++;
   }
   return cnt;
}
void EA_RegisterNewPositions()
{
   for(int k = PositionsTotal() - 1; k >= 0; k--)
   {
      ulong tk = PositionGetTicket(k);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpEAMagic) continue;
      if(EA_FindTracked(tk) >= 0) continue;
      double entry = PositionGetDouble(POSITION_PRICE_OPEN);
      double slp   = PositionGetDouble(POSITION_SL);
      double risk  = MathAbs(entry - slp);
      if(risk <= _Point) continue;
      bool is_buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double be   = is_buy ? (entry + risk * InpEABEAtR) : (entry - risk * InpEABEAtR);
      EA_TrackAdd(tk, risk, be);
   }
}

//==================== DATA SYNC ====================
void EA_SyncData()
{
   datetime t0 = iTime(_Symbol, _Period, 0);
   if(t0 <= 0) return;
   if(t0 == g_ea_last_bar && g_ea_prev_calc > 0) return;

   int want = (int)MathMax(300, InpMaxHistoryBars);
   datetime anchor = (g_ea_anchor > 0) ? g_ea_anchor
                                      : (datetime)((long)t0 - (long)PeriodSeconds() * want);
   MqlRates r[];
   ArraySetAsSeries(r, false);
   int copied = CopyRates(_Symbol, _Period, anchor, t0 + PeriodSeconds(), r);
   if(copied < 120) return;

   datetime tm[];
   double   op[], hi[], lo[], cl[];
   long     tv[], vol[];
   int      sp[];
   ArrayResize(tm, copied);  ArrayResize(op, copied);  ArrayResize(hi, copied);
   ArrayResize(lo, copied);  ArrayResize(cl, copied);  ArrayResize(tv, copied);
   ArrayResize(vol, copied); ArrayResize(sp, copied);
   for(int k = 0; k < copied; k++)
   {
      tm[k]  = r[k].time;
      op[k]  = r[k].open;
      hi[k]  = r[k].high;
      lo[k]  = r[k].low;
      cl[k]  = r[k].close;
      tv[k]  = r[k].tick_volume;
      vol[k] = r[k].real_volume;
      sp[k]  = (int)r[k].spread;
   }

   g_ea_anchor = tm[0];
   int prev = (g_ea_prev_calc > copied) ? 0 : g_ea_prev_calc;   // تقلّص السجل -> إعادة بناء
   int rc = QSMC_Calculate(copied, prev, tm, op, hi, lo, cl, tv, vol, sp);
   if(rc != copied)                // الهوستات لم تجهز بعد -> أعد المحاولة في التكة القادمة
   {
      g_ea_anchor   = 0;
      g_ea_last_bar = 0;
      return;
   }
   g_ea_prev_calc = copied;
   g_ea_last_bar  = t0;
   if(!g_ea_ready)                 // أول بناء: كل الإشارات تاريخية -> تجاهلها
   {
      g_ea_last_sig = g_signal_seq;
      g_ea_ready    = true;
      Print("[QSMC EA] history built: ", copied, " bars.");
   }
}

//==================== EXECUTION ====================
void EA_HandleNewSignal()
{
   if(g_signal_seq == 0 || g_signal_seq == g_ea_last_sig) return;
   g_ea_last_sig = g_signal_seq;

   if(!InpEAEnableTrading)
   {
      Print("[QSMC EA] signal (trading disabled): ", g_active.signal_id,
            " ", g_active.is_buy ? "BUY" : "SELL", " score=", g_active.score);
      return;
   }
   if(!g_active.active || g_active.state != SETUP_CONFIRMED) return;
   if(g_active.confirmed_bar < gN - 3) return;   // إشارة قديمة -> لا تنفيذ
   if(EA_CountOwnPositions() >= MathMax(1, InpEAMaxPositions)) return;

   bool   buy  = g_active.is_buy;
   double ask  = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double px   = buy ? ask : bid;
   if(px <= 0.0) return;

   double sp  = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
   double atr = AtrAt(gN > 1 ? gN - 2 : 0);
   if(atr > 0.0 && sp > atr * InpEAMaxSpreadATR)
   {
      Print("[QSMC EA] skipped: spread ", DoubleToString(sp, _Digits), " > ATR-based cap");
      return;
   }

   double lots = (InpEAFixedLots > 0.0) ? InpEAFixedLots : g_active.lots;
   if(lots <= 0.0) return;
   double sl = NormalizeDouble(g_active.sl,  _Digits);
   double tp = NormalizeDouble(g_active.tp2, _Digits);
   if(sl <= 0.0 || tp <= 0.0) return;

   long   stops = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double min_d = (double)stops * _Point;
   if(min_d <= 0.0) min_d = 2.0 * sp;
   if(MathAbs(px - sl) < min_d || MathAbs(tp - px) < min_d)
   {
      Print("[QSMC EA] skipped: stops closer than broker minimum");
      return;
   }

   double margin = 0.0;
   ENUM_ORDER_TYPE ot = buy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   if(!OrderCalcMargin(ot, _Symbol, lots, px, margin))
   {
      Print("[QSMC EA] skipped: margin calculation failed");
      return;
   }
   if(margin > AccountInfoDouble(ACCOUNT_MARGIN_FREE) * 0.90)
   {
      Print("[QSMC EA] skipped: free margin insufficient");
      return;
   }

   bool ok = buy ? ea_trade.Buy(lots, _Symbol, 0.0, sl, tp, "QSMC")
                 : ea_trade.Sell(lots, _Symbol, 0.0, sl, tp, "QSMC");
   if(!ok)
   {
      PrintFormat("[QSMC EA] order rejected retcode=%d (%s)",
                  ea_trade.ResultRetcode(), ea_trade.ResultRetcodeDescription());
      return;
   }

   double fill = ea_trade.ResultPrice();
   if(fill <= 0.0) fill = px;
   EA_RegisterNewPositions();          // يلتقط المركز الجديد ويسجل مخاطرته
   PrintFormat("[QSMC EA] %s %.2f lots @ %s | SL %s | TP %s | score %d | %s",
               buy ? "BUY" : "SELL", lots, DoubleToString(fill, _Digits),
               DoubleToString(sl, _Digits), DoubleToString(tp, _Digits),
               g_active.score, g_active.tags);
}

void EA_ManagePositions()
{
   EA_RegisterNewPositions();
   for(int t = ea_tk_n - 1; t >= 0; t--)
   {
      ulong tk = ea_tk[t];
      if(!PositionSelectByTicket(tk)) { EA_TrackRemove(t); continue; }
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;

      bool   is_buy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double entry  = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl     = PositionGetDouble(POSITION_SL);
      double tp     = PositionGetDouble(POSITION_TP);
      double bid    = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double ask    = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double px     = is_buy ? bid : ask;
      if(px <= 0.0) continue;

      long   stops  = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double min_d  = (double)stops * _Point;
      bool   be_set = (MathAbs(sl - entry) <= _Point * 2.0);

      if(!be_set)
      {
         double trig = ea_tk_be[t];
         bool touched = is_buy ? (px >= trig) : (px <= trig);
         if(touched)
         {
            double new_sl = NormalizeDouble(entry, _Digits);
            if(MathAbs(px - new_sl) >= min_d &&
               ea_trade.PositionModify(tk, new_sl, tp))
               PrintFormat("[QSMC EA] breakeven set on #%I64u", tk);
         }
      }
      else if(InpEATrailATR > 0.0)
      {
         double atr = AtrAt(gN > 1 ? gN - 2 : 0);
         if(atr <= 0.0) continue;
         double want = is_buy ? (px - atr * InpEATrailATR) : (px + atr * InpEATrailATR);
         bool better = is_buy ? (want > sl + _Point) : (want < sl - _Point);
         if(better && MathAbs(px - want) >= min_d &&
            ea_trade.PositionModify(tk, NormalizeDouble(want, _Digits), tp))
            PrintFormat("[QSMC EA] trailing SL #%I64u -> %s", tk, DoubleToString(want, _Digits));
      }
   }
}

//==================== LIFECYCLE ====================
int OnInit()
{
   int rc = QSMC_InitEngine();
   if(rc != INIT_SUCCEEDED) return rc;

   ea_trade.SetExpertMagicNumber(InpEAMagic);
   ea_trade.SetDeviationInPoints(InpEASlippagePoints);
   ea_trade.SetTypeFillingBySymbol(_Symbol);

   g_ea_last_sig  = g_signal_seq;
   g_ea_ready     = false;
   g_ea_prev_calc = 0;
   g_ea_anchor    = 0;
   g_ea_last_bar  = 0;
   ea_tk_n        = 0;

   Print("[QSMC EA] ready. trading=", (InpEAEnableTrading ? "ON" : "OFF"),
         " magic=", (long)InpEAMagic);
   return INIT_SUCCEEDED;
}

void OnTick()
{
   EA_SyncData();
   EA_HandleNewSignal();
   EA_ManagePositions();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   QSMC_OnChartEvent(id, lparam, dparam, sparam);
}

void OnDeinit(const int reason)
{
   QSMC_Release(reason);
   Print("[QSMC EA] stopped. reason=", reason);
}
//+------------------------------------------------------------------+
