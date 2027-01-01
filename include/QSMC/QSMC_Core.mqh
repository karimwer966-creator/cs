//+------------------------------------------------------------------+
//|  QSMC_Core.mqh — QuantumSMC engine (v13.37)                      |
//|  يُنسخ إلى: MQL5/Include/QSMC/QSMC_Core.mqh                       |
//|  يستخدمه: المؤشر (cs.mq5) والـ EA (QSMC_Trader.mq5)               |
//+------------------------------------------------------------------+
#ifndef QSMC_CORE_MQH
#define QSMC_CORE_MQH

#include <Object.mqh>
#include <Arrays\ArrayObj.mqh>

//==================== ORDER FLOW PROXY MODULE (v13.36) ====================
// Quote-tick based. NOT real bid/ask aggressor volume.
struct SBarFlow
{
   double buy, sell, delta;
   double max_delta, min_delta;   // intrabar delta extremes
   bool   from_ticks;             // false = candle-shape (CLV) fallback
};

// Same formula as the current CalcDelta, used when ticks are unavailable
void QF_ClvFlow(const double high, const double low, const double close,
                const long volume, SBarFlow &f)
{
   ZeroMemory(f);
   double rng = high - low;
   if(rng > 0.0)
      f.delta = (double)volume * ((close - low) - (high - close)) / rng;
}

// CVD divergence is only meaningful if bars q+1..p share one data source
bool QF_SameSource(const SBarFlow &flow[], const int q, const int p)
{
   // Include BOTH pivot bars in the comparison. Excluding q allowed a
   // tick-proxy pivot to be compared against a candle-proxy pivot.
   int n = ArraySize(flow);
   if(q < 0 || p < 0 || q >= p || p >= n) return false;
   bool source = flow[q].from_ticks;
   for(int k = q + 1; k <= p; k++)
      if(flow[k].from_ticks != source) return false;
   return true;
}

// Aggression one way inside the bar, then reversed before the close.
// 0.15 / 0.25 are untested starting values.
bool QF_DeltaFlip(const SBarFlow &f, const double high, const double low,
                  const double close, const bool buy)
{
   double total = f.buy + f.sell;
   if(!f.from_ticks || total <= 0.0) return false;
   double mid = (high + low) * 0.5;
   if(buy)
      return (f.min_delta <= -0.15 * total &&
              f.delta - f.min_delta >= 0.25 * total && close > mid);
   return (f.max_delta >= 0.15 * total &&
           f.max_delta - f.delta >= 0.25 * total && close < mid);
}

// Value area expanded around the POC bin of an existing volume profile
bool QF_ValueArea(const double &vp[], const int poc_bin, const long base,
                  const double step, const double pct, double &vah, double &val)
{
   vah = 0.0;
   val = 0.0;
   int size = ArraySize(vp);
   if(poc_bin < 0 || poc_bin >= size || step <= 0.0) return false;

   double total = 0.0;
   for(int b = 0; b < size; b++) total += vp[b];
   if(total <= 0.0) return false;

   int lo = poc_bin, hi = poc_bin;
   double acc = vp[poc_bin];
   while(acc < total * pct && (lo > 0 || hi < size - 1))
   {
      double up = (hi < size - 1) ? vp[hi + 1] : -1.0;
      double dn = (lo > 0) ? vp[lo - 1] : -1.0;
      if(up >= dn) { hi++; acc += vp[hi]; }
      else         { lo--; acc += vp[lo]; }
   }
   vah = (double)(base + hi + 1) * step;
   val = (double)(base + lo) * step;
   return true;
}

#define DYN        "QSMC13_"
#define POC_BINS   15000
#define MASK_COUNT 21
#define MASK_NONE  ((ulong)0)
#define MASK_BRK   ((ulong)1 << 0)
#define MASK_VOL   ((ulong)1 << 1)
#define MASK_MSS   ((ulong)1 << 2)
#define MASK_CHOCH ((ulong)1 << 3)
#define MASK_BOS   ((ulong)1 << 4)
#define MASK_SWP   ((ulong)1 << 5)
#define MASK_ABS   ((ulong)1 << 6)
#define MASK_DIV   ((ulong)1 << 7)
#define MASK_JDS   ((ulong)1 << 8)
#define MASK_DISC  ((ulong)1 << 9)
#define MASK_PREM  ((ulong)1 << 10)
#define MASK_OTE   ((ulong)1 << 11)
#define MASK_HTF   ((ulong)1 << 12)
#define MASK_POC   ((ulong)1 << 13)
#define MASK_FRSH  ((ulong)1 << 14)
#define MASK_PRV   ((ulong)1 << 15)
#define MASK_KZ    ((ulong)1 << 16)
#define MASK_PSYCH ((ulong)1 << 17)
#define MASK_OFD   ((ulong)1 << 18)   // tick data available on trigger bar
#define MASK_FLIP  ((ulong)1 << 19)   // delta flip on trigger bar
#define MASK_VA    ((ulong)1 << 20)   // zone at VAL (buy) / VAH (sell)

//==================== ENUMS ====================
enum ENUM_SETUP_STATE
{
   SETUP_NONE = 0,
   SETUP_READY,
   SETUP_RETEST,
   SETUP_CONFIRMED,
   SETUP_INVALID,
   SETUP_WIN,
   SETUP_LOSS,
   SETUP_PARTIAL
};

enum ENUM_RISK_MODE
{
   RISK_PERCENT_BALANCE = 0,
   RISK_PERCENT_EQUITY  = 1,
   RISK_FIXED_ACCOUNT_CCY = 2,
   RISK_FIXED_LOTS      = 3
};

// v13.37: نمط تحديد الأهداف
enum ENUM_TARGET_MODE
{
   TARGET_FIXED_RR = 0,     // R ثابت (InpMinRR1 / InpRR2)
   TARGET_LIQUIDITY = 1     // أقرب سيولة معاكسة (الافتراضي)
};

// v13.37: حالة السوق
enum ENUM_REGIME
{
   REGIME_UNKNOWN = 0,
   REGIME_QUIET,
   REGIME_TREND,
   REGIME_RANGE,
   REGIME_VOLATILE
};

// v13.36: قِمع القرار — لماذا لم تُنفَّذ صفقة؟
enum ENUM_BLOCK_CODE
{
   BLK_CHOP = 0,
   BLK_SPREAD,
   BLK_DEAD,
   BLK_RISK,
   BLK_LOT,
   BLK_FRICTION,
   BLK_NOTOUCH,
   BLK_NOREJECT,
   BLK_TIMEOUT,
   BLK_LEFTZONE,
   BLK_ZONEDEAD,
   BLK_QUALIFY,
   BLK_DATA,
   BLK_REGIME,
   BLK_DAILY,
   BLK_COUNT
};

//==================== INPUTS ====================
input group "====== INTERNAL ANALYSIS & LOCAL JSON TELEMETRY ======"
input bool   InpEnableAIBridge          = true; // legacy name; exports local files only, no external AI/API
input string InpAIPayloadKey            = "P";
input bool   InpExportPerfReport        = true;

input group "====== GOLD ZONE & POI ======"
input bool   InpEnableGoldPOI           = true;
input int    InpMinGoldenScore          = 85;  // v13.36: مقياس جديد غير مشبع
input int    InpMinTradeScore           = 78;  // v13.36
input int    InpMinDrawScore            = 45;  // v13.36
input int    InpMaxDrawZones            = 8;
input int    InpMaxHistoryBars          = 3000;
input double InpMaxZoneDistATR          = 3.5;
input double InpVolumeImpulseMult       = 1.35;
input double InpImpulseBodyATR          = 0.80;
input double InpGoldPsychStep           = 0.0;  // v13.36: 0 = اشتقاق تلقائي من ADR
input double InpGoldMajorStep           = 0.0;  // v13.36: 0 = اشتقاق تلقائي من ADR
input bool   InpOBFullCandle            = false;
input color  InpColorGolden             = clrGold;
input color  InpColorStrongest          = clrWhite;

input group "====== BREAKER / ROLE REVERSAL ======"
input bool   InpEnableBreakers          = true;
input color  InpColorBreakerBull        = clrDarkTurquoise;
input color  InpColorBreakerBear        = clrDeepPink;

input group "====== EXECUTION & REJECTION CONFIRMATION ======"
input double InpMinRejectionWickRatio   = 0.38;
input bool   InpRequireCloseInHalf      = true;
input double InpMinTriggerRangeATR      = 0.35;
input double InpMinRiskATR              = 0.45;
input double InpMaxRiskATR              = 3.20;
input ENUM_TARGET_MODE InpTargetMode    = TARGET_LIQUIDITY; // v13.37: هدف السيولة بدل R أعمى
input double InpMaxTargetR              = 6.0;   // أقصى مسافة للهدف بالمخاطرة (R)
input double InpTargetBufferATR         = 0.15;  // مسافة الأمان قبل مستوى السيولة (ATR)
input double InpMinRR1                  = 2.0;
input double InpRR2                     = 3.5;
input double InpSLBufferATR             = 0.55;
input int    InpRetestTimeout           = 40;
input int    InpMaxTradeBars            = 90;
input double InpTouchTolATR             = 0.25;  // v13.33: max distance from zone to confirm (ATR)
input double InpMaxSpreadATR            = 0.28;  // v13.36: السقف الحقيقي = نسبة من ATR
input double InpMaxSpreadPoints         = 320.0; // v13.36: سقف مطلق احتياطي (نقاط)
input double InpAtrFallbackPoints       = 80.0;  // v13.36: قيمة احتياطية عند فقدان ATR (0 = رفض)

input group "====== POSITION SIZING & EXECUTION COSTS ======"
input ENUM_RISK_MODE InpRiskMode        = RISK_PERCENT_BALANCE;
input double InpRiskPercent             = 1.0;
input double InpFixedRiskAccountCurrency = 100.0; // account currency, not necessarily USD
input double InpFixedLots               = 0.10;
input bool   InpSkipIfBelowMinLot       = true;  // compatibility input; risk guard always rejects oversized minimum lots
input bool   InpUseM1IntraBarSim        = true;
input double InpCommissionAccountCurrencyPerLot = 7.0; // account currency per lot
input double InpSlippagePoints          = 15.0;
input double InpMaxMarginUsePct         = 60.0;  // v13.37: أقصى استهلاك من الهامش الحر (%)
input double InpMaxDailyLossR           = 3.0;   // v13.37: قاطع خسارة يومي (R) — 0 = معطّل
input int    InpMaxConsecLosses         = 3;     // v13.37: قاطع تسلسل خسائر — 0 = معطّل

input group "====== REGIME FILTER ======"
input bool   InpUseRegimeFilter         = true;
input double InpRegimeTrendADX          = 22.0;
input double InpRegimeMinAtrPct         = 25.0;
input double InpRegimeQuietAtrPct       = 15.0;
input double InpRegimeVolatileAtrPct    = 97.0;
input double InpRegimeMaxSpreadPct      = 97.0;
input bool   InpRegimeAllowVolatile     = false;

input group "====== LIQUIDITY OBSTACLE FILTER ======"
input bool   InpEnableObstacleFilter    = true;  // v13.37: مجموع عوائق مرجّح (ليس بحث مسار)
input double InpMaxPathFriction         = 2.20;
input int    InpObstacleMinScore        = 45;    // v13.36: أي منطقة معتبرة تُحسب عائقاً

input group "====== ORDER FLOW PROXY & EXPIRATION ======"
input bool   InpEnableOrderFlow         = true;
input double InpAbsorptionVolMult       = 1.50;
input double InpAbsorptionWickRatio     = 0.50;
input bool   InpDetectCVDDivergence     = true;
input int    InpDivValidBars            = 12;
input int    InpSweepValidBars          = 36;
input int    InpAbsValidBars            = 18;
input bool   InpCalculateSessionPOC     = true;
input color  InpColorAbsBuy             = clrLime;
input color  InpColorAbsSell            = clrCrimson;
input bool   InpUseTickDelta            = true;  // v13.34: tick-rule delta (fallback: candle shape)
input int    InpTickHistoryBars         = 1500;  // v13.34: recent bars rebuilt from ticks
input int    InpMinTicksPerBar          = 20;    // v13.34
input double InpProfileStep             = 0.0;   // v13.36: 0 = اشتقاق تلقائي (ADR/240)

input group "====== DEAD ZONES & HOLIDAY CIRCUIT BREAKER ======"
input bool   InpEnableDeadZones         = true;
input bool   InpBlockInDeadTime         = true;
input bool   InpHolidayFilter           = false; // v13.36: معطّل افتراضياً (كان يحجب 22/12-03/01)
input string InpHolidayFromMMDD         = "12-24";
input string InpHolidayToMMDD           = "01-02";
input bool   InpAutoGMTOffset           = true;
input int    InpServerGMTOffset         = 2;
input string InpDeadWindowsGMT          = "21:30-00:30";  // v13.36: أزلنا 11:30-12:45 (تداخل لندن/نيويورك)
input bool   InpUseEconomicCalendar     = true;
input string InpNewsEventsGMT           = "";
input int    InpNewsBufferMin           = 25;
input double InpDeadVolRatio            = 0.50;
input bool   InpMitigationByClose       = true;
input int    InpMaxTestsBeforeDead      = 3;
input int    InpDeadZoneMaxAge          = 500;
input bool   InpShowDeadZones           = false;
input int    InpMaxDeadShown            = 3;

input group "====== ASIAN RANGE & JUDAS SWING ======"
input bool   InpTrackAsian              = true;
input int    InpAsianStartHour          = 0;
input int    InpAsianEndHour            = 7;
input int    InpLondonOpenGMT           = 7;
input int    InpLondonJudasEndGMT       = 11;
input string InpKZ1From                 = "07:00";  // v13.36: killzone 1 (GMT)
input string InpKZ1To                   = "10:30";
input string InpKZ2From                 = "12:30";  // v13.36: killzone 2 (GMT)
input string InpKZ2To                   = "16:00";

input group "====== INDICATORS & HTF FILTER ======"
input int    InpEMAFast                 = 50;
input int    InpEMASlow                 = 200;
input int    InpATRPeriod               = 14;
input int    InpADXPeriod               = 14;
input double InpADXChopLevel            = 17.5;
input ENUM_TIMEFRAMES InpHTFBiasTF      = PERIOD_H4;
input bool   InpUseHTFBias              = true;
input bool   InpRequireStructOrRev      = true;

input group "====== DASHBOARD & ALERTS ======"
input bool   InpShowMainDash            = true;
input bool   InpShowMiniDash            = true;
input int    InpPanelX                  = 12;
input int    InpPanelY                  = 12;
input bool   InpAlertConfirmed          = true;
input bool   InpAlertJudas              = true;

input group "====== SMART NARRATIVE ENGINE (SNE) ======"
input bool   InpEnableSmartAnalyst      = true;
input int    InpSmartSwingStrength      = 3;
input int    InpSmartLookback           = 400;
input double InpClimaxATRMult           = 1.9;
input double InpClimaxWickRatio         = 0.42;
input int    InpMomentumWindow          = 14;
input bool   InpSmartShowPanel          = true;

input group "====== MARKET BATTLE / MTF STRUCTURE ======"
input bool   InpEnableBattleNarrative   = true;
input bool   InpShowMTFStructureMatrix  = true;
input int    InpMTFStructureLookback    = 240;
input int    InpMTFSwingStrength        = 3;
input int    InpBattleVolumeLookback    = 20;
input double InpBattleImpulseBodyRatio  = 0.58;
input double InpBattleRejectionWick     = 0.42;
input double InpBattleHighVolMultiple   = 1.50;

//==================== TYPES ====================
class CStruct : public CObject
{
public:
   datetime from_t, to_t;
   double   price;
   bool     bullish;
   string   type;
   CStruct() : from_t(0), to_t(0), price(0.0), bullish(true), type("") {}
};

class CZone : public CObject
{
public:
   string   id, origin, dead_reason, type;
   ulong    mask;
   bool     is_fvg, bullish, dead, has_left, inside_prev, high_vol, judas_conf;
   int      bar, born, break_bar, sweep_bar, tests, abs_bar, div_bar, score;
   double   top, bot, sweep_price;
   double   rank_cache;
   CZone()
   {
      id = ""; origin = ""; dead_reason = ""; type = "OB"; mask = MASK_NONE;
      is_fvg = false; bullish = true; dead = false;
      has_left = false; inside_prev = false; high_vol = false; judas_conf = false;
      bar = 0; born = 0; break_bar = -1; sweep_bar = -1;
      tests = 0; abs_bar = -1; div_bar = -1; score = 0;
      top = 0.0; bot = 0.0; sweep_price = 0.0; rank_cache = -9999.0;
   }
};

class CLiq : public CObject
{
public:
   int      bar, swept_bar;
   datetime time;
   double   price;
   bool     is_high, swept, is_asian;
   CLiq() { bar = 0; swept_bar = -1; time = 0; price = 0.0; is_high = true; swept = false; is_asian = false; }
};

struct SSetup
{
   bool             active, is_buy, tp1_hit;
   ENUM_SETUP_STATE state;
   ulong            mask;
   string           signal_id, zone_id, tags, grade;
   datetime         created_time, retest_time, confirmed_time;
   int              created_bar, retest_bar, confirmed_bar;
   double           zone_top, zone_bottom, entry, sl, tp1, tp2;
   double           lots, risk_usd, risk_pct, cost_entry_r, cost_comm_r;
   int              confidence, score;
};

struct SClosedTrade
{
   bool             valid, is_buy;
   ENUM_SETUP_STATE outcome;
   string           signal_id, grade;
   int              score, closed_bar;
   datetime         closed_time;
   double           gross_r, net_r, lots;
};

struct SStatBucket
{
   int    trades, wins, losses;
   double gross_r, net_r;
};

struct SMark
{
   datetime t;
   double   price;
   bool     buy;
   bool     is_abs;
};

struct SSNESwing
{
   int      bar;
   datetime time;
   double   price;
   bool     is_high;
};

struct SSNEContext
{
   datetime bar_time;
   int      bar_idx;
   string   structure_trend;
   double   major_high, major_low;
   int      hh_count, hl_count, lh_count, ll_count;
   string   phase, climax, momentum_fading, hidden_divergence, adx_decay, adx_strength, mtf_str;
   string   demand_zone_1, demand_zone_2, supply_zone_1, supply_zone_2;
   string   scenario_base, scenario_alt, scenario_invalidation;
   string   chk_trend, chk_mom, chk_poi, chk_kz, chk_holiday;
   string   verdict;
   bool     reversal_window_open;
   bool     is_ready;
};

#define MARKET_MTF_COUNT 6
struct SMTFStructure
{
   ENUM_TIMEFRAMES tf;
   string          name;
   string          structure;
   int             bias;
   int             ema_bias;
   double          last_swing_high, last_swing_low;
   datetime        closed_bar_time;
   bool            ready;
};

//==================== GLOBALS ====================
double BufEmaFast[], BufEmaSlow[], BufVWAP[], BufPOC[];
double BufDelta[], BufCVD[], BufATR[], BufADX[];
double BufSig[], BufEntry[], BufSL[], BufTP1[];

// v13.37: في المؤشر تكون المخازن مربوطة بالتيرمينال (الحجم يديره التيرمينال)،
// وفي الـ EA هي مصفوفات عادية تحتاج تحجيمًا قبل الكتابة.
void EnsureCalcBuffers(const int size)
{
   if(ArraySize(BufPOC)   < size) ArrayResize(BufPOC,   size);
   if(ArraySize(BufVWAP)  < size) ArrayResize(BufVWAP,  size);
   if(ArraySize(BufDelta) < size) ArrayResize(BufDelta, size);
   if(ArraySize(BufCVD)   < size) ArrayResize(BufCVD,   size);
   if(ArraySize(BufSig)   < size) ArrayResize(BufSig,   size);
   if(ArraySize(BufEntry) < size) ArrayResize(BufEntry, size);
   if(ArraySize(BufSL)    < size) ArrayResize(BufSL,    size);
   if(ArraySize(BufTP1)   < size) ArrayResize(BufTP1,   size);
}

int    hEmaFast = INVALID_HANDLE, hEmaSlow = INVALID_HANDLE;
int    hATR = INVALID_HANDLE, hADX = INVALID_HANDLE;
int    hMACD_SNE = INVALID_HANDLE, hADX_W1_SNE = INVALID_HANDLE;
int    hADX_D1_SNE = INVALID_HANDLE, hADX_H4_SNE = INVALID_HANDLE;

datetime gT[];
double   gO[], gH[], gL[], gC[];
long     gV[];
int      gS[];
int      gN = 0;

SMark       g_marks[];
SBarFlow    g_flow[];
datetime    g_htf_shift = 0;
datetime    g_last_proc_time = 0;
datetime    g_first_bar_time = 0;
datetime    g_last_m5_attempt = 0;
int         g_dash_main_h = 0;
string      g_bull_origin = "", g_bear_origin = "";
int         g_bull_sweep = -1, g_bear_sweep = -1;
double      g_bull_sweep_px = 0.0, g_bear_sweep_px = 0.0;

int         g_st_n = 0, g_st_win = 0, g_st_loss = 0, g_st_time = 0, g_st_ambig = 0;
int         g_st_tp2_wins = 0, g_st_partial_wins = 0, g_st_m1_resolved = 0;
int         g_hist_seq = 0;
double      g_st_sum_r = 0.0, g_st_gross_r = 0.0;
double      g_st_gross_win_r = 0.0, g_st_gross_loss_r = 0.0;
double      g_st_net_win_r = 0.0, g_st_net_loss_r = 0.0;
double      g_st_peak_r = 0.0, g_st_max_dd_r = 0.0;
int         g_st_cur_streak = 0, g_st_max_win_streak = 0, g_st_max_loss_streak = 0;
double      g_tr_risk = 0.0, g_tr_cost = 0.0;
double      g_tr_rr1 = 0.0, g_tr_rr2 = 0.0;
int         g_last_closed_bar = -1;

SStatBucket g_score_buckets[6];
SStatBucket g_grade_stats[5];
SStatBucket g_factor_stats[MASK_COUNT];

CArrayObj    m_structs, m_zones, m_liq;
SSetup       g_active;
SClosedTrade g_last_trade;
string       g_used[];
string       g_blocker = "";
bool         g_tester = false;

double      g_atr = 0.0, g_adx = 0.0;
int         g_trend = 0;
double      g_sw_hi = 0.0, g_sw_lo = 0.0;
int         g_sw_hi_bar = -1, g_sw_lo_bar = -1;
bool        g_sw_hi_broken = false, g_sw_lo_broken = false;
int         g_bull_break = -1, g_bear_break = -1;
int         g_bull_leg = -1, g_bear_leg = -1;
int         g_piv_lo = -1, g_piv_hi = -1;
int         g_div = 0, g_div_bar = -1;
int         g_abs = 0, g_abs_bar = -1;

double      g_vp[];
long        g_vp_day = -1, g_vp_base = 0;
int         g_vp_best = -1;
double      g_poc = 0.0;
double      g_live_vwap_pv = 0.0, g_live_vwap_v = 0.0;
long        g_live_vwap_day = -1;

long        g_asia_day = -1;
double      g_asia_hi = 0.0, g_asia_lo = 0.0;
bool        g_asia_done = false, g_asia_swept_hi = false, g_asia_swept_lo = false;
bool        g_asia_pending_hi = false, g_asia_pending_lo = false;
bool        g_judas_detected = false;
string      g_judas_type = "";

int         g_htf_bias = 0;
double      g_htf_mid = 0.0;
double      g_d1_open = 0.0;
double      g_rng_hi = 0.0, g_rng_lo = 0.0, g_rng_eq = 0.0;
bool        g_rng_ok = false;
double      g_adr = 0.0, g_adr_pct = 0.0;
double      g_key[8];
int         g_key_n = 0;

int         g_gmt_off = 0;
int         g_dw_a[16], g_dw_b[16], g_dw_n = 0;
datetime    g_news[];
datetime    g_news_loaded = 0;
datetime    g_news_last_try = 0;
bool        g_dead_time = false, g_dead_vol = false;
string      g_dead_why = "";

// v13.36
int         g_kz1_a = 420, g_kz1_b = 630, g_kz2_a = 750, g_kz2_b = 960;  // دقائق GMT
int         g_cvd_from = 1;          // أول شمعة يبدأ عندها تسلسل CVD صالح
double      g_vp_step = 0.0;         // خط بن البروفايل المثبّت لليوم الحالي
bool        g_atr_fallback = false;  // صحيح إذا فُقد ATR خلال الشمعة الجارية
int         g_block_cnt[BLK_COUNT];  // عدّادات أسباب الرفض

// v13.37
ENUM_REGIME g_regime = REGIME_UNKNOWN;
string      g_regime_txt = "N/A";
double      g_atr_pct = 50.0, g_spread_pct = 50.0;
int         g_mkt_bias = 0;
long        g_day_key = -1;
double      g_day_r = 0.0;
int         g_day_losses = 0;
ulong       g_signal_seq = 0;        // يزيد عند كل تأكيد (يستخدمه الـ EA)
int         hMTFEma8[MARKET_MTF_COUNT];
int         hMTFEma21[MARKET_MTF_COUNT];
int         g_bias = 0;
string      g_best_buy = "", g_best_sell = "", g_best_all = "";

SSNEContext   g_sne;
SMTFStructure g_mtf[MARKET_MTF_COUNT];
int           g_mtf_vote = 0;
int           g_mtf_agreement = 0;
string        g_mtf_consensus = "UNAVAILABLE";
string        g_mtf_row1 = "MTF: waiting for history";
string        g_mtf_row2 = "";

string      g_battle_label = "WAITING FOR M5 DATA";
string      g_battle_story = "Waiting for a closed M5 candle";
string      g_battle_next = "Wait for price to reach a meaningful zone";
string      g_battle_sequence = "N/A";
int         g_battle_direction = 0;
datetime    g_battle_time = 0;
double      g_battle_body_ratio = 0.0;
double      g_battle_upper_wick = 0.0;
double      g_battle_lower_wick = 0.0;
double      g_battle_close_location = 0.0;
double      g_battle_relative_volume = 0.0;
double      g_battle_delta_proxy = 0.0;

void ExportAIPayload(const string event_type = "MANUAL_SNAPSHOT");
void ExportPerformanceAndCalibrationReports(const bool force = false);
void DrawHistoricalSignal(const SSetup &s);
void Background(const string name, const ENUM_BASE_CORNER corner, const int x, const int y, const int w, const int h);
void Panel(const string name, const ENUM_BASE_CORNER corner, const int x, const int y, const string txt, const color col);

