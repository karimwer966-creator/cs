//+------------------------------------------------------------------+
//|                        QuantumSMC_Gold_AI_v13_37.mq5             |
//|   Advanced Multi-Asset SMC + Order Flow Proxy Analysis (shell)   |
//|   المنطق في MQL5/Include/QSMC/QSMC_Core.mqh                      |
//+------------------------------------------------------------------+
#property copyright "Quantum SMC Gold AI Enterprise"
#property version   "13.37"
#property indicator_chart_window
#property indicator_buffers 12
#property indicator_plots   4
#property indicator_label1  "EMA Fast"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrDodgerBlue
#property indicator_width1  1
#property indicator_label2  "EMA Slow"
#property indicator_type2   DRAW_LINE
#property indicator_color2  clrOrangeRed
#property indicator_width2  2
#property indicator_label3  "VWAP"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrGold
#property indicator_style3  STYLE_DOT
#property indicator_label4  "Estimated POC"
#property indicator_type4   DRAW_LINE
#property indicator_color4  clrAqua
#property indicator_style4  STYLE_DASH

#include <QSMC/QSMC_Core.mqh>

//==================== INDICATOR SHELL ====================
// كل المنطق في QSMC_Core.mqh. هنا فقط: ربط المخازن + الواجهات الأربع.

int OnInit()
{
   SetIndexBuffer(0, BufEmaFast, INDICATOR_DATA);
   SetIndexBuffer(1, BufEmaSlow, INDICATOR_DATA);
   SetIndexBuffer(2, BufVWAP,    INDICATOR_DATA);
   SetIndexBuffer(3, BufPOC,     INDICATOR_DATA);
   SetIndexBuffer(4, BufDelta,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(5, BufCVD,     INDICATOR_CALCULATIONS);
   SetIndexBuffer(6, BufATR,     INDICATOR_CALCULATIONS);
   SetIndexBuffer(7, BufADX,     INDICATOR_CALCULATIONS);
   SetIndexBuffer(8, BufSig,     INDICATOR_CALCULATIONS);
   SetIndexBuffer(9, BufEntry,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(10, BufSL,     INDICATOR_CALCULATIONS);
   SetIndexBuffer(11, BufTP1,    INDICATOR_CALCULATIONS);

   ArraySetAsSeries(BufEmaFast, false); ArraySetAsSeries(BufEmaSlow, false);
   ArraySetAsSeries(BufVWAP, false);    ArraySetAsSeries(BufPOC, false);
   ArraySetAsSeries(BufDelta, false);   ArraySetAsSeries(BufCVD, false);
   ArraySetAsSeries(BufATR, false);     ArraySetAsSeries(BufADX, false);
   ArraySetAsSeries(BufSig, false);     ArraySetAsSeries(BufEntry, false);
   ArraySetAsSeries(BufSL, false);      ArraySetAsSeries(BufTP1, false);

   for(int p = 0; p < 4; p++) PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   IndicatorSetString(INDICATOR_SHORTNAME, "QuantumSMC Gold AI v13.37");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);

   return QSMC_InitEngine();
}

int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   return QSMC_Calculate(rates_total, prev_calculated, time, open, high, low, close,
                         tick_volume, volume, spread);
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   QSMC_OnChartEvent(id, lparam, dparam, sparam);
}

void OnDeinit(const int reason)
{
   QSMC_Release(reason);
}