//==================== SAFE STRUCT RESETTERS ====================
void ResetSetup(SSetup &s)
{
   s.active = false;
   s.is_buy = false;
   s.tp1_hit = false;
   s.state = SETUP_NONE;
   s.mask = MASK_NONE;
   s.signal_id = "";
   s.zone_id = "";
   s.tags = "";
   s.grade = "";
   s.created_time = 0;
   s.retest_time = 0;
   s.confirmed_time = 0;
   s.created_bar = -1;
   s.retest_bar = -1;
   s.confirmed_bar = -1;
   s.zone_top = 0.0;
   s.zone_bottom = 0.0;
   s.entry = 0.0;
   s.sl = 0.0;
   s.tp1 = 0.0;
   s.tp2 = 0.0;
   s.lots = 0.0;
   s.risk_usd = 0.0;
   s.risk_pct = 0.0;
   s.cost_entry_r = 0.0;
   s.cost_comm_r = 0.0;
   s.confidence = 0;
   s.score = 0;
}

void ResetClosedTrade(SClosedTrade &t)
{
   t.valid = false;
   t.is_buy = false;
   t.outcome = SETUP_NONE;
   t.signal_id = "";
   t.grade = "";
   t.score = 0;
   t.closed_bar = -1;
   t.closed_time = 0;
   t.gross_r = 0.0;
   t.net_r = 0.0;
   t.lots = 0.0;
}

void ResetSNE(SSNEContext &s)
{
   s.bar_time = 0;
   s.bar_idx = -1;
   s.structure_trend = "";
   s.major_high = 0.0;
   s.major_low = 0.0;
   s.hh_count = 0; s.hl_count = 0; s.lh_count = 0; s.ll_count = 0;
   s.phase = ""; s.climax = ""; s.momentum_fading = "";
   s.hidden_divergence = ""; s.adx_decay = ""; s.adx_strength = ""; s.mtf_str = "";
   s.demand_zone_1 = ""; s.demand_zone_2 = "";
   s.supply_zone_1 = ""; s.supply_zone_2 = "";
   s.scenario_base = ""; s.scenario_alt = ""; s.scenario_invalidation = "";
   s.chk_trend = ""; s.chk_mom = ""; s.chk_poi = ""; s.chk_kz = ""; s.chk_holiday = "";
   s.verdict = "";
   s.reversal_window_open = false;
   s.is_ready = false;
}

void ResetBucket(SStatBucket &b)
{
   b.trades = 0; b.wins = 0; b.losses = 0;
   b.gross_r = 0.0; b.net_r = 0.0;
}

void ResetEngineState()
{
   m_zones.Clear();
   m_structs.Clear();
   m_liq.Clear();
   ObjectsDeleteAll(0, "QSMC13_HIST_");
   ObjectsDeleteAll(0, "QSMC13_Z_");
   ObjectsDeleteAll(0, "QSMC13_TR_");
   ArrayResize(g_used, 0);
   ArrayResize(g_marks, 0);
   ArrayResize(g_flow, 0);
   ArrayResize(g_vp, 0);
   ResetSetup(g_active);
   ResetClosedTrade(g_last_trade);
   ResetSNE(g_sne);

   g_last_proc_time = 0;
   g_last_m5_attempt = 0;
   g_last_closed_bar = -1;
   g_htf_shift = 0;
   g_htf_bias = 0;
   g_htf_mid = 0.0;

   g_st_n = 0; g_st_win = 0; g_st_loss = 0; g_st_time = 0; g_st_ambig = 0;
   g_st_tp2_wins = 0; g_st_partial_wins = 0; g_st_m1_resolved = 0;
   g_hist_seq = 0;
   g_st_sum_r = 0.0; g_st_gross_r = 0.0;
   g_st_gross_win_r = 0.0; g_st_gross_loss_r = 0.0;
   g_st_net_win_r = 0.0; g_st_net_loss_r = 0.0;
   g_st_peak_r = 0.0; g_st_max_dd_r = 0.0;
   g_st_cur_streak = 0; g_st_max_win_streak = 0; g_st_max_loss_streak = 0;
   g_tr_risk = 0.0; g_tr_cost = 0.0;
   g_tr_rr1 = 0.0; g_tr_rr2 = 0.0;

   for(int i = 0; i < 6; i++)          ResetBucket(g_score_buckets[i]);
   for(int i = 0; i < 5; i++)          ResetBucket(g_grade_stats[i]);
   for(int i = 0; i < MASK_COUNT; i++) ResetBucket(g_factor_stats[i]);

   g_atr = 0.0; g_adx = 0.0; g_trend = 0; g_bias = 0;
   g_sw_hi = 0.0; g_sw_lo = 0.0; g_sw_hi_bar = -1; g_sw_lo_bar = -1;
   g_sw_hi_broken = false; g_sw_lo_broken = false;
   g_bull_break = -1; g_bear_break = -1; g_bull_leg = -1; g_bear_leg = -1;
   g_bull_origin = ""; g_bear_origin = "";
   g_bull_sweep = -1; g_bear_sweep = -1; g_bull_sweep_px = 0.0; g_bear_sweep_px = 0.0;
   g_piv_lo = -1; g_piv_hi = -1;
   g_div = 0; g_div_bar = -1; g_abs = 0; g_abs_bar = -1;
   g_vp_day = -1; g_vp_base = 0; g_vp_best = -1; g_poc = 0.0;
   g_live_vwap_pv = 0.0; g_live_vwap_v = 0.0; g_live_vwap_day = -1;
   g_asia_day = -1; g_asia_hi = 0.0; g_asia_lo = 0.0;
   g_asia_done = false; g_asia_swept_hi = false; g_asia_swept_lo = false;
   g_asia_pending_hi = false; g_asia_pending_lo = false;
   g_judas_detected = false; g_judas_type = "";
   g_d1_open = 0.0; g_rng_hi = 0.0; g_rng_lo = 0.0; g_rng_eq = 0.0; g_rng_ok = false;
   g_adr = 0.0; g_adr_pct = 0.0; g_key_n = 0;
   g_dead_time = false; g_dead_vol = false; g_dead_why = "";
   g_best_buy = ""; g_best_sell = ""; g_best_all = "";
   g_blocker = "";
   g_cvd_from = 1; g_vp_step = 0.0; g_atr_fallback = false;
   ArrayInitialize(g_block_cnt, 0);
   g_regime = REGIME_UNKNOWN; g_regime_txt = "N/A";
   g_atr_pct = 50.0; g_spread_pct = 50.0; g_mkt_bias = 0;
   g_day_key = -1; g_day_r = 0.0; g_day_losses = 0;

   g_mtf_vote = 0;
   g_mtf_agreement = 0;
   g_mtf_consensus = "UNAVAILABLE";
   g_mtf_row1 = "MTF: waiting for history";
   g_mtf_row2 = "";
   g_battle_label = "WAITING FOR M5 DATA";
   g_battle_story = "Waiting for a closed M5 candle";
   g_battle_next = "Wait for price to reach a meaningful zone";
   g_battle_sequence = "N/A";
   g_battle_direction = 0;
   g_battle_time = 0;
   g_battle_body_ratio = 0.0;
   g_battle_upper_wick = 0.0;
   g_battle_lower_wick = 0.0;
   g_battle_close_location = 0.0;
   g_battle_relative_volume = 0.0;
   g_battle_delta_proxy = 0.0;

   for(int m = 0; m < MARKET_MTF_COUNT; m++)
   {
      g_mtf[m].tf = PERIOD_CURRENT;
      g_mtf[m].name = "";
      g_mtf[m].bias = 0;
      g_mtf[m].ema_bias = 0;
      g_mtf[m].structure = "N/A";
      g_mtf[m].last_swing_high = 0.0;
      g_mtf[m].last_swing_low = 0.0;
      g_mtf[m].closed_bar_time = 0;
      g_mtf[m].ready = false;
   }
}

string MaskBitName(const int bit)
{
   switch(bit)
   {
      case 0:  return "BRK";
      case 1:  return "VOL";
      case 2:  return "MSS";
      case 3:  return "CHOCH";
      case 4:  return "BOS";
      case 5:  return "SWP";
      case 6:  return "ABS";
      case 7:  return "DIV";
      case 8:  return "JDS";
      case 9:  return "DISC";
      case 10: return "PREM";
      case 11: return "OTE";
      case 12: return "HTF";
      case 13: return "POC";
      case 14: return "FRSH";
      case 15: return "PRV";
      case 16: return "KZ";
      case 17: return "PSY";
      case 18: return "OFD";
      case 19: return "FLIP";
      case 20: return "VA";
   }
   return "UNK";
}

string MaskToString(const ulong mask)
{
   string res = "";
   for(int b = 0; b < MASK_COUNT; b++)
   {
      if((mask & ((ulong)1 << b)) != 0)
         res += "[" + MaskBitName(b) + "]";
   }
   return res;
}

//==================== UTILITIES ====================
double AtrAt(const int i)
{
   double a = (i >= 0 && i < ArraySize(BufATR)) ? BufATR[i] : 0.0;
   if(a <= 0.0 || a == EMPTY_VALUE || !MathIsValidNumber(a))
   {
      // v13.36: لا نُخفي فشل البيانات — قيمة احتياطية + علم يمنع إنشاء إشارة
      g_atr_fallback = true;
      a = _Point * MathMax(1.0, InpAtrFallbackPoints);
   }
   return a;
}

// v13.36: تقريب إلى 1/2/5 × 10^k (أرقام "دائرية" بأي أداة)
double SnapRound(const double v)
{
   if(v <= 0.0 || !MathIsValidNumber(v)) return 0.0;
   double mag = MathPow(10.0, MathFloor(MathLog10(v)));
   if(mag <= 0.0) return v;
   double m = v / mag;
   if(m < 1.5)      m = 1.0;
   else if(m < 3.5) m = 2.0;
   else if(m < 7.5) m = 5.0;
   else             m = 10.0;
   return NormalizeDouble(m * mag, _Digits);
}
double AtrOrRangeProxy()
{
   if(g_adr > _Point) return g_adr;              // متوسط المدى اليومي
   double a = AtrAt(gN > 1 ? gN - 2 : 0);
   return MathMax(a * 4.0, _Point * 100.0);      // تقريب معقول قبل جهوزية D1
}
double PsychStepMinor()
{
   if(InpGoldPsychStep > 0.0) return InpGoldPsychStep;
   return SnapRound(AtrOrRangeProxy() / 10.0);
}
double PsychStepMajor()
{
   if(InpGoldMajorStep > 0.0) return InpGoldMajorStep;
   return SnapRound(AtrOrRangeProxy() / 2.0);
}
double ProfileStepForSymbol()
{
   if(InpProfileStep > 0.0) return InpProfileStep;
   return NormalizeDouble(MathMax(_Point, SnapRound(AtrOrRangeProxy() / 240.0)), _Digits);
}
double AdxAt(const int i)
{
   double a = (i >= 0 && i < ArraySize(BufADX)) ? BufADX[i] : 0.0;
   if(a < 0.0 || a == EMPTY_VALUE) a = 0.0;
   return a;
}
long DayKey(const datetime t) { return (long)t / 86400; }
string GradeOf(const int s)
{
   // v13.36: معايرة على المقياس غير المشبع
   if(s >= 92) return "S+";
   if(s >= 88) return "A+";
   if(s >= 82) return "A";
   if(s >= 70) return "B";
   return "C";
}
int GradeIndex(const string g)
{
   if(g == "S+") return 0;
   if(g == "A+") return 1;
   if(g == "A")  return 2;
   if(g == "B")  return 3;
   return 4;
}
string GradeByIndex(const int idx)
{
   switch(idx)
   {
      case 0: return "S+";
      case 1: return "A+";
      case 2: return "A";
      case 3: return "B";
   }
   return "C";
}
int ScoreBucketIndex(const int score)
{
   if(score < 50) return 0;
   if(score < 60) return 1;
   if(score < 70) return 2;
   if(score < 80) return 3;
   if(score < 90) return 4;
   return 5;
}
string ScoreBucketName(const int idx)
{
   switch(idx)
   {
      case 0: return "<50";
      case 1: return "50-59";
      case 2: return "60-69";
      case 3: return "70-79";
      case 4: return "80-89";
   }
   return "90-100";
}
string StateName(const ENUM_SETUP_STATE s)
{
   switch(s)
   {
      case SETUP_READY:     return "READY";
      case SETUP_RETEST:    return "RETESTING ZONE";
      case SETUP_CONFIRMED: return "CONFIRMED EXECUTION";
      case SETUP_INVALID:   return "INVALIDATED / TIMEOUT";
      case SETUP_WIN:       return "TARGET 2 HIT (FULL WIN)";
      case SETUP_LOSS:      return "STOPPED OUT";
      case SETUP_PARTIAL:   return "TP1 HIT -> BE/RUNNER EXIT";
   }
   return "STANDBY";
}
CZone *FindZone(const string id)
{
   if(id == "") return NULL;
   for(int i = 0; i < m_zones.Total(); i++)
   {
      CZone *z = m_zones.At(i);
      if(z != NULL && z.id == id) return z;
   }
   return NULL;
}
bool IsUsed(const string id)
{
   for(int i = ArraySize(g_used) - 1; i >= 0; i--)
      if(g_used[i] == id) return true;
   return false;
}
void MarkUsed(const string id)
{
   if(id == "" || IsUsed(id)) return;
   int n = ArraySize(g_used);
   ArrayResize(g_used, n + 1, 64);
   g_used[n] = id;
}
bool IsFractalHigh(const int i, const int n)
{
   if(i - n < 0 || i + n >= gN) return false;
   for(int k = 1; k <= n; k++)
      if(gH[i] <= gH[i - k] || gH[i] <= gH[i + k]) return false;
   return true;
}
bool IsFractalLow(const int i, const int n)
{
   if(i - n < 0 || i + n >= gN) return false;
   for(int k = 1; k <= n; k++)
      if(gL[i] >= gL[i - k] || gL[i] >= gL[i + k]) return false;
   return true;
}
double AvgVol(const int i, const int len = 20)
{
   if(i < len) return 0.0;
   double s = 0.0;
   for(int k = i - len; k < i; k++) s += (double)gV[k];
   return s / len;
}

//==================== POSITION SIZING & COSTS ====================
double PriceUnitValuePerLot()
{
   double tick_sz = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   // Prefer the loss-side tick value for stop-loss risk; fall back only
   // when the broker does not publish it.
   double tick_val = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
   if(tick_val <= 0.0)
      tick_val = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   if(tick_sz <= 0.0 || tick_val <= 0.0 || !MathIsValidNumber(tick_sz) || !MathIsValidNumber(tick_val))
      return 0.0;
   return tick_val / tick_sz;
}

int VolumeDigitsFromStep(const double step)
{
   if(step <= 0.0) return 2;
   for(int digits = 0; digits <= 8; digits++)
      if(MathAbs(NormalizeDouble(step, digits) - step) < 1e-10) return digits;
   return 8;
}

void ComputePositionSizing(const double risk_price, double &out_lots,
                           double &out_risk_account_ccy, double &out_risk_pct,
                           double &out_comm_r)
{
   out_lots = 0.0;
   out_risk_account_ccy = 0.0;
   out_risk_pct = 0.0;
   out_comm_r = 0.0;

   if(risk_price <= _Point || !MathIsValidNumber(risk_price)) return;

   double unit_val = PriceUnitValuePerLot();
   // Fail closed. Never substitute the broker minimum lot when the
   // monetary value of the stop distance cannot be established.
   if(unit_val <= 0.0) return;

   double risk_per_lot = risk_price * unit_val;
   if(risk_per_lot <= 0.0 || !MathIsValidNumber(risk_per_lot)) return;

   double bal = AccountInfoDouble(ACCOUNT_BALANCE);
   double eq  = AccountInfoDouble(ACCOUNT_EQUITY);
   double vmin  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double vstep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(bal <= 0.0 || eq <= 0.0 || vmin <= 0.0 || vmax < vmin || vstep <= 0.0) return;

   double raw_lots = InpFixedLots;
   if(InpRiskMode != RISK_FIXED_LOTS)
   {
      double target_risk = 0.0;
      if(InpRiskMode == RISK_PERCENT_BALANCE)
         target_risk = bal * (InpRiskPercent / 100.0);
      else if(InpRiskMode == RISK_PERCENT_EQUITY)
         target_risk = eq * (InpRiskPercent / 100.0);
      else if(InpRiskMode == RISK_FIXED_ACCOUNT_CCY)
         target_risk = InpFixedRiskAccountCurrency;
      if(target_risk <= 0.0 || !MathIsValidNumber(target_risk)) return;
      raw_lots = target_risk / risk_per_lot;
   }

   if(raw_lots <= 0.0 || !MathIsValidNumber(raw_lots)) return;
   // Always reject a minimum-lot size that exceeds the requested risk.
   // The legacy toggle is retained for preset compatibility but cannot
   // override this safety guard.
   if(InpRiskMode != RISK_FIXED_LOTS && raw_lots < vmin - 1e-10)
      return;

   // Round DOWN to the broker's volume step so risk is not increased.
   double stepped = MathFloor(raw_lots / vstep + 1e-10) * vstep;
   if(stepped < vmin) return;
   if(stepped > vmax) stepped = MathFloor(vmax / vstep + 1e-10) * vstep;
   int vol_digits = VolumeDigitsFromStep(vstep);
   stepped = NormalizeDouble(stepped, vol_digits);
   if(stepped < vmin || stepped > vmax) return;

   // v13.37: فحص الهامش الحر قبل قبول الحجم
   double margin_need = 0.0;
   double px_ref = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(px_ref > 0.0 && InpMaxMarginUsePct > 0.0 &&
      OrderCalcMargin(ORDER_TYPE_BUY, _Symbol, stepped, px_ref, margin_need) &&
      margin_need > 0.0)
   {
      double free_margin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
      double margin_cap  = free_margin * InpMaxMarginUsePct / 100.0;
      if(free_margin > 0.0 && margin_need > margin_cap)
      {
         double scaled = MathFloor(margin_cap / margin_need * stepped / vstep + 1e-10) * vstep;
         scaled = NormalizeDouble(scaled, vol_digits);
         if(scaled < vmin) return;      // لا هامش كافٍ -> ارفض
         stepped = scaled;
      }
   }

   out_lots = stepped;
   out_risk_account_ccy = out_lots * risk_per_lot;
   // v13.36: النسبة تُقاس على الأساس الصحيح (رصيد/إكويتي حسب الوضع)
   double pct_base = (InpRiskMode == RISK_PERCENT_EQUITY) ? eq : bal;
   out_risk_pct = (pct_base > 0.0) ? (out_risk_account_ccy / pct_base) * 100.0 : 0.0;
   if(InpCommissionAccountCurrencyPerLot > 0.0)
      out_comm_r = InpCommissionAccountCurrencyPerLot / risk_per_lot;
}

string JsonPrice(const double value)
{
   if(!MathIsValidNumber(value)) return "null";
   return DoubleToString(value, _Digits);
}

//==================== TIME / NEWS / SESSION ====================
int ParseMMDD(const string s)
{
   string p[];
   if(StringSplit(s, '-', p) != 2) return -1;
   int m = (int)StringToInteger(p[0]);
   int d = (int)StringToInteger(p[1]);
   if(m < 1 || m > 12 || d < 1 || d > 31) return -1;
   return m * 100 + d;
}
bool IsHolidaySeason(const datetime t)
{
   // v13.36: نطاق قابل للتحكم (MM-DD) ومعطّل افتراضياً، ويدعم عبور رأس السنة
   if(!InpHolidayFilter) return false;
   int from = ParseMMDD(InpHolidayFromMMDD);
   int to   = ParseMMDD(InpHolidayToMMDD);
   if(from < 0 || to < 0) return false;
   MqlDateTime dt;
   TimeToStruct(t, dt);
   int md = dt.mon * 100 + dt.day;
   if(from <= to) return (md >= from && md <= to);
   return (md >= from || md <= to);
}
int ParseHHMM(string s)
{
   StringTrimLeft(s);
   StringTrimRight(s);
   string p[];
   if(StringSplit(s, ':', p) != 2) return -1;
   int h = (int)StringToInteger(p[0]);
   int m = (int)StringToInteger(p[1]);
   if(h < 0 || h > 24 || m < 0 || m > 59) return -1;
   return (h % 24) * 60 + m;
}
void ParseDeadWindows()
{
   g_dw_n = 0;
   string parts[];
   int n = StringSplit(InpDeadWindowsGMT, ',', parts);
   for(int i = 0; i < n && g_dw_n < 16; i++)
   {
      string se[];
      if(StringSplit(parts[i], '-', se) != 2) continue;
      int a = ParseHHMM(se[0]), b = ParseHHMM(se[1]);
      if(a < 0 || b < 0) continue;
      g_dw_a[g_dw_n] = a;
      g_dw_b[g_dw_n] = b;
      g_dw_n++;
   }
}
void AddNews(const datetime gmt)
{
   int n = ArraySize(g_news);
   ArrayResize(g_news, n + 1, 64);
   g_news[n] = gmt;
}
void LoadNews()
{
   g_news_last_try = TimeLocal();
   ArrayResize(g_news, 0);
   string parts[];
   int n = StringSplit(InpNewsEventsGMT, ';', parts);
   for(int i = 0; i < n; i++)
   {
      StringTrimLeft(parts[i]);
      StringTrimRight(parts[i]);
      if(StringLen(parts[i]) < 10) continue;
      datetime d = StringToTime(parts[i]);
      if(d > 0) AddNews(d);
   }
   bool calendar_ok = true;
   if(InpUseEconomicCalendar && !g_tester)
   {
      MqlCalendarValue vals[];
      datetime now = TimeTradeServer();
      if(now <= 0) now = TimeCurrent();
      if(now > 0)
      {
         int cnt = CalendarValueHistory(vals, now - 120 * 86400, now + 3 * 86400, NULL, "USD");
         if(cnt > 0)
         {
            for(int i = 0; i < cnt; i++)
            {
               MqlCalendarEvent ev;
               if(CalendarEventById(vals[i].event_id, ev) && ev.importance == CALENDAR_IMPORTANCE_HIGH)
                  AddNews(vals[i].time - g_gmt_off);
            }
         }
         else
         {
            calendar_ok = false;
         }
      }
      else
      {
         calendar_ok = false;
      }
   }
   if(calendar_ok)
      g_news_loaded = TimeCurrent();
}
void UpdateGMTOffset()
{
   if(InpAutoGMTOffset && !g_tester && TimeTradeServer() > 0 && TimeGMT() > 0)
   {
      int h = (int)MathRound((double)(TimeTradeServer() - TimeGMT()) / 3600.0);
      if(h >= -12 && h <= 14)
      {
         g_gmt_off = h * 3600;
         return;
      }
   }
   g_gmt_off = InpServerGMTOffset * 3600;
}
bool IsDeadTime(const datetime server_t, string &why)
{
   why = "";
   if(!InpEnableDeadZones || PeriodSeconds() >= 86400) return false;
   if(IsHolidaySeason(server_t)) { why = "HOLIDAY RECESS"; return true; }
   datetime gmt = server_t - g_gmt_off;
   MqlDateTime dt;
   TimeToStruct(gmt, dt);
   int m = dt.hour * 60 + dt.min;
   for(int i = 0; i < g_dw_n; i++)
   {
      int a = g_dw_a[i], b = g_dw_b[i];
      bool in_window = (a <= b) ? (m >= a && m < b) : (m >= a || m < b);
      if(in_window)
      {
         why = StringFormat("DEAD %02d:%02d-%02d:%02d GMT", a / 60, a % 60, b / 60, b % 60);
         return true;
      }
   }
   for(int i = 0; i < ArraySize(g_news); i++)
   {
      if(MathAbs((double)((long)gmt - (long)g_news[i])) <= InpNewsBufferMin * 60)
      {
         why = "NEWS " + TimeToString(g_news[i], TIME_MINUTES) + " GMT";
         return true;
      }
   }
   return false;
}
bool IsDeadVol(const int i)
{
   if(!InpEnableDeadZones || InpDeadVolRatio <= 0.0 || i < 80) return false;
   double s = 0.0, l = 0.0;
   for(int k = i - 63; k <= i; k++)
   {
      double tr = MathMax(gH[k], gC[k - 1]) - MathMin(gL[k], gC[k - 1]);
      if(k >= i - 13) s += tr;
      else l += tr;
   }
   return (l > 0.0 && s / 14.0 < (l / 50.0) * InpDeadVolRatio);
}
bool IsInKillzone(const datetime server_t)
{
   // v13.36: النوافذ من المدخلات (تعالج مشكلة التوقيت الصيفي)
   MqlDateTime dt;
   TimeToStruct(server_t - g_gmt_off, dt);
   int m = dt.hour * 60 + dt.min;
   bool in1 = (g_kz1_a < g_kz1_b) ? (m >= g_kz1_a && m <= g_kz1_b) : (m >= g_kz1_a || m <= g_kz1_b);
   bool in2 = (g_kz2_a < g_kz2_b) ? (m >= g_kz2_a && m <= g_kz2_b) : (m >= g_kz2_a || m <= g_kz2_b);
   return (in1 || in2);
}

//==================== ORDER FLOW PROXY / PROFILE ====================
void EnsureFlowArray()
{
   int sz = ArraySize(g_flow);
   if(sz < gN)
   {
      ArrayResize(g_flow, gN, 1024);
      for(int k = sz; k < gN; k++) ZeroMemory(g_flow[k]);
   }
}

// v13.36: بناء تدفق كل الشموع من التكات في مرور واحد (بدل نداء لكل شمعة).
// Tick rule على منتصف السعر: mid up = buy، mid down = sell، بلا تغيير = نفس الجهة.
int QF_BuildTickFlowRange(const string symbol, const int first_bar, const int last_bar)
{
   EnsureFlowArray();
   if(!InpEnableOrderFlow || !InpUseTickDelta) return 0;
   if(first_bar < 1 || last_bar >= gN || first_bar > last_bar) return 0;

   for(int i = first_bar; i <= last_bar; i++)
   {
      g_flow[i].buy = 0.0;       g_flow[i].sell = 0.0;      g_flow[i].delta = 0.0;
      g_flow[i].max_delta = 0.0; g_flow[i].min_delta = 0.0; g_flow[i].from_ticks = false;
   }

   MqlTick tk[];
   ArraySetAsSeries(tk, false);
   ulong from_ms = (ulong)gT[first_bar] * 1000;
   ulong to_ms   = ((ulong)gT[last_bar] + (ulong)PeriodSeconds()) * 1000 - 1;
   int n = CopyTicksRange(symbol, tk, COPY_TICKS_ALL, from_ms, to_ms);
   if(n <= 0) return 0;                    // لا تكات (نمذجة غير Real Ticks) -> CLV

   double eps = SymbolInfoDouble(symbol, SYMBOL_POINT) * 0.1;
   double prev_mid = 0.0;
   int    dir = 0;
   int    b = first_bar;
   for(int k = 0; k < n && b <= last_bar; k++)
   {
      if(tk[k].bid <= 0.0 || tk[k].ask <= 0.0) continue;
      while(b < last_bar && (long)tk[k].time >= (long)gT[b] + PeriodSeconds())
      {
         b++;
         dir = 0;
         prev_mid = 0.0;
      }
      double mid = (tk[k].bid + tk[k].ask) * 0.5;
      if(prev_mid > 0.0)
      {
         if(mid > prev_mid + eps)      dir = 1;
         else if(mid < prev_mid - eps) dir = -1;
         if(dir > 0)      g_flow[b].buy  += 1.0;
         else if(dir < 0) g_flow[b].sell += 1.0;
         double d = g_flow[b].buy - g_flow[b].sell;
         g_flow[b].max_delta = MathMax(g_flow[b].max_delta, d);
         g_flow[b].min_delta = MathMin(g_flow[b].min_delta, d);
      }
      prev_mid = mid;
   }

   int ok_count = 0;
   for(int i = first_bar; i <= last_bar; i++)
   {
      g_flow[i].delta = g_flow[i].buy - g_flow[i].sell;
      g_flow[i].from_ticks = (g_flow[i].buy + g_flow[i].sell >= InpMinTicksPerBar);
      if(g_flow[i].from_ticks) ok_count++;
   }
   return ok_count;
}

void CalcDelta(const int i)
{
   // v13.36: O(1) — التدفق بُني مسبقاً بواسطة QF_BuildTickFlowRange
   if(i < 0) return;
   EnsureFlowArray();
   if(i >= gN) return;
   SBarFlow f = g_flow[i];
   if(InpEnableOrderFlow && !f.from_ticks)
      QF_ClvFlow(gH[i], gL[i], gC[i], gV[i], f);   // fallback: شكل الشمعة (CLV)
   g_flow[i]   = f;
   BufDelta[i] = f.delta;
   BufCVD[i]   = (i > 0 && DayKey(gT[i]) == DayKey(gT[i - 1])) ? BufCVD[i - 1] + f.delta : f.delta;
}
void UpdatePOC(const int i)
{
   BufPOC[i] = EMPTY_VALUE;
   if(!InpCalculateSessionPOC || i < 0 || i >= gN) return;
   double mid = (gH[i] + gL[i]) * 0.5;
   if(mid <= 0.0) return;
   if(DayKey(gT[i]) != g_vp_day)
   {
      g_vp_day  = DayKey(gT[i]);
      g_vp_step = ProfileStepForSymbol();   // v13.36: خط البن يُثبَّت لليوم كامل
      ArrayResize(g_vp, POC_BINS);
      ArrayInitialize(g_vp, 0.0);
      g_vp_base = (long)MathFloor(mid / g_vp_step) - POC_BINS / 2;
      g_vp_best = -1;
      g_poc     = 0.0;                      // v13.36: لا نورّث POC من اليوم السابق
   }
   double step = g_vp_step;
   if(step <= 0.0) return;
   double vol = (double)gV[i];
   if(vol <= 0.0)
   {
      if(g_vp_best >= 0) BufPOC[i] = g_poc;
      return;
   }
   int bin_low  = (int)((long)MathFloor(gL[i] / step) - g_vp_base);
   int bin_high = (int)((long)MathFloor(gH[i] / step) - g_vp_base);
   bin_low  = MathMax(0, MathMin(POC_BINS - 1, bin_low));
   bin_high = MathMax(0, MathMin(POC_BINS - 1, bin_high));
   if(bin_high >= bin_low)
   {
      double vol_per_bin = vol / (double)(bin_high - bin_low + 1);
      for(int b = bin_low; b <= bin_high; b++)
      {
         g_vp[b] += vol_per_bin;
         if(g_vp_best < 0 || g_vp[b] > g_vp[g_vp_best]) g_vp_best = b;
      }
   }
   if(g_vp_best >= 0)
   {
      g_poc = (g_vp_base + g_vp_best + 0.5) * step;
      BufPOC[i] = g_poc;
   }
}
int AbsorptionAt(const int i)
{
   if(!InpEnableOrderFlow) return 0;
   double avg = AvgVol(i);
   double rng = gH[i] - gL[i];
   if(avg <= 0.0 || rng <= 0.0 || (double)gV[i] < avg * InpAbsorptionVolMult) return 0;
   if(MathAbs(gC[i] - gO[i]) > rng * 0.38) return 0;
   if((MathMin(gO[i], gC[i]) - gL[i]) / rng >= InpAbsorptionWickRatio) return 1;
   if((gH[i] - MathMax(gO[i], gC[i])) / rng >= InpAbsorptionWickRatio) return -1;
   return 0;
}
void UpdateDivergence(const int i)
{
   if(!InpEnableOrderFlow || !InpDetectCVDDivergence) return;
   int p = i - 3;
   if(p < 1) return;
   for(int side = 0; side < 2; side++)
   {
      bool is_low = (side == 0);
      if(is_low ? !IsFractalLow(p, 3) : !IsFractalHigh(p, 3)) continue;
      int q = is_low ? g_piv_lo : g_piv_hi;
      // v13.36: لا مقارنة قبل أن يبدأ تسلسل CVD الصالح (كان يبدأ من صفر)
      if(q >= g_cvd_from + 5 && DayKey(gT[q]) == DayKey(gT[p]) && QF_SameSource(g_flow, q, p))
      {
         bool reg_div = is_low ? (gL[p] < gL[q] && BufCVD[p] > BufCVD[q])
                               : (gH[p] > gH[q] && BufCVD[p] < BufCVD[q]);
         bool hid_div = is_low ? (gL[p] > gL[q] && BufCVD[p] < BufCVD[q])
                               : (gH[p] < gH[q] && BufCVD[p] > BufCVD[q]);
         if(reg_div || hid_div)
         {
            g_div = is_low ? 1 : -1;
            g_div_bar = i;
            double px = is_low ? gL[p] : gH[p];
            for(int k = 0; k < m_zones.Total(); k++)
            {
               CZone *z = m_zones.At(k);
               if(z != NULL && !z.dead && z.bullish == is_low && px >= z.bot && px <= z.top)
                  z.div_bar = i;
            }
         }
      }
      if(is_low) g_piv_lo = p;
      else g_piv_hi = p;
   }
}

//==================== LIQUIDITY & JUDAS ====================
void AddLiq(const int bar, const double price, const bool is_high, const bool asian)
{
   if(bar < 0 || bar >= gN) return;
   double tol = MathMax(AtrAt(bar) * 0.12, _Point * 8.0);
   if(!asian)
   {
      for(int j = 0; j < m_liq.Total(); j++)
      {
         CLiq *q = m_liq.At(j);
         if(q != NULL && !q.swept && q.is_high == is_high && MathAbs(q.price - price) <= tol)
            return;
      }
   }
   CLiq *n = new CLiq();
   n.bar = bar; n.time = gT[bar]; n.price = price; n.is_high = is_high; n.is_asian = asian;
   m_liq.Add(n);
}
void TagJudasZones(const bool bullish_judas)
{
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z == NULL || z.dead) continue;
      if(DayKey(gT[z.born] - g_gmt_off) == g_asia_day && z.bullish == bullish_judas)
         z.judas_conf = true;
   }
}
void UpdateAsiaAndJudas(const int i, const bool live)
{
   if(!InpTrackAsian) return;
   datetime gmt = gT[i] - g_gmt_off;
   MqlDateTime dt;
   TimeToStruct(gmt, dt);
   if(DayKey(gmt) != g_asia_day)
   {
      g_asia_day = DayKey(gmt);
      g_asia_hi = 0.0; g_asia_lo = 0.0; g_asia_done = false;
      g_asia_swept_hi = false; g_asia_swept_lo = false;
      g_asia_pending_hi = false; g_asia_pending_lo = false;
      g_judas_detected = false; g_judas_type = "";
   }
   bool in_asia = (InpAsianStartHour <= InpAsianEndHour)
                  ? (dt.hour >= InpAsianStartHour && dt.hour < InpAsianEndHour)
                  : (dt.hour >= InpAsianStartHour || dt.hour < InpAsianEndHour);
   if(in_asia)
   {
      if(g_asia_hi == 0.0 || gH[i] > g_asia_hi) g_asia_hi = gH[i];
      if(g_asia_lo == 0.0 || gL[i] < g_asia_lo) g_asia_lo = gL[i];
   }
   else if(g_asia_hi > 0.0 && g_asia_lo > 0.0)
   {
      if(!g_asia_done)
      {
         int liq_bar = MathMax(0, i - 1);
         AddLiq(liq_bar, g_asia_hi, true, true);
         AddLiq(liq_bar, g_asia_lo, false, true);
         g_asia_done = true;
      }
      bool in_judas_window = (InpLondonOpenGMT <= InpLondonJudasEndGMT)
                             ? (dt.hour >= InpLondonOpenGMT && dt.hour < InpLondonJudasEndGMT)
                             : (dt.hour >= InpLondonOpenGMT || dt.hour < InpLondonJudasEndGMT);
      if(in_judas_window && !g_judas_detected)
      {
         if(gH[i] > g_asia_hi) g_asia_pending_hi = true;
         if(gL[i] < g_asia_lo) g_asia_pending_lo = true;
         if(g_asia_pending_hi && gC[i] < g_asia_hi)
         {
            g_asia_swept_hi = true;
            g_judas_detected = true;
            g_judas_type = "JUDAS_BEAR";
            TagJudasZones(false);
            if(live && InpAlertJudas && !g_tester)
               Alert(StringFormat("[QSMC JUDAS SWING] %s Swept Asia High @ %s -> Bearish Manipulation", _Symbol, DoubleToString(g_asia_hi, _Digits)));
         }
         else if(g_asia_pending_lo && gC[i] > g_asia_lo)
         {
            g_asia_swept_lo = true;
            g_judas_detected = true;
            g_judas_type = "JUDAS_BULL";
            TagJudasZones(true);
            if(live && InpAlertJudas && !g_tester)
               Alert(StringFormat("[QSMC JUDAS SWING] %s Swept Asia Low @ %s -> Bullish Manipulation", _Symbol, DoubleToString(g_asia_lo, _Digits)));
         }
      }
      if(gH[i] > g_asia_hi) g_asia_swept_hi = true;
      if(gL[i] < g_asia_lo) g_asia_swept_lo = true;
   }
}
void UpdateLiquidity(const int i)
{
   int n = 2;
   int p = i - n;
   if(p >= n)
   {
      if(IsFractalHigh(p, n)) AddLiq(p, gH[p], true, false);
      if(IsFractalLow(p, n))  AddLiq(p, gL[p], false, false);
   }
   for(int j = m_liq.Total() - 1; j >= 0; j--)
   {
      CLiq *q = m_liq.At(j);
      if(q == NULL) continue;
      if(q.swept)
      {
         if(i - q.swept_bar > InpSweepValidBars)
            m_liq.Delete(j);
         continue;
      }
      if(q.bar >= i) continue;
      bool pierced = q.is_high ? (gH[i] > q.price) : (gL[i] < q.price);
      if(pierced)
      {
         bool rejected = q.is_high ? (gC[i] < q.price) : (gC[i] > q.price);
         if(rejected)
         {
            q.swept = true;
            q.swept_bar = i;
         }
         else
         {
            m_liq.Delete(j);
         }
      }
      else if(i - q.bar > 90)
      {
         m_liq.Delete(j);
      }
   }
   while(m_liq.Total() > 50) m_liq.Delete(0);
}
bool FindSweep(const bool want_low, const int from, const int to, int &bar, double &price)
{
   bar = -1;
   price = 0.0;
   for(int j = 0; j < m_liq.Total(); j++)
   {
      CLiq *q = m_liq.At(j);
      if(q == NULL || !q.swept || q.is_high == want_low) continue;
      if(q.swept_bar < from || q.swept_bar > to || q.swept_bar <= bar) continue;
      if(to - q.swept_bar > InpSweepValidBars) continue;
      bar = q.swept_bar;
      price = q.price;
   }
   return (bar >= 0);
}

//==================== ZONE ENGINE ====================
void UpdateZoneBar(CZone *z, const int i, const bool count_tests = true)
{
   if(z == NULL || z.dead) return;
   bool through = InpMitigationByClose
                  ? (z.bullish ? gC[i] < z.bot : gC[i] > z.top)
                  : (z.bullish ? gL[i] < z.bot : gH[i] > z.top);
   bool inside = (gL[i] <= z.top && gH[i] >= z.bot);
   if(through)
   {
      if(count_tests && InpEnableBreakers && !z.is_fvg && z.type != "BREAKER")
      {
         bool dir_ok = z.bullish ? (gC[i] < gO[i]) : (gC[i] > gO[i]);
         double body = MathAbs(gC[i] - gO[i]);
         double rng  = gH[i] - gL[i];
         if(dir_ok && body >= AtrAt(i) * InpImpulseBodyATR && (rng > 0.0 && body / rng >= 0.65))
         {
            string brk_id = z.id + "_BRK";
            if(FindZone(brk_id) == NULL)
            {
               z.id = brk_id;
               z.type = "BREAKER";
               z.origin = (z.origin != "" ? "BRK:" + z.origin : "BREAKER");
               z.bullish = !z.bullish;
               z.dead = false;
               z.tests = 0;
               z.has_left = false;
               z.inside_prev = false;
               z.born = i;
               z.break_bar = i;
               z.sweep_bar = -1;
               z.abs_bar = -1;
               z.div_bar = -1;
               z.judas_conf = (g_judas_detected && DayKey(gT[i] - g_gmt_off) == g_asia_day &&
                               ((g_judas_type == "JUDAS_BULL" && z.bullish) ||
                                (g_judas_type == "JUDAS_BEAR" && !z.bullish)));
               return;
            }
         }
      }
      z.dead = true;
      z.dead_reason = "MITIGATED";
      return;
   }
   if(!count_tests) return;
   if(z.has_left && inside && !z.inside_prev) z.tests++;
   if(z.bullish ? gL[i] > z.top : gH[i] < z.bot) z.has_left = true;
   z.inside_prev = inside;
   if(!InpEnableDeadZones) return;
   if(InpMaxTestsBeforeDead > 0 && z.tests >= InpMaxTestsBeforeDead)
   {
      z.dead = true;
      z.dead_reason = "EXHAUSTED";
   }
   else if(InpDeadZoneMaxAge > 0 && i - z.born > InpDeadZoneMaxAge)
   {
      z.dead = true;
      z.dead_reason = "EXPIRED";
   }
}
CZone *NewZone(const bool is_fvg, const bool bullish, const int bar, const int born,
               const double top, const double bot, const int first_check)
{
   if(bar < 0 || bar >= gN || top <= bot) return NULL;
   string id = StringFormat("%s%s_%I64d", is_fvg ? "F" : "O", bullish ? "B" : "S", (long)gT[bar]);
   CZone *old = FindZone(id);
   if(old != NULL) return old;
   CZone *z = new CZone();
   z.id = id;
   z.type = is_fvg ? "FVG" : "OB";
   z.is_fvg = is_fvg;
   z.bullish = bullish;
   z.bar = bar;
   z.born = born;
   z.top = top;
   z.bot = bot;
   if(g_judas_detected && DayKey(gT[born] - g_gmt_off) == g_asia_day)
   {
      if((g_judas_type == "JUDAS_BULL" && bullish) || (g_judas_type == "JUDAS_BEAR" && !bullish))
         z.judas_conf = true;
   }
   for(int k = first_check; k <= born; k++)
      UpdateZoneBar(z, k, false);
   m_zones.Add(z);
   return z;
}
void LinkZone(CZone *z, const string origin, const int break_bar, const int sweep_bar, const double sweep_price)
{
   if(z == NULL || z.type == "BREAKER") return;
   z.origin = origin;
   z.break_bar = break_bar;
   z.sweep_bar = sweep_bar;
   z.sweep_price = sweep_price;
}
void OnBreak(const int i, const bool bullish, const int swing_bar, const double swing_price)
{
   string type = ((bullish && g_trend < 0) || (!bullish && g_trend > 0)) ? "CHOCH" : "BOS";
   int sweep_bar = -1;
   double sweep_price = 0.0;
   bool swept = FindSweep(bullish, i - MathMin(18, InpSweepValidBars), i, sweep_bar, sweep_price);
   int ext = swing_bar;
   for(int k = swing_bar; k <= i; k++)
      if(bullish ? gL[k] < gL[ext] : gH[k] > gH[ext]) ext = k;
   bool has_disp = false;
   for(int k = ext + 1; k <= i; k++)
   {
      double body = bullish ? (gC[k] - gO[k]) : (gO[k] - gC[k]);
      double rng  = gH[k] - gL[k];
      if(body >= AtrAt(k) * InpImpulseBodyATR && (rng > 0.0 && body / rng >= 0.65))
      {
         has_disp = true;
         break;
      }
   }
   if(type == "CHOCH" && swept && has_disp)
      type = "MSS";
   CStruct *st = new CStruct();
   st.from_t = gT[swing_bar];
   st.to_t = gT[i];
   st.price = swing_price;
   st.bullish = bullish;
   st.type = type;
   m_structs.Add(st);
   while(m_structs.Total() > 25) m_structs.Delete(0);
   g_trend = bullish ? 1 : -1;
   if(bullish)
   {
      g_bull_break = i; g_bull_leg = ext; g_bull_origin = type;
      g_bull_sweep = sweep_bar; g_bull_sweep_px = sweep_price;
   }
   else
   {
      g_bear_break = i; g_bear_leg = ext; g_bear_origin = type;
      g_bear_sweep = sweep_bar; g_bear_sweep_px = sweep_price;
   }
   int ob = -1;
   for(int k = ext; k >= MathMax(0, ext - 25); k--)
      if(bullish ? gC[k] < gO[k] : gC[k] > gO[k]) { ob = k; break; }
   if(ob >= 0 && ob < i)
   {
      bool body_imp = false, vol_imp = false;
      for(int k = ob + 1; k <= i; k++)
      {
         double body = bullish ? (gC[k] - gO[k]) : (gO[k] - gC[k]);
         double rng  = gH[k] - gL[k];
         if(body >= AtrAt(k) * InpImpulseBodyATR && (rng > 0.0 && body / rng >= 0.65))
            body_imp = true;
         double avg = AvgVol(k);
         if(avg > 0.0 && (double)gV[k] >= avg * InpVolumeImpulseMult)
            vol_imp = true;
      }
      double top = InpOBFullCandle ? gH[ob] : (bullish ? gO[ob] : gH[ob]);
      double bot = InpOBFullCandle ? gL[ob] : (bullish ? gL[ob] : gO[ob]);
      double h = top - bot;
      double a = AtrAt(i);
      if(body_imp && h >= a * 0.08 && h <= a * 2.5)
      {
         CZone *z = NewZone(false, bullish, ob, i, top, bot, ob + 2);
         if(z != NULL)
         {
            z.high_vol = vol_imp;
            LinkZone(z, type, i, sweep_bar, sweep_price);
         }
      }
   }
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z != NULL && z.is_fvg && !z.dead && z.bullish == bullish && z.bar >= ext && z.bar <= i)
         LinkZone(z, type, i, sweep_bar, sweep_price);
   }
}
void UpdateStructure(const int i)
{
   int n = 3;
   int p = i - n;
   if(p >= n)
   {
      if(IsFractalHigh(p, n)) { g_sw_hi = gH[p]; g_sw_hi_bar = p; g_sw_hi_broken = false; }
      if(IsFractalLow(p, n))  { g_sw_lo = gL[p]; g_sw_lo_bar = p; g_sw_lo_broken = false; }
   }
   if(g_sw_hi_bar >= 0 && !g_sw_hi_broken && gC[i] > g_sw_hi)
   {
      g_sw_hi_broken = true;
      OnBreak(i, true, g_sw_hi_bar, g_sw_hi);
   }
   if(g_sw_lo_bar >= 0 && !g_sw_lo_broken && gC[i] < g_sw_lo)
   {
      g_sw_lo_broken = true;
      OnBreak(i, false, g_sw_lo_bar, g_sw_lo);
   }
}
void DetectFVG(const int i)
{
   if(i < 2) return;
   for(int side = 0; side < 2; side++)
   {
      bool bull = (side == 0);
      double top = bull ? gL[i] : gL[i - 2];
      double bot = bull ? gH[i - 2] : gH[i];
      if(top - bot <= 0.0 || top - bot < AtrAt(i) * 0.28) continue;
      CZone *z = NewZone(true, bull, i - 1, i, top, bot, i);
      if(z == NULL) continue;
      z.high_vol = (MathAbs(gC[i - 1] - gO[i - 1]) >= AtrAt(i - 1) * 0.65);
      int brk = bull ? g_bull_break : g_bear_break;
      int leg = bull ? g_bull_leg : g_bear_leg;
      int swp = bull ? g_bull_sweep : g_bear_sweep;
      if(swp >= 0 && i - swp > InpSweepValidBars) swp = -1;
      if(brk >= 0 && z.bar >= leg && z.bar <= brk)
         LinkZone(z, bull ? g_bull_origin : g_bear_origin, brk,
                  swp, bull ? g_bull_sweep_px : g_bear_sweep_px);
   }
}
void AddMark(const datetime t, const double price, const bool buy, const bool is_abs)
{
   int m = ArraySize(g_marks);
   ArrayResize(g_marks, m + 1, 64);
   g_marks[m].t = t;
   g_marks[m].price = price;
   g_marks[m].buy = buy;
   g_marks[m].is_abs = is_abs;
   if(ArraySize(g_marks) > 500)
      ArrayRemove(g_marks, 0, ArraySize(g_marks) - 500);
}
void ProcessBar(const int i, const bool live)
{
   g_atr_fallback = false;   // v13.36: يُضبط لكل شمعة قبل قراءة أي ATR
   BufSig[i] = EMPTY_VALUE;
   BufEntry[i] = EMPTY_VALUE;
   BufSL[i]  = EMPTY_VALUE;
   BufTP1[i] = EMPTY_VALUE;

   if(g_abs_bar >= 0 && i - g_abs_bar > InpAbsValidBars)
   {
      g_abs = 0;
      g_abs_bar = -1;
   }
   if(g_div_bar >= 0 && i - g_div_bar > InpDivValidBars)
   {
      g_div = 0;
      g_div_bar = -1;
   }
   if(g_bull_sweep >= 0 && i - g_bull_sweep > InpSweepValidBars)
      g_bull_sweep = -1;
   if(g_bear_sweep >= 0 && i - g_bear_sweep > InpSweepValidBars)
      g_bear_sweep = -1;

   CalcDelta(i);
   UpdatePOC(i);
   UpdateAsiaAndJudas(i, live);
   UpdateLiquidity(i);
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z != NULL && z.born < i) UpdateZoneBar(z, i, true);
   }
   UpdateStructure(i);
   DetectFVG(i);
   int ab = AbsorptionAt(i);
   if(ab != 0)
   {
      g_abs = ab;
      g_abs_bar = i;
      bool matched_zone = false;
      for(int k = 0; k < m_zones.Total(); k++)
      {
         CZone *z = m_zones.At(k);
         if(z == NULL || z.dead || z.born >= i || z.bullish != (ab > 0)) continue;
         if(gL[i] > z.top || gH[i] < z.bot) continue;
         z.abs_bar = i;
         matched_zone = true;
      }
      if(matched_zone)
         AddMark(gT[i], ab > 0 ? gL[i] : gH[i], ab > 0, true);
   }
   UpdateDivergence(i);
   for(int k = m_zones.Total() - 1; k >= 0; k--)
   {
      CZone *z = m_zones.At(k);
      if(z == NULL) continue;
      int max_age = z.is_fvg ? 90 : 550;
      if(i - z.born > max_age && !z.dead)
      {
         z.dead = true;
         z.dead_reason = "EXPIRED";
      }
      if(z.dead && (!InpShowDeadZones || i - z.born > max_age + 50))
         m_zones.Delete(k);
   }
}

//==================== CONTEXT & SCORING ====================
datetime DecisionTime(const int i)
{
   return (i + 1 < gN) ? gT[i + 1] : gT[i] + PeriodSeconds();
}
void ComputeHTF(const int i)
{
   int raw_shift = iBarShift(_Symbol, InpHTFBiasTF, DecisionTime(i));
   if(raw_shift < 0) return;
   int shift = raw_shift + 1;
   datetime stamp = iTime(_Symbol, InpHTFBiasTF, shift);
   if(stamp <= 0 || (g_htf_shift == stamp && g_htf_shift > 0)) return;
   g_htf_bias = 0;
   g_htf_mid = 0.0;
   g_htf_shift = 0;
   double c[];
   if(CopyClose(_Symbol, InpHTFBiasTF, shift, 20, c) != 20) return;
   double f = 0.0, s = 0.0;
   for(int k = 0; k < 20; k++)
   {
      s += c[k];
      if(k >= 15) f += c[k];
   }
   f /= 5.0;
   s /= 20.0;
   g_htf_bias = (f > s) ? 1 : (f < s ? -1 : 0);
   double h[], l[];
   int a = CopyHigh(_Symbol, InpHTFBiasTF, shift, 50, h);
   int b = CopyLow(_Symbol, InpHTFBiasTF, shift, 50, l);
   if(a >= 20 && b >= 20)
      g_htf_mid = (h[ArrayMaximum(h)] + l[ArrayMinimum(l)]) * 0.5;
   g_htf_shift = stamp;
}
void ComputeADR()
{
   g_adr = 0.0;
   g_adr_pct = 0.0;
   double sum = 0.0;
   int cnt = 0;
   for(int k = 1; k <= 14; k++)
   {
      double hi = iHigh(_Symbol, PERIOD_D1, k);
      double lo = iLow(_Symbol, PERIOD_D1, k);
      if(hi > lo && hi > 0.0) { sum += (hi - lo); cnt++; }
   }
   if(cnt > 0) g_adr = sum / cnt;
   if(g_adr > 0.0)
   {
      double cur_hi = iHigh(_Symbol, PERIOD_D1, 0);
      double cur_lo = iLow(_Symbol, PERIOD_D1, 0);
      if(cur_hi > cur_lo) g_adr_pct = (cur_hi - cur_lo) / g_adr * 100.0;
   }
}
void RefreshKeyLevels(const int i)
{
   g_key_n = 0;
   int d = iBarShift(_Symbol, PERIOD_D1, DecisionTime(i));
   if(d >= 0)
   {
      g_d1_open = iOpen(_Symbol, PERIOD_D1, d);
      double pdh = iHigh(_Symbol, PERIOD_D1, d + 1);
      double pdl = iLow(_Symbol, PERIOD_D1, d + 1);
      if(pdh > 0.0 && g_key_n < 8) g_key[g_key_n++] = pdh;
      if(pdl > 0.0 && g_key_n < 8) g_key[g_key_n++] = pdl;
   }
   if(g_asia_done)
   {
      if(g_asia_hi > 0.0 && g_key_n < 8) g_key[g_key_n++] = g_asia_hi;
      if(g_asia_lo > 0.0 && g_key_n < 8) g_key[g_key_n++] = g_asia_lo;
   }
}
void ComputeRange(const int i)
{
   g_rng_ok = false;
   if(g_sw_hi_bar < 0 || g_sw_lo_bar < 0) return;
   double hi = g_sw_hi, lo = g_sw_lo;
   int start = MathMin(g_sw_hi_bar, g_sw_lo_bar);
   for(int k = start; k <= i; k++)
   {
      hi = MathMax(hi, gH[k]);
      lo = MathMin(lo, gL[k]);
   }
   if(hi <= lo) return;
   g_rng_hi = hi;
   g_rng_lo = lo;
   g_rng_eq = (hi + lo) * 0.5;
   g_rng_ok = true;
}
void ComputeBias(const int i)
{
   int s = g_trend + g_htf_bias;
   if(BufEmaSlow[i] > 0.0 && BufEmaSlow[i] != EMPTY_VALUE) s += (gC[i] > BufEmaSlow[i]) ? 1 : -1;
   if(BufVWAP[i] > 0.0 && BufVWAP[i] != EMPTY_VALUE)       s += (gC[i] > BufVWAP[i]) ? 1 : -1;
   if(g_div_bar >= 0 && i - g_div_bar <= InpDivValidBars)   s += g_div;
   g_bias = s;
   g_mkt_bias = (s > 0) ? 1 : (s < 0 ? -1 : 0);   // v13.37: اتجاه واحد موحّد
}
void ScoreZone(CZone *z, const int current_bar)
{
   if(z == NULL) return;
   z.mask = MASK_NONE;
   if(z.dead) { z.score = 0; return; }
   int s = z.is_fvg ? 14 : 20;
   double mid = (z.top + z.bot) * 0.5;
   if(z.type == "BREAKER")      { s += 22; z.mask |= MASK_BRK; }
   if(z.high_vol)               { s += 10; z.mask |= MASK_VOL; }
   if(z.origin == "MSS")        { s += 16; z.mask |= MASK_MSS; }
   else if(z.origin == "CHOCH") { s += 10; z.mask |= MASK_CHOCH; }
   else if(z.origin == "BOS")   { s += 6;  z.mask |= MASK_BOS; }

   if(z.sweep_bar >= 0 && (current_bar - z.sweep_bar) <= InpSweepValidBars)
   {
      s += 15;
      z.mask |= MASK_SWP;
   }
   if(z.abs_bar >= 0 && (current_bar - z.abs_bar) <= InpAbsValidBars)
   {
      s += 14;
      z.mask |= MASK_ABS;
   }
   if(z.div_bar >= 0 && (current_bar - z.div_bar) <= InpDivValidBars)
   {
      s += 10;
      z.mask |= MASK_DIV;
   }
   if(z.judas_conf && DayKey(gT[z.born] - g_gmt_off) == DayKey(gT[current_bar] - g_gmt_off))
   {
      datetime gmt = gT[current_bar] - g_gmt_off;
      MqlDateTime dt;
      TimeToStruct(gmt, dt);
      bool judas_active = (dt.hour >= InpLondonOpenGMT && dt.hour <= 14);
      s += judas_active ? 20 : 6;
      z.mask |= MASK_JDS;
   }
   if(g_rng_ok)
   {
      double span = g_rng_hi - g_rng_lo;
      bool good = z.bullish ? (mid <= g_rng_eq) : (mid >= g_rng_eq);
      if(good)
      {
         s += 10;
         z.mask |= (z.bullish ? MASK_DISC : MASK_PREM);
         double depth = (span > 0.0) ? (z.bullish ? (g_rng_hi - mid) / span : (mid - g_rng_lo) / span) : 0.0;
         if(depth >= 0.618 && depth <= 0.786) { s += 8; z.mask |= MASK_OTE; }
      }
      else
      {
         s -= 15;
      }
   }
   if(InpUseHTFBias && g_htf_bias != 0)
   {
      if((g_htf_bias > 0) == z.bullish) { s += 12; z.mask |= MASK_HTF; }
      else s -= 12;
   }
   double major = PsychStepMajor();          // v13.36: مشتق من ADR للأداة
   double minor = PsychStepMinor();
   double nM = (major > 0.0) ? MathRound(mid / major) * major : 0.0;
   double nm = (minor > 0.0) ? MathRound(mid / minor) * minor : 0.0;
   if(nM >= z.bot && nM <= z.top)      { s += 8; z.mask |= MASK_PSYCH; }
   else if(nm >= z.bot && nm <= z.top) { s += 4; z.mask |= MASK_PSYCH; }
   if(g_poc > 0.0 && g_poc >= z.bot && g_poc <= z.top) { s += 8; z.mask |= MASK_POC; }
   if(z.tests == 0)      { s += 8; z.mask |= MASK_FRSH; }
   else if(z.tests == 1) { s += 10; z.mask |= MASK_PRV; }
   else                  { s -= 12; }
   if(IsInKillzone(gT[z.bar])) { s += 6; z.mask |= MASK_KZ; }

   // v13.36: مقياس غير مشبع — لا قصّ عند 100 ولا تشويه للدرجات
   double s_pos = MathMax(0.0, (double)s);
   z.score = (int)MathRound(100.0 * (1.0 - MathExp(-s_pos / 55.0)));
}
bool Eligible(CZone *z, const double price)
{
   if(z == NULL) return false;
   double mid = (z.top + z.bot) * 0.5;
   if(price > z.top || price < z.bot)
   {
      if(z.bullish && mid > price) return false;
      if(!z.bullish && mid < price) return false;
   }
   return (g_atr > 0.0 && MathAbs(price - mid) / g_atr <= InpMaxZoneDistATR);
}
double Rank(CZone *z, const double price)
{
   if(z == NULL || g_atr <= 0.0) return -9999.0;
   return z.score - 2.2 * MathAbs(price - (z.top + z.bot) * 0.5) / g_atr;
}
void SortZonesByRank()
{
   int total = m_zones.Total();
   bool fm = m_zones.FreeMode();
   m_zones.FreeMode(false);
   for(int i = 1; i < total; i++)
   {
      CZone *key = m_zones.At(i);
      int j = i - 1;
      while(j >= 0)
      {
         CZone *zj = m_zones.At(j);
         if(zj.rank_cache >= key.rank_cache) break;
         m_zones.Update(j + 1, zj);
         j--;
      }
      m_zones.Update(j + 1, key);
   }
   m_zones.FreeMode(fm);
}
void ScoreAndRank(const double price, const int current_bar)
{
   int total = m_zones.Total();
   for(int k = 0; k < total; k++)
   {
      CZone *z = m_zones.At(k);
      if(z != NULL)
      {
         ScoreZone(z, current_bar);
         z.rank_cache = Rank(z, price);
      }
   }
   SortZonesByRank();
   g_best_buy = ""; g_best_sell = ""; g_best_all = "";
   double rb = -1000.0, rs = -1000.0;
   for(int k = 0; k < total; k++)
   {
      CZone *z = m_zones.At(k);
      if(z == NULL || z.dead || z.score <= 0 || !Eligible(z, price)) continue;
      double r = z.rank_cache;
      if(z.bullish && r > rb)  { rb = r; g_best_buy = z.id; }
      if(!z.bullish && r > rs) { rs = r; g_best_sell = z.id; }
   }
   if(g_best_buy != "" || g_best_sell != "")
      g_best_all = (rb >= rs) ? g_best_buy : g_best_sell;
}

//==================== ENHANCED OBSTACLE FILTER & TARGETS ====================
double PathWeight(const bool buy, const double px, const double entry, const double tp1)
{
   bool before_tp1 = buy ? (px > entry && px <= tp1) : (px < entry && px >= tp1);
   return before_tp1 ? 1.35 : 0.75;
}

double LiquidityObstacleScore(const bool buy, const double entry, const double tp1,
                              const double tp2, const string ignore_zone_id)
{
   double lo = MathMin(entry, tp2), hi = MathMax(entry, tp2);
   if(hi - lo <= _Point) return 0.0;
   double asia = buy ? g_asia_hi : g_asia_lo;
   double f = 0.0;

   if(g_poc > 0.0 && g_poc > lo && g_poc < hi)
      f += 0.80 * PathWeight(buy, g_poc, entry, tp1);
   if(g_d1_open > lo && g_d1_open < hi)
      f += 0.50 * PathWeight(buy, g_d1_open, entry, tp1);
   if(asia > lo && asia < hi)
      f += 1.00 * PathWeight(buy, asia, entry, tp1);

   for(int k = 0; k < MathMin(2, g_key_n); k++)
   {
      if(g_key[k] > lo && g_key[k] < hi && MathAbs(g_key[k] - asia) > _Point * 10.0)
         f += 0.40 * PathWeight(buy, g_key[k], entry, tp1);
   }

   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z == NULL || z.dead || z.id == ignore_zone_id) continue;
      // v13.36: العائق لا يُشترط أن يكون منطقة صفقات — كل منطقة معتبرة تُحسب
      if(z.bullish == buy || z.score < InpObstacleMinScore) continue;
      if(z.top >= lo && z.bot <= hi)
      {
         double z_mid = (z.top + z.bot) * 0.5;
         if(z_mid > lo && z_mid < hi)
         {
            double z_strength = 0.55 + 0.55 * (z.score / 100.0);
            f += z_strength * PathWeight(buy, z_mid, entry, tp1);
         }
      }
   }

   for(int j = 0; j < m_liq.Total(); j++)
   {
      CLiq *q = m_liq.At(j);
      if(q == NULL || q.swept || q.is_high != buy) continue;
      if(q.price > lo && q.price < hi)
      {
         if(MathAbs(q.price - asia) > _Point * 10.0)
            f += 0.45 * PathWeight(buy, q.price, entry, tp1);
      }
   }

   return MathRound(f * 100.0) / 100.0;
}

//==================== TARGETS / REGIME / SESSION (v13.37) ====================
string SessionName(const datetime server_t)
{
   MqlDateTime dt;
   TimeToStruct(server_t - g_gmt_off, dt);
   int m = dt.hour * 60 + dt.min;
   if(m < 420)              return "ASIA";
   if(m < 750)              return "LONDON";
   if(m < 1080)             return "NY";
   return "AFTER";
}
double AtrRaw(const int i)
{
   return (i >= 0 && i < ArraySize(BufATR)) ? BufATR[i] : 0.0;
}
double AtrPercentile(const int i, const int lookback)
{
   // v13.37: رتبة ATR داخل نافذة 200 شمعة (بدون تفعيل علم الفشل)
   if(lookback < 20 || i < lookback + 2) return 50.0;
   double a = AtrRaw(i);
   if(a <= 0.0 || !MathIsValidNumber(a)) return 50.0;
   int cnt = 0, tot = 0;
   for(int k = i - lookback; k < i; k++)
   {
      double av = AtrRaw(k);
      if(av <= 0.0) continue;
      tot++;
      if(av <= a) cnt++;
   }
   if(tot < 20) return 50.0;
   return 100.0 * cnt / (double)tot;
}
double SpreadPercentile(const int i, const int lookback)
{
   if(lookback < 20 || i < lookback + 2) return 50.0;
   double sp = (double)gS[i];
   int cnt = 0;
   for(int k = i - lookback; k < i; k++)
      if((double)gS[k] <= sp) cnt++;
   return 100.0 * cnt / (double)lookback;
}
void UpdateRegime(const int i)
{
   // v13.37: حالة السوق = ADX + رتبة ATR + رتبة السبريد
   g_atr_pct    = AtrPercentile(i, 200);
   g_spread_pct = SpreadPercentile(i, 200);
   if(g_adx >= InpRegimeTrendADX && g_atr_pct >= InpRegimeMinAtrPct)
   {
      g_regime = REGIME_TREND;
      g_regime_txt = StringFormat("TREND ADX%.0f ATRp%.0f", g_adx, g_atr_pct);
   }
   else if(g_atr_pct < InpRegimeQuietAtrPct || g_spread_pct > InpRegimeMaxSpreadPct)
   {
      g_regime = REGIME_QUIET;
      g_regime_txt = StringFormat("QUIET ATRp%.0f SPRp%.0f", g_atr_pct, g_spread_pct);
   }
   else if(g_atr_pct > InpRegimeVolatileAtrPct)
   {
      g_regime = REGIME_VOLATILE;
      g_regime_txt = StringFormat("VOLATILE ATRp%.0f", g_atr_pct);
   }
   else
   {
      g_regime = REGIME_RANGE;
      g_regime_txt = StringFormat("RANGE ADX%.0f ATRp%.0f", g_adx, g_atr_pct);
   }
}
bool RegimeAllowsTrade()
{
   if(!InpUseRegimeFilter) return true;
   if(g_regime == REGIME_QUIET) return false;
   if(g_regime == REGIME_VOLATILE && !InpRegimeAllowVolatile) return false;
   return true;
}
void PushLevel(double &arr[], int &n, const double px, const bool buy,
               const double entry, const double max_dist)
{
   if(px <= 0.0 || !MathIsValidNumber(px)) return;
   double d = buy ? (px - entry) : (entry - px);
   if(d <= _Point || d > max_dist) return;
   for(int k = 0; k < n; k++)
      if(MathAbs(arr[k] - px) < _Point * 2.0) return;
   ArrayResize(arr, n + 1, 64);
   arr[n++] = px;
}
void SortAsc(double &arr[], const int n)
{
   for(int i = 1; i < n; i++)
   {
      double key = arr[i];
      int j = i - 1;
      while(j >= 0 && arr[j] > key) { arr[j + 1] = arr[j]; j--; }
      arr[j + 1] = key;
   }
}
bool LiquidityTargets(const bool buy, const double entry, const double risk,
                      double &tp1, double &tp2)
{
   // v13.37: الهدف = أقرب سيولة معاكسة أمام الصفقة (بدل مضاعف R أعمى)
   tp1 = 0.0; tp2 = 0.0;
   if(risk <= _Point || risk <= 0.0) return false;
   double max_dist = risk * InpMaxTargetR;
   double buf      = AtrAt(gN - 2) * InpTargetBufferATR;
   double lv[];
   int n = 0;
   ArrayResize(lv, 0);

   for(int j = 0; j < m_liq.Total(); j++)
   {
      CLiq *q = m_liq.At(j);
      if(q == NULL || q.swept || q.is_high != buy) continue;   // سيولة من جهة الهدف
      PushLevel(lv, n, q.price, buy, entry, max_dist);
   }
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z == NULL || z.dead || z.bullish == buy || z.score < InpObstacleMinScore) continue;
      PushLevel(lv, n, (z.top + z.bot) * 0.5, buy, entry, max_dist);
      PushLevel(lv, n, buy ? MathMin(z.bot, z.top) : MathMax(z.bot, z.top), buy, entry, max_dist);
   }
   for(int k = 0; k < g_key_n; k++)
      PushLevel(lv, n, g_key[k], buy, entry, max_dist);
   if(g_poc > 0.0)     PushLevel(lv, n, g_poc, buy, entry, max_dist);
   if(g_d1_open > 0.0) PushLevel(lv, n, g_d1_open, buy, entry, max_dist);

   if(n <= 0) return false;
   SortAsc(lv, n);

   double min_tp1 = risk * InpMinRR1 * 0.5;   // لا هدف أقرب من نصف الحد الأدنى
   int idx1 = -1;
   for(int k = 0; k < n; k++)
   {
      double px  = buy ? (lv[k] - buf) : (lv[k] + buf);
      double got = buy ? (px - entry) : (entry - px);
      if(got >= min_tp1) { idx1 = k; tp1 = px; break; }
   }
   if(idx1 < 0) return false;

   double d1 = buy ? (tp1 - entry) : (entry - tp1);
   for(int k = idx1 + 1; k < n; k++)
   {
      double px = buy ? (lv[k] - buf) : (lv[k] + buf);
      double d2 = buy ? (px - entry) : (entry - px);
      if(d2 > d1 + risk * 0.4) { tp2 = px; break; }
   }
   if(tp2 <= 0.0)
   {
      double ext = risk * MathMax(0.5, InpRR2 - MathMax(0.0, d1 / risk));
      tp2 = buy ? (tp1 + ext) : (tp1 - ext);
   }
   if(tp1 <= 0.0 || tp2 <= 0.0) return false;
   return true;
}
// هل يسمح السياق بالدخول؟ (اتجاه موحّد + تناقض هيكلي)
bool ContextAllowsTrade(const bool zbuy, CZone *z)
{
   int dir = zbuy ? 1 : -1;
   bool has_rev = (z != NULL && (z.type == "BREAKER" || z.origin == "MSS" || z.origin == "CHOCH"));
   bool at_least_one = (g_trend == dir) || (InpUseHTFBias && g_htf_bias == dir);
   bool both_against = (g_trend == -dir) && (InpUseHTFBias && g_htf_bias == -dir);
   bool net_against  = (MathAbs(g_bias) >= 3 && g_bias * dir < 0);
   bool reversal     = has_rev && !both_against;
   // v13.37: AND بدل OR — يجب محاذاة اتجاه واحد على الأقل، والاستثناء للانعكاس الهيكلي فقط
   if((!at_least_one || net_against) && !reversal) return false;
   return true;
}

//==================== SMART NARRATIVE ENGINE ====================
double SNE_AdxTF(const int handle, const ENUM_TIMEFRAMES tf, const datetime bar_time)
{
   if(handle == INVALID_HANDLE) return 0.0;
   if(BarsCalculated(handle) <= 0) return 0.0;
   int raw_shift = iBarShift(_Symbol, tf, bar_time, false);
   if(raw_shift < 0) return 0.0;
   int shift = raw_shift + 1;
   if(BarsCalculated(handle) <= shift) return 0.0;
   double tmp[1];
   if(CopyBuffer(handle, 0, shift, 1, tmp) != 1) return 0.0;
   return tmp[0];
}
void SNE_CollectSwings(const int c, SSNESwing &swings[], int &swing_cnt)
{
   swing_cnt = 0;
   int str = MathMax(1, InpSmartSwingStrength);
   int lookback = MathMin(c - str - 1, InpSmartLookback);
   int start = MathMax(str, c - lookback);
   for(int p = start; p <= c - str; p++)
   {
      if(IsFractalHigh(p, str))
      {
         int sz = ArraySize(swings);
         if(swing_cnt >= sz) ArrayResize(swings, sz + 32);
         swings[swing_cnt].bar = p; swings[swing_cnt].time = gT[p];
         swings[swing_cnt].price = gH[p]; swings[swing_cnt].is_high = true;
         swing_cnt++;
      }
      if(IsFractalLow(p, str))
      {
         int sz = ArraySize(swings);
         if(swing_cnt >= sz) ArrayResize(swings, sz + 32);
         swings[swing_cnt].bar = p; swings[swing_cnt].time = gT[p];
         swings[swing_cnt].price = gL[p]; swings[swing_cnt].is_high = false;
         swing_cnt++;
      }
   }
}
void SNE_Structure(const int c, const SSNESwing &swings[], const int swing_cnt)
{
   g_sne.hh_count = 0; g_sne.hl_count = 0; g_sne.lh_count = 0; g_sne.ll_count = 0;
   g_sne.major_high = gH[c];
   g_sne.major_low  = gL[c];
   for(int k = 0; k < swing_cnt; k++)
   {
      if(swings[k].is_high && swings[k].price > g_sne.major_high)
         g_sne.major_high = swings[k].price;
      if(!swings[k].is_high && swings[k].price < g_sne.major_low)
         g_sne.major_low = swings[k].price;
   }
   int recent_start = MathMax(0, swing_cnt - 10);
   double prev_h = -1.0, prev_l = -1.0;
   for(int k = recent_start; k < swing_cnt; k++)
   {
      if(swings[k].is_high)
      {
         if(prev_h > 0.0)
         {
            if(swings[k].price > prev_h) g_sne.hh_count++;
            else g_sne.lh_count++;
         }
         prev_h = swings[k].price;
      }
      else
      {
         if(prev_l > 0.0)
         {
            if(swings[k].price > prev_l) g_sne.hl_count++;
            else g_sne.ll_count++;
         }
         prev_l = swings[k].price;
      }
   }
   if(g_sne.hh_count > g_sne.lh_count && g_sne.hl_count >= g_sne.ll_count)
      g_sne.structure_trend = "BULL";
   else if(g_sne.ll_count > g_sne.hl_count && g_sne.lh_count >= g_sne.hh_count)
      g_sne.structure_trend = "BEAR";
   else
      g_sne.structure_trend = "RANGE";
}
void SNE_Phase(const int c)
{
   double atr = AtrAt(c);
   double ema200 = (c >= 0 && c < ArraySize(BufEmaSlow)) ? BufEmaSlow[c] : 0.0;
   double close = gC[c];
   if(g_sne.structure_trend == "BEAR")
      g_sne.phase = (MathAbs(close - g_sne.major_low) <= 2.5 * atr) ? "MARKDOWN->BASE" : "MARKDOWN";
   else if(g_sne.structure_trend == "BULL")
      g_sne.phase = (MathAbs(close - g_sne.major_high) <= 2.5 * atr) ? "MARKUP->DIST" : "MARKUP";
   else if(ema200 > 0.0)
      g_sne.phase = (close > ema200) ? "ACCUMULATION" : "DISTRIBUTION";
   else
      g_sne.phase = "RANGE";
}
void SNE_Climax(const int c)
{
   g_sne.climax = "NONE";
   double atr = AtrAt(c);
   double rng = gH[c] - gL[c];
   if(rng < atr * InpClimaxATRMult || rng <= _Point) return;
   double upper_wick = gH[c] - MathMax(gO[c], gC[c]);
   double lower_wick = MathMin(gO[c], gC[c]) - gL[c];
   double extension = gC[c] - gC[MathMax(0, c - 20)];
   if(extension >= 6.0 * atr && (upper_wick / rng) >= InpClimaxWickRatio)
      g_sne.climax = "BLOW-OFF TOP";
   else if(extension <= -6.0 * atr && (lower_wick / rng) >= InpClimaxWickRatio)
      g_sne.climax = "SELL CLIMAX";
}
void SNE_Momentum(const int c)
{
   g_sne.momentum_fading = "NORMAL";
   g_sne.hidden_divergence = "NONE";
   g_sne.adx_decay = "STABLE";
   g_sne.adx_strength = "MODERATE";
   double adx_now = AdxAt(c);
   if(adx_now >= 30.0)               g_sne.adx_strength = "STRONG";
   else if(adx_now < InpADXChopLevel) g_sne.adx_strength = "CHOP";
   else                              g_sne.adx_strength = "MOD";
   double d_adx = adx_now - AdxAt(MathMax(0, c - InpMomentumWindow));
   if(d_adx <= -2.0 || d_adx >= 2.0)
      g_sne.adx_decay = StringFormat("ADX %+.1f", d_adx);
   else
      g_sne.adx_decay = "ADX FLAT";
   if(hMACD_SNE == INVALID_HANDLE || c < 40) return;
   double m_main[], m_sig[];
   ArraySetAsSeries(m_main, false);
   ArraySetAsSeries(m_sig, false);
   int shift = iBarShift(_Symbol, _Period, gT[c], false);
   if(shift < 0 || BarsCalculated(hMACD_SNE) <= shift + 40) return;
   if(CopyBuffer(hMACD_SNE, 0, shift, 40, m_main) != 40 ||
      CopyBuffer(hMACD_SNE, 1, shift, 40, m_sig) != 40) return;
   double hist_c = m_main[39] - m_sig[39];
   double hist_p = m_main[38] - m_sig[38];
   if(hist_c < 0.0 && hist_c > hist_p)      g_sne.momentum_fading = "FADE SELL";
   else if(hist_c > 0.0 && hist_c < hist_p) g_sne.momentum_fading = "FADE BUY";
   int p1_lo = 39, p2_lo = 20;
   int p1_hi = 39, p2_hi = 20;
   for(int k = 25; k < 40; k++)
   {
      int bk = c - (39 - k);
      if(bk >= 0 && bk < gN)
      {
         if(gL[bk] < gL[c - (39 - p1_lo)]) p1_lo = k;
         if(gH[bk] > gH[c - (39 - p1_hi)]) p1_hi = k;
      }
   }
   for(int k = 5; k < 25; k++)
   {
      int bk = c - (39 - k);
      if(bk >= 0 && bk < gN)
      {
         if(gL[bk] < gL[c - (39 - p2_lo)]) p2_lo = k;
         if(gH[bk] > gH[c - (39 - p2_hi)]) p2_hi = k;
      }
   }
   int b1_lo = c - (39 - p1_lo), b2_lo = c - (39 - p2_lo);
   int b1_hi = c - (39 - p1_hi), b2_hi = c - (39 - p2_hi);
   double h1_lo = m_main[p1_lo] - m_sig[p1_lo];
   double h2_lo = m_main[p2_lo] - m_sig[p2_lo];
   double h1_hi = m_main[p1_hi] - m_sig[p1_hi];
   double h2_hi = m_main[p2_hi] - m_sig[p2_hi];
   if(b1_lo > b2_lo)
   {
      if(gL[b1_lo] < gL[b2_lo] && h1_lo > h2_lo)      g_sne.hidden_divergence = "REG BULL";
      else if(gL[b1_lo] > gL[b2_lo] && h1_lo < h2_lo) g_sne.hidden_divergence = "HID BULL";
   }
   if(g_sne.hidden_divergence == "NONE" && b1_hi > b2_hi)
   {
      if(gH[b1_hi] > gH[b2_hi] && h1_hi < h2_hi)      g_sne.hidden_divergence = "REG BEAR";
      else if(gH[b1_hi] < gH[b2_hi] && h1_hi > h2_hi) g_sne.hidden_divergence = "HID BEAR";
   }
}
void SNE_MTF(const int c)
{
   double w1 = SNE_AdxTF(hADX_W1_SNE, PERIOD_W1, gT[c]);
   double d1 = SNE_AdxTF(hADX_D1_SNE, PERIOD_D1, gT[c]);
   double h4 = SNE_AdxTF(hADX_H4_SNE, PERIOD_H4, gT[c]);
   string str_w1 = (w1 > 0.0) ? StringFormat("%.0f", w1) : "N/A";
   string str_d1 = (d1 > 0.0) ? StringFormat("%.0f", d1) : "N/A";
   string str_h4 = (h4 > 0.0) ? StringFormat("%.0f", h4) : "N/A";
   g_sne.mtf_str = StringFormat("MTF ADX: W1:%s D1:%s H4:%s Cur:%.0f", str_w1, str_d1, str_h4, AdxAt(c));
}

//==================== MARKET BATTLE / MTF STRUCTURE ====================
ENUM_TIMEFRAMES MarketTF(const int index)
{
   switch(index)
   {
      case 0: return PERIOD_W1;
      case 1: return PERIOD_D1;
      case 2: return PERIOD_H4;
      case 3: return PERIOD_H1;
      case 4: return PERIOD_M15;
      case 5: return PERIOD_M5;
   }
   return PERIOD_CURRENT;
}
string MarketTFName(const int index)
{
   switch(index)
   {
      case 0: return "W1";
      case 1: return "D1";
      case 2: return "H4";
      case 3: return "H1";
      case 4: return "M15";
      case 5: return "M5";
   }
   return "?";
}
bool LocalSwingHigh(const MqlRates &rates[], const int i, const int strength)
{
   int n = ArraySize(rates);
   if(i < strength || i + strength >= n) return false;
   for(int k = 1; k <= strength; k++)
      if(rates[i].high <= rates[i - k].high || rates[i].high <= rates[i + k].high)
         return false;
   return true;
}
bool LocalSwingLow(const MqlRates &rates[], const int i, const int strength)
{
   int n = ArraySize(rates);
   if(i < strength || i + strength >= n) return false;
   for(int k = 1; k <= strength; k++)
      if(rates[i].low >= rates[i - k].low || rates[i].low >= rates[i + k].low)
         return false;
   return true;
}
string MTFCode(const int bias)
{
   if(bias > 0) return "UP";
   if(bias < 0) return "DN";
   return "RG";
}
string MTFCodeAt(const int index)
{
   if(index < 0 || index >= MARKET_MTF_COUNT || !g_mtf[index].ready) return "NA";
   return MTFCode(g_mtf[index].bias);
}
bool AnalyseMarketTF(const int index)
{
   ENUM_TIMEFRAMES tf = MarketTF(index);
   datetime latest_closed_t = iTime(_Symbol, tf, 1);
   if(g_mtf[index].ready && latest_closed_t > 0 && latest_closed_t == g_mtf[index].closed_bar_time)
      return true;

   int strength = MathMax(1, InpMTFSwingStrength);
   int requested = MathMax(80, InpMTFStructureLookback);
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(_Symbol, tf, 1, requested, rates);
   if(copied < MathMax(40, strength * 2 + 10))
   {
      g_mtf[index].ready = false;
      g_mtf[index].bias = 0;
      g_mtf[index].ema_bias = 0;
      g_mtf[index].structure = "NO HISTORY";
      return false;
   }

   double high1 = 0.0, high2 = 0.0;
   double low1 = 0.0, low2 = 0.0;
   datetime last_time = rates[copied - 1].time;
   for(int i = strength; i < copied - strength; i++)
   {
      if(LocalSwingHigh(rates, i, strength)) { high2 = high1; high1 = rates[i].high; }
      if(LocalSwingLow(rates, i, strength))  { low2 = low1;   low1 = rates[i].low; }
   }

   // v13.37: EMA من هوست iMA حقيقية (لم تعد تعتمد على طول النافذة)
   int ema_bias = 0;
   double e8[], e21[];
   ArraySetAsSeries(e8, true);
   ArraySetAsSeries(e21, true);
   if(hMTFEma8[index] != INVALID_HANDLE && hMTFEma21[index] != INVALID_HANDLE &&
      CopyBuffer(hMTFEma8[index], 0, 1, 1, e8) == 1 &&
      CopyBuffer(hMTFEma21[index], 0, 1, 1, e21) == 1)
   {
      ema_bias = (e8[0] > e21[0]) ? 1 : (e8[0] < e21[0] ? -1 : 0);
   }
   double last_c = rates[copied - 1].close;

   int bias = 0;
   string structure = "RANGE / MIXED";
   if(high1 > 0.0 && high2 > 0.0 && low1 > 0.0 && low2 > 0.0)
   {
      bool hh = (high1 > high2), hl = (low1 > low2);
      bool lh = (high1 < high2), ll = (low1 < low2);
      if(last_c > high1 && ema_bias >= 0)      { bias = 1;  structure = "BOS UP"; }
      else if(last_c < low1 && ema_bias <= 0)  { bias = -1; structure = "BOS DOWN"; }
      else if(hh && hl && ema_bias >= 0)       { bias = 1;  structure = "HH / HL"; }
      else if(lh && ll && ema_bias <= 0)       { bias = -1; structure = "LH / LL"; }
      else if(hh && hl)                        { bias = 1;  structure = "HH/HL (PULLBACK)"; }
      else if(lh && ll)                        { bias = -1; structure = "LH/LL (PULLBACK)"; }
      else                                     { bias = 0;  structure = "MIXED / RANGE"; }
   }
   else if(high1 > 0.0 && last_c > high1 && ema_bias > 0)
   {
      bias = 1;
      structure = "BOS UP*";
   }
   else if(low1 > 0.0 && last_c < low1 && ema_bias < 0)
   {
      bias = -1;
      structure = "BOS DOWN*";
   }

   g_mtf[index].tf = tf;
   g_mtf[index].name = MarketTFName(index);
   g_mtf[index].bias = bias;
   g_mtf[index].ema_bias = ema_bias;
   g_mtf[index].structure = structure;
   g_mtf[index].last_swing_high = high1;
   g_mtf[index].last_swing_low = low1;
   g_mtf[index].closed_bar_time = last_time;
   g_mtf[index].ready = true;
   return true;
}
void UpdateMTFStructureMatrix()
{
   if(!InpEnableBattleNarrative) return;
   int ready_count = 0;
   for(int i = 0; i < MARKET_MTF_COUNT; i++)
      if(AnalyseMarketTF(i)) ready_count++;
   bool htf_core_ready = (g_mtf[1].ready && g_mtf[2].ready);
   if(ready_count < 4 || !htf_core_ready)
   {
      g_mtf_vote = 0;
      g_mtf_agreement = 0;
      g_mtf_consensus = "INSUFFICIENT MTF HISTORY";
      g_mtf_row1 = StringFormat("MTF (%d/6): waiting D1/H4 history", ready_count);
      g_mtf_row2 = "Consensus locked until D1 & H4 are ready";
      return;
   }
   int weights[MARKET_MTF_COUNT] = {2, 3, 3, 2, 1, 1};
   g_mtf_vote = 0;
   int max_weight = 0;
   for(int i = 0; i < MARKET_MTF_COUNT; i++)
   {
      if(g_mtf[i].ready)
      {
         g_mtf_vote += g_mtf[i].bias * weights[i];
         max_weight += weights[i];
      }
   }
   g_mtf_agreement = (max_weight > 0) ? (int)MathRound(MathAbs((double)g_mtf_vote) / max_weight * 100.0) : 0;
   g_mtf_consensus = (g_mtf_vote >= 7)  ? "STRONG BULL" :
                     (g_mtf_vote >= 3)  ? "BULLISH" :
                     (g_mtf_vote <= -7) ? "STRONG BEAR" :
                     (g_mtf_vote <= -3) ? "BEARISH" : "MIXED";
   g_mtf_row1 = StringFormat("MTF(%d/6): W1 %s | D1 %s | H4 %s | H1 %s",
                             ready_count, MTFCodeAt(0), MTFCodeAt(1), MTFCodeAt(2), MTFCodeAt(3));
   g_mtf_row2 = StringFormat("MTF: M15 %s | M5 %s | %s (%+d | %d%%)",
                             MTFCodeAt(4), MTFCodeAt(5), g_mtf_consensus, g_mtf_vote, g_mtf_agreement);
}
double BattleATR(const MqlRates &rates[], const int index, const int period)
{
   int n = ArraySize(rates);
   if(index < 1 || index >= n) return 0.0;
   int first = MathMax(1, index - MathMax(2, period) + 1);
   double sum = 0.0;
   int count = 0;
   for(int i = first; i <= index; i++)
   {
      double tr = MathMax(rates[i].high - rates[i].low,
                   MathMax(MathAbs(rates[i].high - rates[i - 1].close),
                           MathAbs(rates[i].low - rates[i - 1].close)));
      sum += tr;
      count++;
   }
   return (count > 0) ? sum / count : 0.0;
}
string ClassifyBattleCandle(const MqlRates &rates[], const int index,
                            double &body_ratio, double &upper_ratio,
                            double &lower_ratio, double &close_location,
                            double &relative_volume, int &direction,
                            bool &swept_high, bool &swept_low)
{
   int n = ArraySize(rates);
   body_ratio = 0.0; upper_ratio = 0.0; lower_ratio = 0.0;
   close_location = 0.5; relative_volume = 0.0; direction = 0;
   swept_high = false; swept_low = false;
   if(index < 25 || index >= n) return "INSUFFICIENT";
   MqlRates c = rates[index];
   double range = c.high - c.low;
   if(range <= _Point) return "DOJI / NO RANGE";
   double body = MathAbs(c.close - c.open);
   double upper_wick = c.high - MathMax(c.open, c.close);
   double lower_wick = MathMin(c.open, c.close) - c.low;
   body_ratio = body / range;
   upper_ratio = upper_wick / range;
   lower_ratio = lower_wick / range;
   close_location = (c.close - c.low) / range;
   int lookback = MathMax(5, InpBattleVolumeLookback);
   double vol_sum = 0.0;
   int vol_count = 0;
   for(int k = MathMax(0, index - lookback); k < index; k++)
   {
      vol_sum += (double)rates[k].tick_volume;
      vol_count++;
   }
   double avg_vol = (vol_count > 0) ? vol_sum / vol_count : 0.0;
   relative_volume = (avg_vol > 0.0) ? (double)c.tick_volume / avg_vol : 0.0;
   double previous_high = rates[index - 1].high;
   double previous_low  = rates[index - 1].low;
   for(int k = MathMax(0, index - 8); k < index; k++)
   {
      previous_high = MathMax(previous_high, rates[k].high);
      previous_low  = MathMin(previous_low, rates[k].low);
   }
   swept_high = (c.high > previous_high && c.close < previous_high);
   swept_low  = (c.low < previous_low && c.close > previous_low);
   double atr = BattleATR(rates, index, InpATRPeriod);
   double delta_proxy = (double)c.tick_volume *
                        ((c.close - c.low) - (c.high - c.close)) / range;
   if(swept_low && (c.close > c.open || lower_ratio >= InpBattleRejectionWick))
   { direction = 1; return "SSL SWEEP + RECLAIM"; }
   if(swept_high && (c.close < c.open || upper_ratio >= InpBattleRejectionWick))
   { direction = -1; return "BSL SWEEP + REJECT"; }
   if(relative_volume >= InpBattleHighVolMultiple && body_ratio <= 0.35)
   {
      if(lower_ratio >= InpBattleRejectionWick) { direction = 1;  return "POSSIBLE BUY ABSORPTION*"; }
      if(upper_ratio >= InpBattleRejectionWick) { direction = -1; return "POSSIBLE SELL ABSORPTION*"; }
   }
   if(body_ratio >= InpBattleImpulseBodyRatio && atr > 0.0 && body >= atr * 0.45)
   {
      if(c.close > c.open && close_location >= 0.72 && delta_proxy > 0.0)
      { direction = 1; return "BULLISH DISPLACEMENT"; }
      if(c.close < c.open && close_location <= 0.28 && delta_proxy < 0.0)
      { direction = -1; return "BEARISH DISPLACEMENT"; }
   }
   if(lower_ratio >= InpBattleRejectionWick && close_location >= 0.60)
   { direction = 1; return "LOWER-WICK REJECTION"; }
   if(upper_ratio >= InpBattleRejectionWick && close_location <= 0.40)
   { direction = -1; return "UPPER-WICK REJECTION"; }
   if(body_ratio <= 0.25 || (upper_ratio >= 0.30 && lower_ratio >= 0.30))
      return "INDECISION / TWO-SIDED";
   return (c.close > c.open) ? "BULLS CLOSED AHEAD" :
          (c.close < c.open) ? "BEARS CLOSED AHEAD" : "BALANCED";
}
string ShortBattleLabel(const string label)
{
   if(label == "SSL SWEEP + RECLAIM")       return "SSL-SWP+";
   if(label == "BSL SWEEP + REJECT")        return "BSL-SWP-";
   if(label == "POSSIBLE BUY ABSORPTION*")  return "ABS+?";
   if(label == "POSSIBLE SELL ABSORPTION*") return "ABS-?";
   if(label == "BULLISH DISPLACEMENT")      return "IMP+";
   if(label == "BEARISH DISPLACEMENT")      return "IMP-";
   if(label == "LOWER-WICK REJECTION")      return "REJ+";
   if(label == "UPPER-WICK REJECTION")      return "REJ-";
   if(label == "BULLS CLOSED AHEAD")        return "CLOSE+";
   if(label == "BEARS CLOSED AHEAD")        return "CLOSE-";
   if(label == "INDECISION / TWO-SIDED")    return "NEUTRAL";
   return "MIXED";
}
void UpdateCandleBattle()
{
   if(!InpEnableBattleNarrative) return;
   MqlRates rates[];
   ArraySetAsSeries(rates, false);
   int copied = CopyRates(_Symbol, PERIOD_M5, 1, 100, rates);
   if(copied < 40)
   {
      g_battle_label = "WAITING FOR M5 HISTORY";
      g_battle_story = "M5 history is not ready";
      g_battle_next = "Wait for broker M5 history to load";
      return;
   }
   int last = copied - 1;
   bool sweep_high = false, sweep_low = false;
   g_battle_label = ClassifyBattleCandle(rates, last,
                                         g_battle_body_ratio, g_battle_upper_wick,
                                         g_battle_lower_wick, g_battle_close_location,
                                         g_battle_relative_volume, g_battle_direction,
                                         sweep_high, sweep_low);
   g_battle_time = rates[last].time;
   double range = rates[last].high - rates[last].low;
   g_battle_delta_proxy = (range > 0.0)
      ? (double)rates[last].tick_volume *
        ((rates[last].close - rates[last].low) - (rates[last].high - rates[last].close)) / range
      : 0.0;
   g_battle_sequence = "";
   int first = MathMax(25, last - 4);
   for(int i = first; i <= last; i++)
   {
      double br, ur, lr, cl, rv;
      int dir;
      bool sh, sl;
      string label = ClassifyBattleCandle(rates, i, br, ur, lr, cl, rv, dir, sh, sl);
      if(g_battle_sequence != "") g_battle_sequence += " > ";
      g_battle_sequence += ShortBattleLabel(label);
   }
   string candle_time = TimeToString(g_battle_time, TIME_MINUTES);
   if(g_battle_direction > 0)
      g_battle_story = "Bulls rejected lower prices on the latest closed M5 candle";
   else if(g_battle_direction < 0)
      g_battle_story = "Bears rejected higher prices on the latest closed M5 candle";
   else
      g_battle_story = "No decisive M5 control; the candle closed without a clear winner";
   if(g_battle_label == "SSL SWEEP + RECLAIM")
      g_battle_next = "SSL taken; wait for bullish M5 structure break and retest";
   else if(g_battle_label == "BSL SWEEP + REJECT")
      g_battle_next = "BSL taken; wait for bearish M5 structure break and retest";
   else if(g_battle_label == "BULLISH DISPLACEMENT")
      g_battle_next = "Do not chase; watch for bullish pullback / retest";
   else if(g_battle_label == "BEARISH DISPLACEMENT")
      g_battle_next = "Do not chase; watch for bearish pullback / retest";
   else if(g_battle_direction != 0)
      g_battle_next = "Wait for the next M5 close to confirm follow-through";
   else
      g_battle_next = "Wait for a meaningful POI, sweep or displacement";
   g_battle_story = StringFormat("%s | closed %s", g_battle_story, candle_time);
}
void ComposeMarketStory()
{
   if(!InpEnableBattleNarrative) return;
   bool d1_ready = g_mtf[1].ready;
   bool h4_ready = g_mtf[2].ready;
   bool h1_ready = g_mtf[3].ready;
   string context = "Higher-timeframe context is mixed";
   if(d1_ready && h4_ready && g_mtf[1].bias > 0 && g_mtf[2].bias > 0)
      context = "D1 and H4 structure favour bulls";
   else if(d1_ready && h4_ready && g_mtf[1].bias < 0 && g_mtf[2].bias < 0)
      context = "D1 and H4 structure favour bears";
   else if(d1_ready && h4_ready && g_mtf[1].bias != 0 && g_mtf[2].bias != 0)
      context = "D1 and H4 disagree; treat moves as contested";
   string h1_context = h1_ready ? (" | H1 " + g_mtf[3].structure) : " | H1 N/A";
   g_battle_story = context + h1_context + " | M5: " + ShortBattleLabel(g_battle_label);
   if(g_battle_label == "SSL SWEEP + RECLAIM")
      g_battle_next = "Watch bullish M5 MSS, then a retest; sweep alone is not a buy signal";
   else if(g_battle_label == "BSL SWEEP + REJECT")
      g_battle_next = "Watch bearish M5 MSS, then a retest; sweep alone is not a sell signal";
   else if(StringFind(g_mtf_consensus, "BULL") >= 0)
      g_battle_next = "Bullish context: prefer demand reactions; avoid buying into nearby supply";
   else if(StringFind(g_mtf_consensus, "BEAR") >= 0)
      g_battle_next = "Bearish context: prefer supply reactions; avoid selling into nearby demand";
   else
      g_battle_next = "Mixed context: wait for liquidity event and confirmed M5 structure shift";
}
void UpdateMarketIntelligence()
{
   if(!InpEnableSmartAnalyst || !InpEnableBattleNarrative) return;
   UpdateMTFStructureMatrix();
   UpdateCandleBattle();
   ComposeMarketStory();
}
void SNE_Zones(const int c)
{
   g_sne.demand_zone_1 = "NONE"; g_sne.demand_zone_2 = "NONE";
   g_sne.supply_zone_1 = "NONE"; g_sne.supply_zone_2 = "NONE";
   double close = gC[c];
   double atr   = MathMax(AtrAt(c), _Point);
   int d_cnt = 0, s_cnt = 0;
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(z == NULL || z.dead || z.score < InpMinDrawScore) continue;
      double mid = (z.top + z.bot) * 0.5;
      double dist = MathAbs(close - mid) / atr;
      string z_desc = StringFormat("%s[%s%d] %s-%s (%.1fA)",
                                   z.type, GradeOf(z.score), z.score,
                                   DoubleToString(z.bot, _Digits), DoubleToString(z.top, _Digits), dist);
      if(z.bullish && close >= z.bot)
      {
         if(d_cnt == 0)      { g_sne.demand_zone_1 = z_desc; d_cnt++; }
         else if(d_cnt == 1) { g_sne.demand_zone_2 = z_desc; d_cnt++; }
      }
      else if(!z.bullish && close <= z.top)
      {
         if(s_cnt == 0)      { g_sne.supply_zone_1 = z_desc; s_cnt++; }
         else if(s_cnt == 1) { g_sne.supply_zone_2 = z_desc; s_cnt++; }
      }
      if(d_cnt >= 2 && s_cnt >= 2) break;
   }
}
void SNE_Scenarios(const int c)
{
   double atr = AtrAt(c);
   if(g_bias > 0 && g_sne.structure_trend != "BEAR")
   {
      g_sne.scenario_base = StringFormat("BUY %s -> TP %s",
                                         (g_sne.demand_zone_1 != "NONE" ? "Dem#1" : "Supp"),
                                         DoubleToString(g_sne.major_high, _Digits));
      g_sne.scenario_alt  = StringFormat("ALT: Supply rej -> %s", DoubleToString(g_sne.major_low, _Digits));
      g_sne.scenario_invalidation = StringFormat("Kill<%s", DoubleToString(g_sne.major_low - 0.5 * atr, _Digits));
   }
   else if(g_bias < 0 && g_sne.structure_trend != "BULL")
   {
      g_sne.scenario_base = StringFormat("SELL %s -> TP %s",
                                         (g_sne.supply_zone_1 != "NONE" ? "Sup#1" : "Res"),
                                         DoubleToString(g_sne.major_low, _Digits));
      g_sne.scenario_alt  = StringFormat("ALT: Demand inv -> %s", DoubleToString(g_sne.major_high, _Digits));
      g_sne.scenario_invalidation = StringFormat("Kill>%s", DoubleToString(g_sne.major_high + 0.5 * atr, _Digits));
   }
   else
   {
      g_sne.scenario_base = StringFormat("WAIT %s - %s",
                                         DoubleToString(g_sne.major_low, _Digits),
                                         DoubleToString(g_sne.major_high, _Digits));
      g_sne.scenario_alt  = "ALT: Breakout expansion";
      g_sne.scenario_invalidation = StringFormat("Bnd %s-%s",
                                         DoubleToString(g_sne.major_low, _Digits),
                                         DoubleToString(g_sne.major_high, _Digits));
   }
}
void SNE_Checklist(const int c)
{
   g_sne.chk_trend   = (g_sne.structure_trend != "RANGE") ? "OK" : "--";
   g_sne.chk_mom     = (g_sne.adx_strength != "CHOP" && g_sne.momentum_fading != "NORMAL") ? "OK" : "--";
   g_sne.chk_poi     = (g_sne.demand_zone_1 != "NONE" || g_sne.supply_zone_1 != "NONE") ? "OK" : "--";
   g_sne.chk_kz      = IsInKillzone(gT[c]) ? "OK" : "--";
   g_sne.chk_holiday = !IsHolidaySeason(gT[c]) ? "OK" : "--";
}
void SNE_Verdict(const int c)
{
   g_sne.reversal_window_open = false;
   if(g_sne.climax == "SELL CLIMAX" && g_sne.momentum_fading == "FADE SELL")
   {
      g_sne.verdict = "BUY-LEAN (REV OPEN)";
      g_sne.reversal_window_open = true;
   }
   else if(g_sne.climax == "BLOW-OFF TOP" && g_sne.momentum_fading == "FADE BUY")
   {
      g_sne.verdict = "SELL-LEAN (REV OPEN)";
      g_sne.reversal_window_open = true;
   }
   else if(g_bias > 0 && g_sne.structure_trend == "BULL") g_sne.verdict = "BUY-LEAN";
   else if(g_bias < 0 && g_sne.structure_trend == "BEAR") g_sne.verdict = "SELL-LEAN";
   else g_sne.verdict = "WAIT";
}
void SmartEngineUpdate(const int c)
{
   if(!InpEnableSmartAnalyst || c < 40)
   {
      g_sne.is_ready = false;
      return;
   }
   if(g_sne.bar_time == gT[c] && g_sne.bar_idx == c && g_sne.is_ready)
   {
      if(StringFind(g_sne.mtf_str, "N/A") >= 0) SNE_MTF(c);
      return;
   }
   g_sne.bar_time = gT[c];
   g_sne.bar_idx = c;
   SSNESwing swings[];
   int swing_cnt = 0;
   SNE_CollectSwings(c, swings, swing_cnt);
   SNE_Structure(c, swings, swing_cnt);
   SNE_Phase(c);
   SNE_Climax(c);
   SNE_Momentum(c);
   SNE_MTF(c);
   SNE_Zones(c);
   SNE_Scenarios(c);
   SNE_Checklist(c);
   SNE_Verdict(c);
   g_sne.is_ready = true;
}
void DrawSmartPanel(const int start_y)
{
   if(!InpEnableSmartAnalyst || !InpSmartShowPanel || !g_sne.is_ready)
   {
      ObjectsDeleteAll(0, "QSMC13P_SMART");
      return;
   }
   string s[16];
   color  c[16];
   int n = 0;
   color v_col = clrGold;
   if(StringFind(g_sne.verdict, "BUY") == 0) v_col = clrLime;
   else if(StringFind(g_sne.verdict, "SELL") == 0) v_col = clrTomato;
   s[n] = StringFormat("SNE: %s | %s | Clx:%s", g_sne.verdict, g_sne.phase, g_sne.climax);
   c[n++] = v_col;
   s[n] = StringFormat("STR: %s (%d/%d/%d/%d) Hi:%s Lo:%s",
                       g_sne.structure_trend, g_sne.hh_count, g_sne.hl_count,
                       g_sne.lh_count, g_sne.ll_count,
                       DoubleToString(g_sne.major_high, _Digits),
                       DoubleToString(g_sne.major_low, _Digits));
   c[n++] = (g_sne.structure_trend == "BULL") ? clrLime : (g_sne.structure_trend == "BEAR" ? clrTomato : clrSilver);
   s[n] = StringFormat("MOM: %s | %s | %s", g_sne.momentum_fading, g_sne.hidden_divergence, g_sne.adx_decay);
   c[n++] = (g_sne.momentum_fading == "FADE SELL") ? clrLime : (g_sne.momentum_fading == "FADE BUY" ? clrTomato : clrSilver);
   s[n] = g_sne.mtf_str;                 c[n++] = clrAqua;
   s[n] = "DEM: " + g_sne.demand_zone_1; c[n++] = clrSeaGreen;
   s[n] = "SUP: " + g_sne.supply_zone_1; c[n++] = clrTomato;
   s[n] = StringFormat("PLAN: %s | %s", g_sne.scenario_base, g_sne.scenario_invalidation);
   c[n++] = clrYellow;
   s[n] = StringFormat("CHK: Tr:%s Mom:%s POI:%s KZ:%s Hol:%s",
                       g_sne.chk_trend, g_sne.chk_mom, g_sne.chk_poi, g_sne.chk_kz, g_sne.chk_holiday);
   c[n++] = clrLightSkyBlue;
   if(InpEnableBattleNarrative && InpShowMTFStructureMatrix)
   {
      s[n] = g_mtf_row1; c[n++] = clrAqua;
      s[n] = g_mtf_row2; c[n++] = (StringFind(g_mtf_consensus, "BULL") >= 0) ? clrLime :
                                  (StringFind(g_mtf_consensus, "BEAR") >= 0) ? clrTomato : clrSilver;
   }
   if(InpEnableBattleNarrative)
   {
      s[n] = StringFormat("M5 %s: %s | Body %.0f%% | L/W %.0f%% | TV %.2fx",
                          (g_battle_time > 0 ? TimeToString(g_battle_time, TIME_MINUTES) : "--:--"),
                          g_battle_label, g_battle_body_ratio * 100.0,
                          g_battle_lower_wick * 100.0, g_battle_relative_volume);
      c[n++] = (g_battle_direction > 0) ? clrLime : (g_battle_direction < 0 ? clrTomato : clrSilver);
      s[n] = "M5 LAST 5: " + g_battle_sequence; c[n++] = clrLightSkyBlue;
      s[n] = "STORY: " + g_battle_story; c[n++] = clrWhite;
      s[n] = "NEXT: " + g_battle_next; c[n++] = clrYellow;
      s[n] = "NOTE: Volume/delta are tick-volume proxies"; c[n++] = clrSilver;
   }
   string w[32];
   color  wc[32];
   int m = 0;
   for(int k = 0; k < n; k++)
   {
      string t = s[k];
      while(StringLen(t) > 0 && m < 32)
      {
         int cut = StringLen(t);
         if(cut > 63)
         {
            cut = 63;
            for(int p = 62; p > 30; p--)
               if(StringGetCharacter(t, p) == ' ') { cut = p; break; }
         }
         w[m] = StringSubstr(t, 0, cut);
         wc[m] = c[k];
         m++;
         t = StringSubstr(t, cut);
         StringTrimLeft(t);
      }
   }
   Background("QSMC13P_SMART_BG", CORNER_LEFT_UPPER, InpPanelX, start_y, 455, 14 + m * 15);
   for(int k = 0; k < m; k++)
      Panel(StringFormat("QSMC13P_SMART_%d", k), CORNER_LEFT_UPPER, InpPanelX + 8, start_y + 7 + k * 15, w[k], wc[k]);
   for(int k = m; k < 32; k++)
      ObjectDelete(0, StringFormat("QSMC13P_SMART_%d", k));
}

//==================== EXECUTION & SIMULATION ====================
void Block(const string why)
{
   if(g_blocker == "") g_blocker = why;
}
string BlockCodeName(const int c)
{
   switch(c)
   {
      case BLK_CHOP:     return "CHOP_ADX";
      case BLK_SPREAD:   return "SPREAD";
      case BLK_DEAD:     return "DEAD_TIME";
      case BLK_RISK:     return "RISK_ATR_BAND";
      case BLK_LOT:      return "MIN_LOT_VS_RISK";
      case BLK_FRICTION: return "OBSTACLE_FRICTION";
      case BLK_NOTOUCH:  return "NO_ZONE_TOUCH";
      case BLK_NOREJECT: return "NO_REJECTION";
      case BLK_TIMEOUT:  return "RETEST_TIMEOUT";
      case BLK_LEFTZONE: return "PRICE_LEFT_ZONE";
      case BLK_ZONEDEAD: return "ZONE_DEAD";
      case BLK_QUALIFY:  return "NO_QUALIFIED_ZONE";
      case BLK_DATA:     return "DATA_NOT_READY";
      case BLK_REGIME:   return "REGIME_BLOCKED";
      case BLK_DAILY:    return "DAILY_STOP";
   }
   return "OTHER";
}
void BlockCode(const ENUM_BLOCK_CODE code, const string why)
{
   // v13.36: قِمع القرار — عدّاد لكل سبب رفض
   int ci = (int)code;
   if(ci >= 0 && ci < BLK_COUNT) g_block_cnt[ci]++;
   Block(why);
}
void CancelPendingSetup(const string reason, const ENUM_BLOCK_CODE code = BLK_ZONEDEAD)
{
   int ci = (int)code;
   if(ci >= 0 && ci < BLK_COUNT) g_block_cnt[ci]++;
   g_blocker = reason;
   ResetSetup(g_active);
}
bool CheckRejectionTrigger(const int i, const bool buy, double &wick_ratio)
{
   double rng = gH[i] - gL[i];
   double atr = AtrAt(i);
   if(rng <= _Point || rng < atr * InpMinTriggerRangeATR) return false;
   double upper_wick = gH[i] - MathMax(gO[i], gC[i]);
   double lower_wick = MathMin(gO[i], gC[i]) - gL[i];
   double body = MathAbs(gC[i] - gO[i]);
   if(buy)
   {
      if(gC[i] <= gO[i]) return false;
      wick_ratio = lower_wick / rng;
      bool wick_ok   = (wick_ratio >= InpMinRejectionWickRatio);
      bool close_ok  = InpRequireCloseInHalf ? (gC[i] >= gL[i] + rng * 0.50) : true;
      bool engulf_ok = (i > 0 && body >= atr * 0.50 && gC[i] > gH[i - 1]);
      return ((wick_ok && close_ok) || engulf_ok);
   }
   if(gC[i] >= gO[i]) return false;
   wick_ratio = upper_wick / rng;
   bool wick_ok   = (wick_ratio >= InpMinRejectionWickRatio);
   bool close_ok  = InpRequireCloseInHalf ? (gC[i] <= gH[i] - rng * 0.50) : true;
   bool engulf_ok = (i > 0 && body >= atr * 0.50 && gC[i] < gL[i - 1]);
   return ((wick_ok && close_ok) || engulf_ok);
}

void ConfirmSetupExecution(CZone *best, const int i, const double entry, const double sl,
                           const double risk, const double rr1, const double rr2,
                           const double tp1, const double tp2, const double friction, const bool live)
{
   bool buy = best.bullish;
   double slip_price = InpSlippagePoints * _Point;
   double entry_eff  = buy ? (entry + slip_price) : (entry - slip_price);
   // v13.36: كل مضاعفات R تُقاس من سعر التنفيذ الفعلي المخاطرة الفعلية
   double risk_eff = MathAbs(entry_eff - sl);
   if(risk_eff <= _Point || !MathIsValidNumber(risk_eff)) return;
   double rr1_eff = MathAbs(tp1 - entry_eff) / risk_eff;
   double rr2_eff = MathAbs(tp2 - entry_eff) / risk_eff;
   double lots = 0.0, risk_usd = 0.0, risk_pct = 0.0, comm_r = 0.0;
   ComputePositionSizing(risk_eff, lots, risk_usd, risk_pct, comm_r);
   if(lots <= 0.0 && InpRiskMode != RISK_FIXED_LOTS) return;   // v13.36: لا إشارة بحجم صفر

   g_active.active         = true;
   g_active.is_buy         = buy;
   g_active.state          = SETUP_CONFIRMED;
   g_active.signal_id      = StringFormat("%s_%s_%I64d_%d", _Symbol, buy ? "BUY" : "SELL", (long)gT[i], ++g_hist_seq);
   g_active.zone_id        = best.id;
   g_active.zone_top       = best.top;
   g_active.zone_bottom    = best.bot;
   g_active.entry          = entry_eff;
   g_active.sl             = sl;
   g_active.tp1            = tp1;
   g_active.tp2            = tp2;
   g_active.tp1_hit        = false;
   g_active.confirmed_bar  = i;
   g_active.confirmed_time = gT[i];
   g_active.score          = best.score;
   g_active.grade          = GradeOf(best.score);
   g_active.mask           = best.mask;
   g_active.tags           = MaskToString(best.mask);
   g_active.confidence     = (int)MathMin(99, best.score + ((best.mask & MASK_JDS) != 0 ? 8 : 0));
   g_active.lots           = lots;
   g_active.risk_usd       = risk_usd;
   g_active.risk_pct       = risk_pct;
   g_active.cost_entry_r   = 0.0;   // v13.36: الانزلاق مدمج في السعر ولم يعد يُخصم مرتين
   g_active.cost_comm_r    = comm_r;

   g_signal_seq++;                  // v13.37: يستهلكه الـ EA
   g_tr_risk = risk_eff;
   g_tr_cost = friction;
   g_tr_rr1  = rr1_eff;
   g_tr_rr2  = rr2_eff;
   MarkUsed(best.id);

   BufSig[i]   = buy ? 1.0 : -1.0;
   BufEntry[i] = g_active.entry;
   BufSL[i]    = sl;
   BufTP1[i]   = tp1;
   g_last_closed_bar = i;
   DrawHistoricalSignal(g_active);

   if(live && InpAlertConfirmed && !g_tester)
      Alert(StringFormat("[QSMC] %s %s %.2fL @ %s SL %s TP1 %s TP2 %s Score %d",
                         _Symbol, buy ? "BUY" : "SELL", lots,
                         DoubleToString(g_active.entry, _Digits), DoubleToString(sl, _Digits),
                         DoubleToString(tp1, _Digits), DoubleToString(tp2, _Digits), g_active.score));
   if(live && InpEnableAIBridge)
      ExportAIPayload("SIGNAL_CONFIRMED");
}

bool TryConfirmZoneOnBar(CZone *z, const int i, const long spread_pts, const bool live)
{
   double tol = MathMax(0.0, InpTouchTolATR) * AtrAt(i);
   if(gL[i] > z.top + tol || gH[i] < z.bot - tol) { g_block_cnt[BLK_NOTOUCH]++; return false; }
   double wick_ratio = 0.0;
   if(!CheckRejectionTrigger(i, z.bullish, wick_ratio)) { g_block_cnt[BLK_NOREJECT]++; return false; }
   double atr = AtrAt(i);
   double entry = z.bullish ? (gC[i] + spread_pts * _Point) : gC[i];
   double sl_buf = atr * InpSLBufferATR;
   double sl = z.bullish ? (z.bot - sl_buf) : (z.top + sl_buf);
   double risk = MathAbs(entry - sl);
   if(risk < atr * InpMinRiskATR || risk > atr * InpMaxRiskATR)
   {
      BlockCode(BLK_RISK, StringFormat("RISK %.2f ATR", risk / atr));
      return false;
   }
   if((spread_pts * _Point) > risk * 0.25)
   {
      BlockCode(BLK_SPREAD, "SPREAD > 25% RISK");
      return false;
   }
   double chk_lots = 0.0, chk_usd = 0.0, chk_pct = 0.0, chk_comm = 0.0;
   ComputePositionSizing(risk, chk_lots, chk_usd, chk_pct, chk_comm);
   if(chk_lots <= 0.0)
   {
      BlockCode(BLK_LOT, "MIN LOT EXCEEDS TARGET RISK");
      return false;
   }
   double rr1 = InpMinRR1, rr2 = InpRR2;
   double tp1 = 0.0, tp2 = 0.0;
   // v13.37: الهدف = أقرب سيولة معاكسة داخل InpMaxTargetR، وإلا R ثابت
   bool has_lq = (InpTargetMode == TARGET_LIQUIDITY) && LiquidityTargets(z.bullish, entry, risk, tp1, tp2);
   if(has_lq)
   {
      rr1 = z.bullish ? (tp1 - entry) / risk : (entry - tp1) / risk;
      rr2 = z.bullish ? (tp2 - entry) / risk : (entry - tp2) / risk;
      if(rr2 < rr1 + 0.5)
      {
         rr2 = rr1 + MathMax(0.5, InpRR2 - InpMinRR1);
         tp2 = z.bullish ? (entry + risk * rr2) : (entry - risk * rr2);
      }
   }
   else
   {
      tp1 = z.bullish ? (entry + risk * rr1) : (entry - risk * rr1);
      tp2 = z.bullish ? (entry + risk * rr2) : (entry - risk * rr2);
   }
   double friction = 0.0;
   if(InpEnableObstacleFilter)
   {
      friction = LiquidityObstacleScore(z.bullish, entry, tp1, tp2, z.id);
      if(friction > InpMaxPathFriction)
      {
         BlockCode(BLK_FRICTION, StringFormat("OBS SCORE %.2f>%.2f", friction, InpMaxPathFriction));
         return false;
      }
   }
   // v13.34: tags only, no score weight until the calibration report justifies it
   if(g_flow[i].from_ticks) z.mask |= MASK_OFD;
   if(QF_DeltaFlip(g_flow[i], gH[i], gL[i], gC[i], z.bullish)) z.mask |= MASK_FLIP;
   double vah = 0.0, val = 0.0;
   if(QF_ValueArea(g_vp, g_vp_best, g_vp_base, g_vp_step, 0.70, vah, val))
   {
      double edge = z.bullish ? val : vah;
      if(z.bot <= edge && z.top >= edge) z.mask |= MASK_VA;
   }
   ConfirmSetupExecution(z, i, entry, sl, risk, rr1, rr2, tp1, tp2, friction, live);
   // v13.37: شفافية — إن لم تُوجد سيولة أمامية سقط الهدف إلى R ثابت
   if(InpTargetMode == TARGET_LIQUIDITY && !has_lq && g_active.active)
      g_active.tags = g_active.tags + "|FIXTP";
   return true;
}

bool ZoneQualifiesForSetup(CZone *z, const int i)
{
   if(z == NULL || z.dead || z.score < InpMinTradeScore) return false;
   if(z.born >= i || IsUsed(z.id)) return false;
   bool zbuy = z.bullish;
   if(InpRequireStructOrRev && !ContextAllowsTrade(zbuy, z)) return false;   // v13.37: AND
   if(!RegimeAllowsTrade()) return false;                                   // v13.37
   return true;
}

void TryCreateSetup(const int i, const bool live)
{
   g_blocker = "";
   if(i < 40 || i == g_last_closed_bar) return;
   if(g_active.active && g_active.state == SETUP_CONFIRMED) return;

   if(g_active.state == SETUP_RETEST)
   {
      CZone *pz = FindZone(g_active.zone_id);
      double dist_away = (pz != NULL) ? (pz.bullish ? (gL[i] - pz.top) : (pz.bot - gH[i])) : 0.0;
      if(pz == NULL || pz.dead || IsUsed(pz.id))
         CancelPendingSetup("ZONE INVALIDATED", BLK_ZONEDEAD);
      else if(InpRetestTimeout > 0 && (i - g_active.retest_bar) > InpRetestTimeout)
         CancelPendingSetup("RETEST TIMEOUT", BLK_TIMEOUT);
      else if(g_atr > 0.0 && dist_away > g_atr * 1.2)
         CancelPendingSetup("PRICE LEFT ZONE", BLK_LEFTZONE);
   }
   else if(g_active.state == SETUP_READY)
   {
      CZone *rz = FindZone(g_active.zone_id);
      if(rz == NULL || rz.dead || IsUsed(rz.id) ||
         (InpRetestTimeout > 0 && (i - g_active.created_bar) > InpRetestTimeout * 2))
         CancelPendingSetup("READY EXPIRED", BLK_TIMEOUT);
   }

   if(InpEnableDeadZones && InpBlockInDeadTime && (g_dead_time || g_dead_vol))
   {
      BlockCode(BLK_DEAD, "HALT: " + g_dead_why);
      if(g_active.state == SETUP_READY || g_active.state == SETUP_RETEST)
         CancelPendingSetup("HALT: " + g_dead_why, BLK_DEAD);
      return;
   }
   if(g_atr_fallback && InpAtrFallbackPoints > 0.0)
   {
      BlockCode(BLK_DATA, "ATR NOT READY");
      return;
   }
   long dk_now = DayKey(gT[i]);
   if(dk_now != g_day_key) { g_day_key = dk_now; g_day_r = 0.0; g_day_losses = 0; }
   if(InpMaxDailyLossR > 0.0 && g_day_r <= -MathAbs(InpMaxDailyLossR))
   {
      BlockCode(BLK_DAILY, StringFormat("DAILY STOP %.2fR", g_day_r));
      return;
   }
   if(!RegimeAllowsTrade())     // v13.37: حالة سوق غير صالحة (هادئ/متطاير)
   {
      BlockCode(BLK_REGIME, g_regime_txt);
      return;
   }
   if(InpMaxConsecLosses > 0 && g_day_losses >= InpMaxConsecLosses)
   {
      BlockCode(BLK_DAILY, StringFormat("CONSEC LOSSES %d", g_day_losses));
      return;
   }
   long spread_pts = live ? (long)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) : (long)gS[i];
   double spread_px = (double)spread_pts * _Point;
   double atr_gate  = AtrAt(i);
   // v13.36: سقف السبريد نسبةً من ATR (يعمل على كل الأزواج) + سقف مطلق احتياطي
   if(spread_px > InpMaxSpreadPoints * _Point ||
      (atr_gate > 0.0 && spread_px > atr_gate * InpMaxSpreadATR))
   {
      BlockCode(BLK_SPREAD, StringFormat("SPREAD %d pts (%.2f ATR)", (int)spread_pts,
                                         (atr_gate > 0.0 ? spread_px / atr_gate : 0.0)));
      return;
   }
   if(g_adx < InpADXChopLevel)
   {
      BlockCode(BLK_CHOP, StringFormat("CHOP (ADX %.1f)", g_adx));
      return;
   }

   if(g_active.state == SETUP_RETEST)
   {
      CZone *pz = FindZone(g_active.zone_id);
      if(pz != NULL)
      {
         TryConfirmZoneOnBar(pz, i, spread_pts, live);
         return;
      }
   }
   if(g_active.state == SETUP_READY)
   {
      CZone *rz = FindZone(g_active.zone_id);
      if(rz != NULL && gL[i] <= rz.top && gH[i] >= rz.bot)
      {
         g_active.state       = SETUP_RETEST;
         g_active.retest_bar  = i;
         g_active.retest_time = gT[i];
         TryConfirmZoneOnBar(rz, i, spread_pts, live);
         return;
      }
   }

   CZone *best_touched = NULL;
   double best_touched_rank = -1000.0;
   CZone *best_ready = NULL;
   double best_ready_rank = -1000.0;
   for(int k = 0; k < m_zones.Total(); k++)
   {
      CZone *z = m_zones.At(k);
      if(!ZoneQualifiesForSetup(z, i)) continue;
      bool touched = (gL[i] <= z.top && gH[i] >= z.bot);
      if(touched && z.rank_cache > best_touched_rank)
      {
         best_touched_rank = z.rank_cache;
         best_touched = z;
      }
      else if(!touched && Eligible(z, gC[i]) && z.rank_cache > best_ready_rank)
      {
         best_ready_rank = z.rank_cache;
         best_ready = z;
      }
   }
   if(best_touched == NULL && best_ready == NULL)
      g_block_cnt[BLK_QUALIFY]++;          // v13.36: لا مرشح مؤهل على هذه الشمعة

   if(best_touched != NULL)
   {
      ResetSetup(g_active);
      g_active.active       = false;
      g_active.is_buy       = best_touched.bullish;
      g_active.state        = SETUP_RETEST;
      g_active.zone_id      = best_touched.id;
      g_active.zone_top     = best_touched.top;
      g_active.zone_bottom  = best_touched.bot;
      g_active.created_bar  = i;
      g_active.created_time = gT[i];
      g_active.retest_bar   = i;
      g_active.retest_time  = gT[i];
      g_active.score        = best_touched.score;
      g_active.grade        = GradeOf(best_touched.score);
      TryConfirmZoneOnBar(best_touched, i, spread_pts, live);
      return;
   }
   if(best_ready != NULL && g_active.state == SETUP_NONE)
   {
      ResetSetup(g_active);
      g_active.active       = false;
      g_active.is_buy       = best_ready.bullish;
      g_active.state        = SETUP_READY;
      g_active.zone_id      = best_ready.id;
      g_active.zone_top     = best_ready.top;
      g_active.zone_bottom  = best_ready.bot;
      g_active.created_bar  = i;
      g_active.created_time = gT[i];
      g_active.score        = best_ready.score;
      g_active.grade        = GradeOf(best_ready.score);
   }
}

string TradeCsvName()
{
   string tag = _Symbol + "_" + EnumToString((ENUM_TIMEFRAMES)_Period);
   StringReplace(tag, "/", "_");
   StringReplace(tag, "\\", "_");
   return "QuantumSMC_Trades_" + tag + ".csv";
}
void AppendTradeCsv(const int i, const ENUM_SETUP_STATE outcome,
                    const double gross_r, const double net_r)
{
   // v13.37: سجل صفقة لكل صفقة — وقود مرحلة التحقق
   if(!InpExportPerfReport) return;
   int h = FileOpen(TradeCsvName(), FILE_READ | FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON, ',');
   if(h == INVALID_HANDLE) return;
   FileSeek(h, 0, SEEK_END);
   if(FileSize(h) == 0)
      FileWrite(h, "signal_id", "closed_time", "side", "outcome", "score", "grade",
                "gross_r", "net_r", "lots", "risk_price", "rr1", "rr2",
                "entry", "sl", "tp1", "tp2", "bars_held", "session", "regime",
                "atr_pct", "spread_pts", "tags");
   FileWrite(h, g_last_trade.signal_id,
             TimeToString(g_last_trade.closed_time, TIME_DATE | TIME_MINUTES),
             (g_last_trade.is_buy ? "BUY" : "SELL"),
             StateName(outcome), g_last_trade.score, g_last_trade.grade,
             DoubleToString(gross_r, 3), DoubleToString(net_r, 3),
             DoubleToString(g_last_trade.lots, 2), DoubleToString(g_tr_risk, _Digits),
             DoubleToString(g_tr_rr1, 2), DoubleToString(g_tr_rr2, 2),
             DoubleToString(g_active.entry, _Digits), DoubleToString(g_active.sl, _Digits),
             DoubleToString(g_active.tp1, _Digits), DoubleToString(g_active.tp2, _Digits),
             (i - g_active.confirmed_bar), SessionName(gT[i]), g_regime_txt,
             DoubleToString(g_atr_pct, 1), DoubleToString((double)gS[i], 1),
             g_active.tags);
   FileClose(h);
}

void RecordClosedTradeStats(const int i, const ENUM_SETUP_STATE outcome,
                            const double gross_r, const double exit_slip_r)
{
   // v13.36: الانزلاق مدمج في g_active.entry و g_tr_risk، فلا يُخصم مرة ثانية.
   // تُخصم هنا فقط العمولة وانزلاق الخروج.
   double total_cost_r = g_active.cost_comm_r + exit_slip_r;
   double net_r = gross_r - total_cost_r;

   // v13.37: قاطع الخسارة اليومي
   long dk = DayKey(gT[i]);
   if(dk != g_day_key) { g_day_key = dk; g_day_r = 0.0; g_day_losses = 0; }
   g_day_r += net_r;
   if(net_r < 0.0) g_day_losses++;
   else            g_day_losses = 0;

   g_st_n++;
   g_st_gross_r += gross_r;
   g_st_sum_r   += net_r;

   if(gross_r > 0.0) g_st_gross_win_r  += gross_r;
   else              g_st_gross_loss_r += MathAbs(gross_r);

   if(net_r > 0.0)
   {
      g_st_win++;
      g_st_net_win_r += net_r;
      if(g_st_cur_streak > 0) g_st_cur_streak++; else g_st_cur_streak = 1;
      if(g_st_cur_streak > g_st_max_win_streak) g_st_max_win_streak = g_st_cur_streak;
   }
   else
   {
      g_st_loss++;
      g_st_net_loss_r += MathAbs(net_r);
      if(g_st_cur_streak < 0) g_st_cur_streak--; else g_st_cur_streak = -1;
      if(-g_st_cur_streak > g_st_max_loss_streak) g_st_max_loss_streak = -g_st_cur_streak;
   }

   if(outcome == SETUP_WIN)     g_st_tp2_wins++;
   if(outcome == SETUP_PARTIAL) g_st_partial_wins++;

   if(g_st_sum_r > g_st_peak_r) g_st_peak_r = g_st_sum_r;
   double dd = g_st_peak_r - g_st_sum_r;
   if(dd > g_st_max_dd_r) g_st_max_dd_r = dd;

   int sb = ScoreBucketIndex(g_active.score);
   g_score_buckets[sb].trades++;
   g_score_buckets[sb].gross_r += gross_r;
   g_score_buckets[sb].net_r   += net_r;
   if(net_r > 0.0) g_score_buckets[sb].wins++; else g_score_buckets[sb].losses++;

   int gi = GradeIndex(g_active.grade);
   g_grade_stats[gi].trades++;
   g_grade_stats[gi].gross_r += gross_r;
   g_grade_stats[gi].net_r   += net_r;
   if(net_r > 0.0) g_grade_stats[gi].wins++; else g_grade_stats[gi].losses++;

   for(int b = 0; b < MASK_COUNT; b++)
   {
      if((g_active.mask & ((ulong)1 << b)) != 0)
      {
         g_factor_stats[b].trades++;
         g_factor_stats[b].gross_r += gross_r;
         g_factor_stats[b].net_r   += net_r;
         if(net_r > 0.0) g_factor_stats[b].wins++; else g_factor_stats[b].losses++;
      }
   }

   g_last_trade.valid       = true;
   g_last_trade.is_buy      = g_active.is_buy;
   g_last_trade.outcome     = outcome;
   g_last_trade.signal_id   = g_active.signal_id;
   g_last_trade.grade       = g_active.grade;
   g_last_trade.score       = g_active.score;
   g_last_trade.closed_bar  = i;
   g_last_trade.closed_time = gT[i];
   g_last_trade.gross_r     = gross_r;
   g_last_trade.net_r       = net_r;
   g_last_trade.lots        = g_active.lots;

   AppendTradeCsv(i, outcome, gross_r, net_r);   // v13.37
}

void FinalizeClosedTrade(const int i, const ENUM_SETUP_STATE outcome,
                         const double gross_r, const double exit_slip_r,
                         const string event_name, const bool live)
{
   RecordClosedTradeStats(i, outcome, gross_r, exit_slip_r);
   g_active.state  = outcome;
   g_active.active = false;
   if(live && InpEnableAIBridge) ExportAIPayload(event_name);
   ResetSetup(g_active);
}

void UpdateActiveSetup(const int i, const bool live)
{
   if(!g_active.active || g_active.state != SETUP_CONFIRMED) return;
   if(i <= g_active.confirmed_bar) return;

   int bars_held = i - g_active.confirmed_bar;
   bool buy = g_active.is_buy;
   double sp = buy ? 0.0 : gS[i] * _Point;
   double hi = gH[i] + sp, lo = gL[i] + sp, cl = gC[i] + sp;
   double stop_slip_r = (g_tr_risk > _Point) ? (InpSlippagePoints * _Point / g_tr_risk) : 0.0;

   bool hit_sl  = buy ? (lo <= g_active.sl)  : (hi >= g_active.sl);
   bool hit_tp1 = !g_active.tp1_hit && (buy ? (hi >= g_active.tp1) : (lo <= g_active.tp1));
   bool hit_tp2 = buy ? (hi >= g_active.tp2) : (lo <= g_active.tp2);

   if(!hit_sl && !hit_tp1 && !hit_tp2)
   {
      if(bars_held >= InpMaxTradeBars)
      {
         g_st_time++;
         double pnl_r = buy ? (cl - g_active.entry) / g_tr_risk : (g_active.entry - cl) / g_tr_risk;
         if(g_active.tp1_hit) pnl_r = 0.5 * g_tr_rr1 + 0.5 * pnl_r;
         FinalizeClosedTrade(i, SETUP_INVALID, pnl_r, stop_slip_r, "TRADE_TIMEOUT", live);
      }
      return;
   }

   if(hit_sl && !hit_tp1 && !hit_tp2)
   {
      if(g_active.tp1_hit)
         FinalizeClosedTrade(i, SETUP_PARTIAL, g_tr_rr1 * 0.5, stop_slip_r * 0.5, "TRADE_CLOSED_BE", live);
      else
         FinalizeClosedTrade(i, SETUP_LOSS, -1.0, stop_slip_r, "TRADE_CLOSED_SL", live);
      return;
   }

   bool need_m1 = InpUseM1IntraBarSim && PeriodSeconds() > 60 &&
                  ((hit_sl && (hit_tp1 || hit_tp2)) || hit_tp1);
   if(need_m1)
   {
      MqlRates m1[];
      ArraySetAsSeries(m1, false);
      int cnt = CopyRates(_Symbol, PERIOD_M1, gT[i], DecisionTime(i) - 1, m1);
      if(cnt > 0)
      {
         g_st_m1_resolved++;
         for(int m = 0; m < cnt; m++)
         {
            double m_sp = buy ? 0.0 : (m1[m].spread > 0 ? m1[m].spread * _Point : sp);
            double m_hi = m1[m].high + m_sp;
            double m_lo = m1[m].low  + m_sp;
            bool m_sl  = buy ? (m_lo <= g_active.sl)  : (m_hi >= g_active.sl);
            bool m_tp1 = !g_active.tp1_hit && (buy ? (m_hi >= g_active.tp1) : (m_lo <= g_active.tp1));
            bool m_tp2 = buy ? (m_hi >= g_active.tp2) : (m_lo <= g_active.tp2);

            if(m_sl && (m_tp1 || m_tp2))
            {
               g_st_ambig++;
               if(g_active.tp1_hit)
                  FinalizeClosedTrade(i, SETUP_PARTIAL, g_tr_rr1 * 0.5, stop_slip_r * 0.5, "TRADE_AMBIGUOUS_BE", live);
               else
                  FinalizeClosedTrade(i, SETUP_LOSS, -1.0, stop_slip_r, "TRADE_AMBIGUOUS_SL", live);
               return;
            }
            if(m_sl)
            {
               if(g_active.tp1_hit)
                  FinalizeClosedTrade(i, SETUP_PARTIAL, g_tr_rr1 * 0.5, stop_slip_r * 0.5, "TRADE_CLOSED_BE", live);
               else
                  FinalizeClosedTrade(i, SETUP_LOSS, -1.0, stop_slip_r, "TRADE_CLOSED_SL", live);
               return;
            }
            if(m_tp1)
            {
               g_active.tp1_hit = true;
               g_active.sl = g_active.entry;
               if(live && InpAlertConfirmed && !g_tester)
                  Alert(StringFormat("[QSMC TARGET 1 HIT] %s %s TP1 Reached @ %s. SL secured at breakeven.",
                                     _Symbol, buy ? "BUY" : "SELL", DoubleToString(g_active.tp1, _Digits)));
            }
            if(m_tp2)
            {
               double gross_r = g_active.tp1_hit ? (0.5 * g_tr_rr1 + 0.5 * g_tr_rr2) : g_tr_rr2;
               if(live && InpAlertConfirmed && !g_tester)
                  Alert(StringFormat("[QSMC TARGET 2 WIN] %s %s Full Target TP2 Reached @ %s!",
                                     _Symbol, buy ? "BUY" : "SELL", DoubleToString(g_active.tp2, _Digits)));
               FinalizeClosedTrade(i, SETUP_WIN, gross_r, 0.0, "TRADE_CLOSED_TP2", live);
               return;
            }
         }
         if(bars_held >= InpMaxTradeBars)
         {
            g_st_time++;
            double pnl_r = buy ? (cl - g_active.entry) / g_tr_risk : (g_active.entry - cl) / g_tr_risk;
            if(g_active.tp1_hit) pnl_r = 0.5 * g_tr_rr1 + 0.5 * pnl_r;
            FinalizeClosedTrade(i, SETUP_INVALID, pnl_r, stop_slip_r, "TRADE_TIMEOUT", live);
         }
         return;
      }
   }

   if(hit_sl && (hit_tp1 || hit_tp2))
   {
      g_st_ambig++;
      if(g_active.tp1_hit)
         FinalizeClosedTrade(i, SETUP_PARTIAL, g_tr_rr1 * 0.5, stop_slip_r * 0.5, "TRADE_AMBIGUOUS_BE", live);
      else
         FinalizeClosedTrade(i, SETUP_LOSS, -1.0, stop_slip_r, "TRADE_AMBIGUOUS_SL", live);
      return;
   }
   if(hit_tp1)
   {
      g_active.tp1_hit = true;
      g_active.sl = g_active.entry;
      if(live && InpAlertConfirmed && !g_tester)
         Alert(StringFormat("[QSMC TARGET 1 HIT] %s %s TP1 Reached @ %s. SL secured at breakeven.",
                            _Symbol, buy ? "BUY" : "SELL", DoubleToString(g_active.tp1, _Digits)));
   }
   if(hit_tp2)
   {
      double gross_r = g_active.tp1_hit ? (0.5 * g_tr_rr1 + 0.5 * g_tr_rr2) : g_tr_rr2;
      if(live && InpAlertConfirmed && !g_tester)
         Alert(StringFormat("[QSMC TARGET 2 WIN] %s %s Full Target TP2 Reached @ %s!",
                            _Symbol, buy ? "BUY" : "SELL", DoubleToString(g_active.tp2, _Digits)));
      FinalizeClosedTrade(i, SETUP_WIN, gross_r, 0.0, "TRADE_CLOSED_TP2", live);
      return;
   }
   if(bars_held >= InpMaxTradeBars)
   {
      g_st_time++;
      double pnl_r = buy ? (cl - g_active.entry) / g_tr_risk : (g_active.entry - cl) / g_tr_risk;
      if(g_active.tp1_hit) pnl_r = 0.5 * g_tr_rr1 + 0.5 * pnl_r;
      FinalizeClosedTrade(i, SETUP_INVALID, pnl_r, stop_slip_r, "TRADE_TIMEOUT", live);
   }
}

//==================== GRAPHICS ====================
void Background(const string name, const ENUM_BASE_CORNER corner, const int x, const int y,
                const int w, const int h)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, corner);
      ObjectSetInteger(0, name, OBJPROP_BGCOLOR, C'16,20,26');
      ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, name, OBJPROP_COLOR, C'45,55,72');
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
}
void Panel(const string name, const ENUM_BASE_CORNER corner, const int x, const int y,
           const string txt, const color col)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, corner);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
      ObjectSetString(0, name, OBJPROP_FONT, "Trebuchet MS Bold");
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, name, OBJPROP_COLOR, col);
}
string FormatPOIShort(const string zone_id)
{
   CZone *z = FindZone(zone_id);
   if(z == NULL) return "None";
   return StringFormat("%s-%s[%d]", DoubleToString(z.bot, _Digits),
                       DoubleToString(z.top, _Digits), z.score);
}
void DrawMainDash()
{
   if(!InpShowMainDash)
   {
      ObjectsDeleteAll(0, "QSMC13_MD_");
      g_dash_main_h = 0;
      return;
   }
   int x = InpPanelX;
   int y = InpPanelY;
   string s[9];
   color  c[9];
   int n = 0;
   s[n] = StringFormat("QUANTUM SMC v13.36 | %s %s [SIM]", _Symbol, EnumToString(Period()));
   c[n++] = clrGold;
   string ltf_s = (g_trend > 0) ? "BULL" : (g_trend < 0 ? "BEAR" : "NEUT");
   string htf_s = (g_htf_bias > 0) ? "BULL" : (g_htf_bias < 0 ? "BEAR" : "NEUT");
   s[n] = StringFormat("BIAS: LTF:%s HTF:%s Net:%+d | ADX:%.1f(%s) | %s",
                       ltf_s, htf_s, g_bias, g_adx, (g_adx >= 25.0 ? "TRD" : "CHP"),
                       g_regime_txt);
   c[n++] = (g_trend > 0) ? clrLime : (g_trend < 0 ? clrTomato : clrSilver);
   s[n] = StringFormat("LVL: EstPOC:%s | D1O:%s | Asia:%s/%s",
                       JsonPrice(g_poc), JsonPrice(g_d1_open), JsonPrice(g_asia_hi), JsonPrice(g_asia_lo));
   c[n++] = clrSkyBlue;
   if(g_active.active && g_active.state == SETUP_CONFIRMED)
   {
      s[n] = StringFormat("ACT: %s %.3fL(%s %.0f) [%s%d] @%s SL:%s",
                          g_active.is_buy ? "BUY" : "SELL", g_active.lots,
                          AccountInfoString(ACCOUNT_CURRENCY), g_active.risk_usd,
                          g_active.grade, g_active.score, JsonPrice(g_active.entry), JsonPrice(g_active.sl));
      c[n++] = g_active.is_buy ? clrLime : clrTomato;
      s[n] = StringFormat("TGT: TP1:%s(%.1fR)%s TP2:%s(%.1fR) Obs:%.1f",
                          JsonPrice(g_active.tp1), g_tr_rr1, g_active.tp1_hit ? "*" : "",
                          JsonPrice(g_active.tp2), g_tr_rr2, g_tr_cost);
      c[n++] = clrCyan;
   }
   else
   {
      string st_txt = (g_active.state == SETUP_RETEST) ? StringFormat("RETEST %s @%s-%s", g_active.is_buy ? "BUY" : "SELL", JsonPrice(g_active.zone_bottom), JsonPrice(g_active.zone_top)) :
                      (g_active.state == SETUP_READY)  ? StringFormat("READY %s @%s-%s", g_active.is_buy ? "BUY" : "SELL", JsonPrice(g_active.zone_bottom), JsonPrice(g_active.zone_top)) :
                      "Scanning High-Score POI...";
      string why = (g_blocker != "") ? g_blocker : ((g_dead_why != "") ? g_dead_why : st_txt);
      s[n] = "STAT: " + why;
      c[n++] = (g_blocker != "" || g_dead_why != "") ? clrCoral :
               (g_active.state == SETUP_RETEST ? clrGold : clrLightSlateGray);
      s[n] = StringFormat("TOP B:%s | S:%s", FormatPOIShort(g_best_buy), FormatPOIShort(g_best_sell));
      c[n++] = clrWheat;
   }
   double wr = (g_st_n > 0) ? (100.0 * g_st_win / g_st_n) : 0.0;
   double pf = (g_st_net_loss_r > 0.0) ? (g_st_net_win_r / g_st_net_loss_r) : (g_st_net_win_r > 0.0 ? 9.99 : 0.0);
   double exp_r = (g_st_n > 0) ? (g_st_sum_r / g_st_n) : 0.0;
   s[n] = StringFormat("PERF: %dT W:%d L:%d(%.0f%%) PF:%.2f Exp:%+.2fR DD:%.1fR",
                       g_st_n, g_st_win, g_st_loss, wr, pf, exp_r, g_st_max_dd_r);
   c[n++] = (g_st_sum_r >= 0.0) ? clrMediumSpringGreen : clrLightPink;
   s[n] = StringFormat("NET:%+.1fR (Gross:%+.1fR) | Amb:%d M1:%d | ADR:%.0f%%",
                       g_st_sum_r, g_st_gross_r, g_st_ambig, g_st_m1_resolved, g_adr_pct);
   c[n++] = clrSilver;

   int row_h = 15;
   g_dash_main_h = 14 + n * row_h;
   Background("QSMC13_MD_BG", CORNER_LEFT_UPPER, x, y, 455, g_dash_main_h);
   for(int k = 0; k < n; k++)
      Panel(StringFormat("QSMC13_MD_%d", k), CORNER_LEFT_UPPER, x + 8, y + 7 + k * row_h, s[k], c[k]);
   for(int k = n; k < 16; k++)
      ObjectDelete(0, StringFormat("QSMC13_MD_%d", k));
}
void DrawMiniDash(const int start_y, int &out_h)
{
   if(!InpShowMiniDash)
   {
      ObjectsDeleteAll(0, "QSMC13_MINI_");
      out_h = 0;
      return;
   }
   int x = InpPanelX;
   string s[2];
   color  c[2];
   int last_idx = (gN >= 2) ? (gN - 2) : 0;
   double d_val = (last_idx < ArraySize(BufDelta)) ? BufDelta[last_idx] : 0.0;
   string src_txt = (last_idx < ArraySize(g_flow) && g_flow[last_idx].from_ticks) ? "Tick" : "Candle";
   s[0] = StringFormat("FLOW(%s): Dlt:%+.0f | Div:%s | Abs:%s | RR:%.1f/%.1f",
                       src_txt, d_val,
                       (g_div != 0 ? (g_div > 0 ? "BUL" : "BER") : "NO"),
                       (g_abs != 0 ? (g_abs > 0 ? "BUL" : "BER") : "NO"),
                       InpMinRR1, InpRR2);
   c[0] = clrAquamarine;
   s[1] = StringFormat("GATE: Dead:%s | Jds:%s | News:%dm | GMT:%+dh",
                       (g_dead_time || g_dead_vol ? "ON" : "OFF"),
                       (g_judas_detected ? g_judas_type : "NO"),
                       InpNewsBufferMin, g_gmt_off / 3600);
   c[1] = (g_dead_time || g_dead_vol ? clrRed : clrSilver);
   out_h = 14 + 2 * 15;
   Background("QSMC13_MINI_BG", CORNER_LEFT_UPPER, x, start_y, 455, out_h);
   for(int k = 0; k < 2; k++)
      Panel(StringFormat("QSMC13_MINI_%d", k), CORNER_LEFT_UPPER, x + 8, start_y + 7 + k * 15, s[k], c[k]);
}
void DrawTag(const string name, const datetime t, const double price, const string txt, const color col)
{
   if(!ObjectCreate(0, name, OBJ_TEXT, 0, t, price)) return;
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, name, OBJPROP_COLOR, col);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}
void DrawLevel(const string name, const datetime t1, const datetime t2, const double price,
               const color col, const ENUM_LINE_STYLE style)
{
   if(!ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price)) return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, col);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}
void DrawHistoricalSignal(const SSetup &s)
{
   string base = "QSMC13_HIST_" + s.signal_id;
   if(ObjectFind(0, base + "_ARROW") >= 0) return;
   if(ObjectCreate(0, base + "_ARROW", OBJ_ARROW, 0, s.confirmed_time, s.entry))
   {
      ObjectSetInteger(0, base + "_ARROW", OBJPROP_ARROWCODE, s.is_buy ? 233 : 234);
      ObjectSetInteger(0, base + "_ARROW", OBJPROP_COLOR, s.is_buy ? clrLime : clrTomato);
      ObjectSetInteger(0, base + "_ARROW", OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, base + "_ARROW", OBJPROP_ANCHOR, s.is_buy ? ANCHOR_TOP : ANCHOR_BOTTOM);
      ObjectSetInteger(0, base + "_ARROW", OBJPROP_SELECTABLE, false);
   }
   string lbl = StringFormat("%s [%s%d]", s.is_buy ? "B" : "S", s.grade, s.score);
   DrawTag(base + "_TAG", s.confirmed_time, s.is_buy ? s.sl : s.entry, lbl, clrWhite);
}
void DrawZones()
{
   ObjectsDeleteAll(0, "QSMC13_Z_");
   if(!InpEnableGoldPOI || gN <= 0) return;
   datetime t_now = gT[gN - 1];
   datetime t_ext = t_now + PeriodSeconds() * 15;
   int drawn = 0;
   double d_top[], d_bot[];
   bool   d_bull[];
   int cap = MathMax(1, InpMaxDrawZones);
   ArrayResize(d_top, cap);
   ArrayResize(d_bot, cap);
   ArrayResize(d_bull, cap);
   for(int k = 0; k < m_zones.Total() && drawn < InpMaxDrawZones; k++)
   {
      CZone *z = m_zones.At(k);
      if(z == NULL || z.dead || z.score < InpMinDrawScore) continue;
      bool overlap = false;
      for(int j = 0; j < drawn; j++)
         if(d_bull[j] == z.bullish && z.bot <= d_top[j] && z.top >= d_bot[j])
         {
            overlap = true;
            break;
         }
      if(overlap) continue;
      d_top[drawn] = z.top;
      d_bot[drawn] = z.bot;
      d_bull[drawn] = z.bullish;
      string name = "QSMC13_Z_" + z.id;
      int start = (z.type == "BREAKER") ? z.born : z.bar;
      datetime t_start = (start >= 0 && start < gN) ? gT[start] : t_now;
      color col;
      if(z.id == g_best_all && z.score >= InpMinGoldenScore) col = InpColorStrongest;
      else if(z.type == "BREAKER")                         col = z.bullish ? InpColorBreakerBull : InpColorBreakerBear;
      else if(z.score >= InpMinGoldenScore)                col = InpColorGolden;
      else if(z.score >= InpMinTradeScore)                 col = z.bullish ? clrSeaGreen : clrFireBrick;
      else                                                 col = z.bullish ? clrDarkOliveGreen : clrBrown;
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t_start, z.top, t_ext, z.bot);
      ObjectSetInteger(0, name, OBJPROP_COLOR, col);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      DrawTag(name + "_T", t_now, z.top, StringFormat("%s %d", z.type, z.score), clrWhite);
      drawn++;
   }
   if(InpShowDeadZones && InpMaxDeadShown > 0)
   {
      int dead_drawn = 0;
      for(int k = m_zones.Total() - 1; k >= 0 && dead_drawn < InpMaxDeadShown; k--)
      {
         CZone *z = m_zones.At(k);
         if(z == NULL || !z.dead) continue;
         string name = "QSMC13_Z_DEAD_" + z.id;
         int start = (z.type == "BREAKER") ? z.born : z.bar;
         datetime t_start = (start >= 0 && start < gN) ? gT[start] : t_now;
         ObjectCreate(0, name, OBJ_RECTANGLE, 0, t_start, z.top, t_now, z.bot);
         ObjectSetInteger(0, name, OBJPROP_COLOR, clrDimGray);
         ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT);
         ObjectSetInteger(0, name, OBJPROP_BACK, true);
         ObjectSetInteger(0, name, OBJPROP_FILL, false);
         ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
         dead_drawn++;
      }
   }
   for(int k = m_structs.Total() - 1; k >= MathMax(0, m_structs.Total() - 8); k--)
   {
      CStruct *st = m_structs.At(k);
      if(st == NULL) continue;
      string name = StringFormat("QSMC13_Z_STR_%d", k);
      color col = st.bullish ? clrLime : clrTomato;
      DrawLevel(name, st.from_t, st.to_t, st.price, col, STYLE_SOLID);
      DrawTag(name + "_T", st.from_t, st.price, st.type, col);
   }
   int liq = 0;
   for(int k = m_liq.Total() - 1; k >= 0 && liq < 8; k--)
   {
      CLiq *q = m_liq.At(k);
      if(q == NULL || q.swept) continue;
      string name = StringFormat("QSMC13_Z_LIQ_%d", k);
      DrawLevel(name, q.time, t_ext, q.price, clrSilver, STYLE_DOT);
      DrawTag(name + "_T", t_ext, q.price, q.is_high ? "BSL" : "SSL", clrSilver);
      liq++;
   }
   int m_total = ArraySize(g_marks);
   int m_start = MathMax(0, m_total - 25);
   for(int m = m_start; m < m_total; m++)
   {
      string aname = StringFormat("QSMC13_Z_ABS_%d", m);
      if(ObjectCreate(0, aname, OBJ_ARROW, 0, g_marks[m].t, g_marks[m].price))
      {
         ObjectSetInteger(0, aname, OBJPROP_ARROWCODE, 159);
         ObjectSetInteger(0, aname, OBJPROP_COLOR, g_marks[m].buy ? InpColorAbsBuy : InpColorAbsSell);
         ObjectSetInteger(0, aname, OBJPROP_WIDTH, 1);
         ObjectSetInteger(0, aname, OBJPROP_SELECTABLE, false);
      }
   }
}
void SetTradeLine(const string name, const datetime t1, const datetime t2, const double price,
                  const color col, const int width, const ENUM_LINE_STYLE style)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
      ObjectSetInteger(0, name, OBJPROP_COLOR, col);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
      ObjectSetInteger(0, name, OBJPROP_STYLE, style);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
   }
   else
   {
      ObjectSetInteger(0, name, OBJPROP_TIME, 0, t1);
      ObjectSetDouble(0, name, OBJPROP_PRICE, 0, price);
      ObjectSetInteger(0, name, OBJPROP_TIME, 1, t2);
      ObjectSetDouble(0, name, OBJPROP_PRICE, 1, price);
   }
}
void DrawSetup()
{
   if(!g_active.active || g_active.state != SETUP_CONFIRMED)
   {
      ObjectsDeleteAll(0, "QSMC13_TR_");
      return;
   }
   datetime t1 = g_active.confirmed_time;
   datetime t2 = t1 + PeriodSeconds() * 40;
   SetTradeLine("QSMC13_TR_ENTRY", t1, t2, g_active.entry, clrDodgerBlue, 2, STYLE_SOLID);
   SetTradeLine("QSMC13_TR_SL",    t1, t2, g_active.sl,    clrCrimson, 2, STYLE_SOLID);
   SetTradeLine("QSMC13_TR_TP1",   t1, t2, g_active.tp1,   clrMediumSeaGreen, 1, STYLE_DASH);
   SetTradeLine("QSMC13_TR_TP2",   t1, t2, g_active.tp2,   clrLimeGreen, 2, STYLE_SOLID);
}

//==================== REPORTS & AI BRIDGE ====================
string JsonEscape(string s)
{
   StringReplace(s, "\\", "\\\\");
   StringReplace(s, "\"", "\\\"");
   StringReplace(s, "\r", "\\r");
   StringReplace(s, "\n", "\\n");
   StringReplace(s, "\t", "\\t");
   return s;
}

void ExportPerformanceAndCalibrationReports(const bool force)
{
   if(!InpExportPerfReport) return;
   // v13.36: خنق الكتابة — لا ملفات على كل شمعة
   static datetime last_try = 0;
   if(!force && last_try > 0 && TimeCurrent() - last_try < 60) return;
   last_try = TimeCurrent();

   double wr = (g_st_n > 0) ? (100.0 * g_st_win / g_st_n) : 0.0;
   double pf_net = (g_st_net_loss_r > 0.0) ? (g_st_net_win_r / g_st_net_loss_r) : (g_st_net_win_r > 0.0 ? 9.99 : 0.0);
   double pf_grs = (g_st_gross_loss_r > 0.0) ? (g_st_gross_win_r / g_st_gross_loss_r) : (g_st_gross_win_r > 0.0 ? 9.99 : 0.0);
   double exp_net = (g_st_n > 0) ? (g_st_sum_r / g_st_n) : 0.0;
   double avg_win = (g_st_win > 0) ? (g_st_net_win_r / g_st_win) : 0.0;
   double avg_los = (g_st_loss > 0) ? (g_st_net_loss_r / g_st_loss) : 0.0;

   string rpt = "";
   rpt += StringFormat("QuantumSMC Gold AI v13.36 - Performance & Attribution Report (%s %s)\n", _Symbol, EnumToString(Period()));
   rpt += "========================================================================\n";
   rpt += StringFormat("Trades: %d | Wins: %d (TP2:%d, PartialBE:%d) | Losses: %d | WinRate: %.2f%%\n",
                       g_st_n, g_st_win, g_st_tp2_wins, g_st_partial_wins, g_st_loss, wr);
   rpt += StringFormat("Gross R: %+.2f | Net R (after Comm/Slip): %+.2f | PF(Net): %.2f | PF(Gross): %.2f\n",
                       g_st_gross_r, g_st_sum_r, pf_net, pf_grs);
   rpt += StringFormat("Expectancy(Net): %+.3fR | AvgWin: +%.2fR | AvgLoss: -%.2fR | MaxDD: %.2fR\n",
                       exp_net, avg_win, avg_los, g_st_max_dd_r);
   rpt += StringFormat("MaxWinStreak: %d | MaxLossStreak: %d | Timeouts: %d | Ambiguous: %d | M1-Resolved: %d\n",
                       g_st_max_win_streak, g_st_max_loss_streak, g_st_time, g_st_ambig, g_st_m1_resolved);
   rpt += "----------------------------------------------------------------------\n";
   rpt += "Decision funnel (why setups were skipped):\n";
   for(int b = 0; b < BLK_COUNT; b++)
      if(g_block_cnt[b] > 0)
         rpt += StringFormat("  %-20s %d\n", BlockCodeName(b), g_block_cnt[b]);

   string tag = _Symbol + "_" + EnumToString((ENUM_TIMEFRAMES)_Period);
   StringReplace(tag, "/", "_");
   StringReplace(tag, "\\", "_");
   int hr = FileOpen("QuantumSMC_Performance_" + tag + ".txt", FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(hr != INVALID_HANDLE)
   {
      FileWriteString(hr, rpt);
      FileClose(hr);
   }

   int hc = FileOpen("QuantumSMC_Calibration_" + tag + ".csv", FILE_WRITE | FILE_CSV | FILE_ANSI | FILE_COMMON, ',');
   if(hc != INVALID_HANDLE)
   {
      FileWrite(hc, "Category", "Key", "Trades", "Wins", "Losses", "WinRatePct", "GrossR", "NetR", "ExpectancyNetR");
      for(int i = 0; i < 6; i++)
      {
         int tr = g_score_buckets[i].trades;
         double bwr = (tr > 0) ? (100.0 * g_score_buckets[i].wins / tr) : 0.0;
         double bexp = (tr > 0) ? (g_score_buckets[i].net_r / tr) : 0.0;
         FileWrite(hc, "SCORE_BUCKET", ScoreBucketName(i), tr, g_score_buckets[i].wins, g_score_buckets[i].losses,
                   DoubleToString(bwr, 2), DoubleToString(g_score_buckets[i].gross_r, 2),
                   DoubleToString(g_score_buckets[i].net_r, 2), DoubleToString(bexp, 3));
      }
      for(int i = 0; i < 5; i++)
      {
         int tr = g_grade_stats[i].trades;
         double gwr = (tr > 0) ? (100.0 * g_grade_stats[i].wins / tr) : 0.0;
         double gexp = (tr > 0) ? (g_grade_stats[i].net_r / tr) : 0.0;
         FileWrite(hc, "GRADE", GradeByIndex(i), tr, g_grade_stats[i].wins, g_grade_stats[i].losses,
                   DoubleToString(gwr, 2), DoubleToString(g_grade_stats[i].gross_r, 2),
                   DoubleToString(g_grade_stats[i].net_r, 2), DoubleToString(gexp, 3));
      }
      for(int b = 0; b < MASK_COUNT; b++)
      {
         int tr = g_factor_stats[b].trades;
         double fwr = (tr > 0) ? (100.0 * g_factor_stats[b].wins / tr) : 0.0;
         double fexp = (tr > 0) ? (g_factor_stats[b].net_r / tr) : 0.0;
         FileWrite(hc, "FACTOR", MaskBitName(b), tr, g_factor_stats[b].wins, g_factor_stats[b].losses,
                   DoubleToString(fwr, 2), DoubleToString(g_factor_stats[b].gross_r, 2),
                   DoubleToString(g_factor_stats[b].net_r, 2), DoubleToString(fexp, 3));
      }
      // v13.36: قِمع القرار — عدد مرات الرفض لكل سبب
      for(int b = 0; b < BLK_COUNT; b++)
      {
         if(g_block_cnt[b] <= 0) continue;
         FileWrite(hc, "BLOCK", BlockCodeName(b), g_block_cnt[b], 0, 0,
                   DoubleToString(0.0, 2), DoubleToString(0.0, 2),
                   DoubleToString(0.0, 2), DoubleToString(0.0, 3));
      }
      FileClose(hc);
   }
}

void ExportAIPayload(const string event_type)
{
   if(!InpEnableAIBridge) return;
   int last_closed = (gN >= 2) ? (gN - 2) : 0;
   datetime cur_t  = (gN > 0 && ArraySize(gT) == gN) ? gT[last_closed] : TimeCurrent();
   datetime utc_t  = cur_t - g_gmt_off;
   double   d_val  = (last_closed < ArraySize(BufDelta)) ? BufDelta[last_closed] : 0.0;
   double   pf_net = (g_st_net_loss_r > 0.0) ? (g_st_net_win_r / g_st_net_loss_r) : (g_st_net_win_r > 0.0 ? 9.99 : 0.0);
   double   wr     = (g_st_n > 0) ? (100.0 * g_st_win / g_st_n) : 0.0;

   string json = "{\n";
   json += "  \"schema_version\": \"1.2.0\",\n";
   json += StringFormat("  \"event\": \"%s\",\n", JsonEscape(event_type));
   json += "  \"engine\": \"QuantumSMC_Gold_AI_v13_36_Internal\",\n";
   json += StringFormat("  \"symbol\": \"%s\",\n", JsonEscape(_Symbol));
   json += StringFormat("  \"period\": \"%s\",\n", JsonEscape(EnumToString(Period())));
   json += StringFormat("  \"time_server\": \"%s\",\n", TimeToString(cur_t, TIME_DATE | TIME_MINUTES | TIME_SECONDS));
   json += StringFormat("  \"time_utc\": \"%s\",\n", TimeToString(utc_t, TIME_DATE | TIME_MINUTES | TIME_SECONDS));
   json += StringFormat("  \"trend\": %d,\n", g_trend);
   json += StringFormat("  \"htf_bias\": %d,\n", g_htf_bias);
   json += StringFormat("  \"estimated_poc\": %s,\n", JsonPrice(g_poc));
   json += StringFormat("  \"delta_proxy\": %.2f,\n", d_val);
   json += StringFormat("  \"delta_source\": \"%s\",\n",
                        (last_closed < ArraySize(g_flow) && g_flow[last_closed].from_ticks) ? "tick_rule_proxy" : "candle_shape_proxy");
   json += "  \"ai_mode\": \"internal_rules\",\n";
   json += "  \"execution_enabled\": false,\n";
   json += StringFormat("  \"atr\": %.2f,\n", g_atr);
   json += StringFormat("  \"adx\": %.2f,\n", g_adx);
   json += "  \"active_trade\": {\n";
   json += StringFormat("    \"signal_id\": \"%s\",\n", JsonEscape(g_active.signal_id));
   json += StringFormat("    \"active\": %s,\n", g_active.active ? "true" : "false");
   json += StringFormat("    \"direction\": \"%s\",\n", g_active.is_buy ? "BUY" : "SELL");
   json += StringFormat("    \"state\": \"%s\",\n", JsonEscape(StateName(g_active.state)));
   json += StringFormat("    \"grade\": \"%s\",\n", JsonEscape(g_active.grade));
   json += StringFormat("    \"score\": %d,\n", g_active.score);
   json += StringFormat("    \"entry\": %s,\n", JsonPrice(g_active.entry));
   json += StringFormat("    \"sl\": %s,\n", JsonPrice(g_active.sl));
   json += StringFormat("    \"tp1\": %s,\n", JsonPrice(g_active.tp1));
   json += StringFormat("    \"tp2\": %s,\n", JsonPrice(g_active.tp2));
   json += StringFormat("    \"lots\": %.2f,\n", g_active.lots);
   json += StringFormat("    \"risk_account_currency\": %.2f,\n", g_active.risk_usd);
   json += StringFormat("    \"account_currency\": \"%s\",\n", JsonEscape(AccountInfoString(ACCOUNT_CURRENCY)));
   json += StringFormat("    \"risk_pct\": %.2f,\n", g_active.risk_pct);
   json += StringFormat("    \"risk_price\": %.2f,\n", g_tr_risk);
   json += StringFormat("    \"obstacle_score\": %.2f\n", g_tr_cost);
   json += "  },\n";
   json += "  \"performance\": {\n";
   json += StringFormat("    \"trades\": %d,\n", g_st_n);
   json += StringFormat("    \"wins\": %d,\n", g_st_win);
   json += StringFormat("    \"losses\": %d,\n", g_st_loss);
   json += StringFormat("    \"win_rate_pct\": %.2f,\n", wr);
   json += StringFormat("    \"profit_factor_net\": %.2f,\n", pf_net);
   json += StringFormat("    \"gross_r\": %.2f,\n", g_st_gross_r);
   json += StringFormat("    \"net_r\": %.2f,\n", g_st_sum_r);
   json += StringFormat("    \"max_dd_r\": %.2f,\n", g_st_max_dd_r);
   json += StringFormat("    \"m1_resolved\": %d,\n", g_st_m1_resolved);
   json += StringFormat("    \"ambiguous\": %d\n", g_st_ambig);
   json += "  },\n";
   json += "  \"market_intelligence\": {\n";
   json += StringFormat("    \"mtf_consensus\": \"%s\",\n", JsonEscape(g_mtf_consensus));
   json += StringFormat("    \"mtf_vote\": %d,\n", g_mtf_vote);
   json += StringFormat("    \"mtf_agreement_pct\": %d,\n", g_mtf_agreement);
   json += StringFormat("    \"mtf_summary_1\": \"%s\",\n", JsonEscape(g_mtf_row1));
   json += StringFormat("    \"mtf_summary_2\": \"%s\",\n", JsonEscape(g_mtf_row2));
   json += "    \"mtf_frames\": {\n";
   for(int m = 0; m < MARKET_MTF_COUNT; m++)
   {
      json += StringFormat("      \"%s\": {\"ready\": %s, \"bias\": %d, \"ema_bias\": %d, \"structure\": \"%s\", \"swing_high\": %s, \"swing_low\": %s}%s\n",
                           MarketTFName(m), g_mtf[m].ready ? "true" : "false",
                           g_mtf[m].bias, g_mtf[m].ema_bias, JsonEscape(g_mtf[m].structure),
                           JsonPrice(g_mtf[m].last_swing_high), JsonPrice(g_mtf[m].last_swing_low),
                           (m < MARKET_MTF_COUNT - 1) ? "," : "");
   }
   json += "    },\n";
   json += StringFormat("    \"m5_candle\": \"%s\",\n", JsonEscape(g_battle_label));
   json += StringFormat("    \"m5_sequence\": \"%s\",\n", JsonEscape(g_battle_sequence));
   json += StringFormat("    \"m5_body_ratio\": %.4f,\n", g_battle_body_ratio);
   json += StringFormat("    \"m5_upper_wick_ratio\": %.4f,\n", g_battle_upper_wick);
   json += StringFormat("    \"m5_lower_wick_ratio\": %.4f,\n", g_battle_lower_wick);
   json += StringFormat("    \"m5_close_location\": %.4f,\n", g_battle_close_location);
   json += StringFormat("    \"m5_relative_tick_volume\": %.3f,\n", g_battle_relative_volume);
   json += StringFormat("    \"m5_closed_bar_time\": \"%s\",\n",
                        (g_battle_time > 0 ? TimeToString(g_battle_time, TIME_DATE | TIME_MINUTES) : "N/A"));
   json += StringFormat("    \"m5_delta_proxy\": %.2f,\n", g_battle_delta_proxy);
   json += "    \"flow_measure\": \"tick_volume_proxy_not_bid_ask_delta\",\n";
   json += StringFormat("    \"story\": \"%s\",\n", JsonEscape(g_battle_story));
   json += StringFormat("    \"next_watch\": \"%s\"\n", JsonEscape(g_battle_next));
   json += "  },\n";
   json += "  \"sne\": {\n";
   json += StringFormat("    \"verdict\": \"%s\",\n", JsonEscape(g_sne.verdict));
   json += StringFormat("    \"phase\": \"%s\",\n", JsonEscape(g_sne.phase));
   json += StringFormat("    \"climax\": \"%s\",\n", JsonEscape(g_sne.climax));
   json += StringFormat("    \"structure\": \"%s\",\n", JsonEscape(g_sne.structure_trend));
   json += StringFormat("    \"momentum\": \"%s\",\n", JsonEscape(g_sne.momentum_fading));
   json += StringFormat("    \"adx_strength\": \"%s\",\n", JsonEscape(g_sne.adx_strength));
   json += StringFormat("    \"reversal_window\": %s\n", g_sne.reversal_window_open ? "true" : "false");
   json += "  }\n";
   json += "}\n";

   string file_tag = _Symbol + "_" + EnumToString((ENUM_TIMEFRAMES)_Period);
   StringReplace(file_tag, "/", "_");
   string telemetry_name = "QuantumSMC_Telemetry_" + file_tag + ".json";
   string events_name = "QuantumSMC_Events_" + file_tag + ".jsonl";
   int h = FileOpen(telemetry_name, FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
   if(h != INVALID_HANDLE)
   {
      FileWriteString(h, json);
      FileClose(h);
   }

   if(event_type != "MANUAL_SNAPSHOT")
   {
      int hl = FileOpen(events_name, FILE_READ | FILE_WRITE | FILE_TXT | FILE_ANSI | FILE_COMMON);
      if(hl != INVALID_HANDLE)
      {
         FileSeek(hl, 0, SEEK_END);
         string compact = json;
         StringReplace(compact, "\n", " ");
         FileWriteString(hl, compact + "\n");
         FileClose(hl);
      }
   }
}

void QSMC_OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_KEYDOWN)
   {
      string key_pressed = CharToString((uchar)lparam);
      if(StringCompare(key_pressed, InpAIPayloadKey, false) == 0)
      {
         ExportAIPayload("MANUAL_SNAPSHOT");
         ExportPerformanceAndCalibrationReports(true);
         Print("[QSMC Internal Telemetry] Manual snapshot exported (Hotkey: ", InpAIPayloadKey, ").");
      }
   }
}

//==================== LIFECYCLE ====================
int QSMC_InitEngine()
{
   if(InpMTFStructureLookback < 80 || InpMTFSwingStrength < 1 ||
      InpBattleVolumeLookback < 5 || InpBattleImpulseBodyRatio <= 0.0 ||
      InpBattleImpulseBodyRatio > 1.0 || InpBattleRejectionWick < 0.0 ||
      InpBattleRejectionWick > 1.0 || InpBattleHighVolMultiple <= 0.0 ||
      InpEMAFast <= 0 || InpEMASlow <= 0 || InpATRPeriod <= 0 || InpADXPeriod <= 0 ||
      InpProfileStep < 0.0 || InpMinRiskATR <= 0.0 || InpMaxRiskATR <= InpMinRiskATR ||
      InpMaxSpreadATR <= 0.0 || InpMaxSpreadPoints <= 0.0 || InpAtrFallbackPoints < 0.0 ||
      InpMinRR1 <= 0.0 || InpRR2 <= InpMinRR1 || InpRiskPercent <= 0.0 ||
      InpFixedRiskAccountCurrency <= 0.0 || InpFixedLots <= 0.0 ||
      InpCommissionAccountCurrencyPerLot < 0.0 || InpSlippagePoints < 0.0)
   {
      Print("[QSMC INIT] ERROR: Invalid input parameters passed.");
      return INIT_PARAMETERS_INCORRECT;
   }

   // (ربط المخازن وخصائص الرسوم يتم في ملف المؤشر)

   hEmaFast = iMA(_Symbol, _Period, InpEMAFast, 0, MODE_EMA, PRICE_CLOSE);
   hEmaSlow = iMA(_Symbol, _Period, InpEMASlow, 0, MODE_EMA, PRICE_CLOSE);
   hATR     = iATR(_Symbol, _Period, InpATRPeriod);
   hADX     = iADX(_Symbol, _Period, InpADXPeriod);

   if(hEmaFast == INVALID_HANDLE || hEmaSlow == INVALID_HANDLE ||
      hATR == INVALID_HANDLE || hADX == INVALID_HANDLE)
   {
      Print("[QSMC INIT] ERROR: Failed creating primary indicator handles.");
      return INIT_FAILED;
   }

   if(InpEnableSmartAnalyst)
   {
      hMACD_SNE   = iMACD(_Symbol, _Period, InpMomentumWindow, InpMomentumWindow * 2, 9, PRICE_CLOSE);
      hADX_W1_SNE = iADX(_Symbol, PERIOD_W1, InpADXPeriod);
      hADX_D1_SNE = iADX(_Symbol, PERIOD_D1, InpADXPeriod);
      hADX_H4_SNE = iADX(_Symbol, PERIOD_H4, InpADXPeriod);
   }

   for(int m = 0; m < MARKET_MTF_COUNT; m++)
   {
      hMTFEma8[m]  = INVALID_HANDLE;
      hMTFEma21[m] = INVALID_HANDLE;
   }
   if(InpEnableBattleNarrative)
   {
      for(int m = 0; m < MARKET_MTF_COUNT; m++)
      {
         ENUM_TIMEFRAMES mtf_tf = MarketTF(m);
         hMTFEma8[m]  = iMA(_Symbol, mtf_tf, 8,  0, MODE_EMA, PRICE_CLOSE);
         hMTFEma21[m] = iMA(_Symbol, mtf_tf, 21, 0, MODE_EMA, PRICE_CLOSE);
      }
   }

   g_tester = (MQLInfoInteger(MQL_TESTER) != 0);
   ParseDeadWindows();
   int k1a = ParseHHMM(InpKZ1From), k1b = ParseHHMM(InpKZ1To);
   int k2a = ParseHHMM(InpKZ2From), k2b = ParseHHMM(InpKZ2To);
   if(k1a >= 0 && k1b > k1a) { g_kz1_a = k1a; g_kz1_b = k1b; }
   if(k2a >= 0 && k2b > k2a) { g_kz2_a = k2a; g_kz2_b = k2b; }
   UpdateGMTOffset();
   LoadNews();

   m_zones.FreeMode(true);
   m_structs.FreeMode(true);
   m_liq.FreeMode(true);
   ResetEngineState();

   return(INIT_SUCCEEDED);
}

int QSMC_Calculate(const int rates_total,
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
   ArraySetAsSeries(time, false);
   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);
   ArraySetAsSeries(tick_volume, false);
   ArraySetAsSeries(volume, false);
   ArraySetAsSeries(spread, false);

   if(rates_total < 100) return(0);

   if(!g_tester && (g_news_loaded == 0 || TimeCurrent() - g_news_loaded > 6 * 3600) &&
      TimeLocal() - g_news_last_try >= 300)
   {
      UpdateGMTOffset();
      LoadNews();
   }

   if(BarsCalculated(hEmaFast) < rates_total || BarsCalculated(hEmaSlow) < rates_total ||
      BarsCalculated(hATR) < rates_total || BarsCalculated(hADX) < rates_total)
      return(prev_calculated);

   // v13.33: stored bar indexes become stale if the first bar changes
   bool shifted = (prev_calculated > 0 && g_last_proc_time > 0 && time[0] != g_first_bar_time);
   datetime prev_proc_time = g_last_proc_time;
   bool full_recalc = (prev_calculated == 0 || g_last_proc_time == 0 || shifted);
   bool new_closed_bar = full_recalc || (time[rates_total - 2] != g_last_proc_time);

   if(full_recalc) ResetEngineState();
   gN = rates_total;
   EnsureCalcBuffers(gN);        // v13.37: يعمل في المؤشر والـ EA

   if(new_closed_bar)
   {
      if(ArrayResize(gO, gN) != gN || ArrayResize(gH, gN) != gN ||
         ArrayResize(gL, gN) != gN || ArrayResize(gC, gN) != gN ||
         ArrayResize(gV, gN) != gN || ArrayResize(gT, gN) != gN ||
         ArrayResize(gS, gN) != gN)
         return(0);

      ArrayCopy(gO, open);  ArrayCopy(gH, high);
      ArrayCopy(gL, low);   ArrayCopy(gC, close);
      ArrayCopy(gT, time);  ArrayCopy(gV, tick_volume);
      ArrayCopy(gS, spread);

      ArraySetAsSeries(gO, false); ArraySetAsSeries(gH, false);
      ArraySetAsSeries(gL, false); ArraySetAsSeries(gC, false);
      ArraySetAsSeries(gT, false); ArraySetAsSeries(gV, false);
      ArraySetAsSeries(gS, false);

      if(CopyBuffer(hEmaFast, 0, 0, gN, BufEmaFast) != gN ||
         CopyBuffer(hEmaSlow, 0, 0, gN, BufEmaSlow) != gN ||
         CopyBuffer(hATR,     0, 0, gN, BufATR)     != gN ||
         CopyBuffer(hADX,     0, 0, gN, BufADX)     != gN)
         return(0);

      int v_start = 0;
      if(!full_recalc)
      {
         v_start = MathMax(0, prev_calculated - 2);
         while(v_start > 0 && DayKey(gT[v_start - 1]) == DayKey(gT[v_start])) v_start--;
      }
      double cum_pv = 0.0, cum_v = 0.0;
      long cur_day = -1;
      for(int i = v_start; i < gN; i++)
      {
         long d = DayKey(gT[i]);
         if(d != cur_day) { cur_day = d; cum_pv = 0.0; cum_v = 0.0; }
         double typ = (gH[i] + gL[i] + gC[i]) / 3.0;
         double v   = (double)gV[i];
         cum_pv += typ * v;
         cum_v  += v;
         BufVWAP[i] = (cum_v > 0.0) ? (cum_pv / cum_v) : typ;
         if(i == gN - 2)
         {
            g_live_vwap_pv  = cum_pv;
            g_live_vwap_v   = cum_v;
            g_live_vwap_day = cur_day;
         }
      }

      int start_idx;
      if(full_recalc)
      {
         start_idx = MathMax(1, gN - MathMax(300, InpMaxHistoryBars));
         for(int i = 0; i < start_idx; i++)
         {
            BufPOC[i] = EMPTY_VALUE; BufDelta[i] = 0.0; BufCVD[i] = 0.0;
            BufSig[i] = EMPTY_VALUE; BufEntry[i] = EMPTY_VALUE;
            BufSL[i]  = EMPTY_VALUE; BufTP1[i]   = EMPTY_VALUE;
         }
      }
      else
      {
         start_idx = MathMax(1, prev_calculated - 3);
         while(start_idx < gN - 1 && gT[start_idx] <= g_last_proc_time) start_idx++;
      }

      // v13.36: تسلسل CVD يبدأ من هنا فقط (كان يبدأ من صفر في منتصف التاريخ)
      if(full_recalc || g_cvd_from < 2) g_cvd_from = start_idx;

      // v13.36: تدفق التكات يُبنى مرة واحدة للمدى (بدل نداء لكل شمعة)،
      // ومقسَّم إلى كتل لتقييد استهلاك الذاكرة.
      int tick_from = (int)MathMax(start_idx, gN - (int)MathMax(1, InpTickHistoryBars));
      if(tick_from <= gN - 2)
      {
         int flow_chunk = 100;
         for(int c0 = tick_from; c0 <= gN - 2; c0 += flow_chunk)
         {
            int c1 = (int)MathMin(c0 + flow_chunk - 1, gN - 2);
            QF_BuildTickFlowRange(_Symbol, c0, c1);
         }
      }

      for(int i = start_idx; i < gN - 1; i++)
      {
         // after a shift rebuild, keep alerts/export for the newly closed bar
         bool live = !full_recalc || (shifted && i == gN - 2 && gT[i] > prev_proc_time);
         ProcessBar(i, live);
         g_atr = AtrAt(i);
         g_adx = AdxAt(i);
         UpdateRegime(i);            // v13.37
         g_dead_time = IsDeadTime(gT[i], g_dead_why);
         g_dead_vol  = IsDeadVol(i);
         if(!g_dead_time && g_dead_vol)
            g_dead_why = "LOW VOLATILITY / DEAD RANGE";
         ComputeHTF(i);
         ComputeRange(i);
         ComputeBias(i);
         RefreshKeyLevels(i);
         ScoreAndRank(gC[i], i);
         if(i == gN - 2)
         {
            SmartEngineUpdate(i);
            UpdateMarketIntelligence();
         }
         TryCreateSetup(i, live);
         UpdateActiveSetup(i, live);
      }

      g_last_proc_time = gT[gN - 2];
      g_first_bar_time = gT[0];
      BufPOC[gN - 1]   = BufPOC[gN - 2];
      BufDelta[gN - 1] = 0.0;
      BufCVD[gN - 1]   = BufCVD[gN - 2];
      BufSig[gN - 1]   = EMPTY_VALUE;
      BufEntry[gN - 1] = EMPTY_VALUE;
      BufSL[gN - 1]    = EMPTY_VALUE;
      BufTP1[gN - 1]   = EMPTY_VALUE;

      ComputeADR();
      DrawZones();
      DrawSetup();
      ExportPerformanceAndCalibrationReports();
   }
   else
   {
      double tmp1[1], tmp2[1];
      if(CopyBuffer(hEmaFast, 0, 0, 1, tmp1) == 1) BufEmaFast[gN - 1] = tmp1[0];
      if(CopyBuffer(hEmaSlow, 0, 0, 1, tmp2) == 1) BufEmaSlow[gN - 1] = tmp2[0];
      BufPOC[gN - 1] = BufPOC[gN - 2];
      long live_day = DayKey(time[rates_total - 1]);
      double typ = (high[rates_total - 1] + low[rates_total - 1] + close[rates_total - 1]) / 3.0;
      double v   = (double)tick_volume[rates_total - 1];
      if(g_live_vwap_day == live_day)
      {
         double tot_v = g_live_vwap_v + v;
         BufVWAP[gN - 1] = (tot_v > 0.0) ? ((g_live_vwap_pv + typ * v) / tot_v) : typ;
      }
      else
      {
         BufVWAP[gN - 1] = typ;
      }
      if(InpEnableSmartAnalyst && g_sne.is_ready && StringFind(g_sne.mtf_str, "N/A") >= 0)
         SNE_MTF(gN - 2);
   }

   datetime latest_closed_m5 = iTime(_Symbol, PERIOD_M5, 1);
   if(InpEnableSmartAnalyst && InpEnableBattleNarrative &&
      latest_closed_m5 > 0 &&
      latest_closed_m5 != g_battle_time &&
      latest_closed_m5 != g_last_m5_attempt)
   {
      g_last_m5_attempt = latest_closed_m5;
      UpdateMarketIntelligence();
   }

   g_atr = AtrAt(gN - 2);
   g_adx = AdxAt(gN - 2);

   DrawMainDash();
   int next_y = InpPanelY + (InpShowMainDash ? (g_dash_main_h + 6) : 0);
   int mini_h = 0;
   DrawMiniDash(next_y, mini_h);
   next_y += (InpShowMiniDash ? (mini_h + 6) : 0);
   if(InpEnableSmartAnalyst) DrawSmartPanel(next_y);

   return(rates_total);
}

void QSMC_Release(const int reason)
{
   ExportPerformanceAndCalibrationReports(true);

   if(hEmaFast != INVALID_HANDLE)    IndicatorRelease(hEmaFast);
   if(hEmaSlow != INVALID_HANDLE)    IndicatorRelease(hEmaSlow);
   if(hATR != INVALID_HANDLE)        IndicatorRelease(hATR);
   if(hADX != INVALID_HANDLE)        IndicatorRelease(hADX);
   if(hMACD_SNE != INVALID_HANDLE)   IndicatorRelease(hMACD_SNE);
   if(hADX_W1_SNE != INVALID_HANDLE) IndicatorRelease(hADX_W1_SNE);
   if(hADX_D1_SNE != INVALID_HANDLE) IndicatorRelease(hADX_D1_SNE);
   if(hADX_H4_SNE != INVALID_HANDLE) IndicatorRelease(hADX_H4_SNE);
   for(int m = 0; m < MARKET_MTF_COUNT; m++)
   {
      if(hMTFEma8[m]  != INVALID_HANDLE) IndicatorRelease(hMTFEma8[m]);
      if(hMTFEma21[m] != INVALID_HANDLE) IndicatorRelease(hMTFEma21[m]);
   }

   ObjectsDeleteAll(0, DYN);
   ObjectsDeleteAll(0, "QSMC13P_SMART");
   m_zones.Clear();
   m_structs.Clear();
   m_liq.Clear();
   ChartRedraw(0);
}
//+------------------------------------------------------------------+


#endif // QSMC_CORE_MQH
