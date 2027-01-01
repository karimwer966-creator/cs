# مراجعة هندسية + تداولية — `cs.mq5` (QuantumSMC Gold AI v13.35)

| البند | القيمة |
|---|---|
| الملف | `cs.mq5` — 4,024 سطر / 150 KB / ملف واحد (Monolith) |
| النوع | **مؤشر** (`#property indicator_chart_window`) وليس EA |
| المخزنات | 12 buffer (4 plots مرئية + 8 حسابات) |
| الفرع | `arena/8cdee00f-cs` (الأساس `38a592f`) |
| تاريخ المراجعة | 2027-01-01 |
| المراجع | مراجعة كود MQL5 + مراجعة منطق SMC/Execution |

---

> **حالة التنفيذ:**
> - **v13.36 — المرحلة 1 كاملة** (17 تغييراً في `CHANGELOG_v13.36_AR.md`): محاسبة R، مقياس Score غير مشبع،
>   تدفق التكات على تمريرة واحدة، CVD، POC، دعم الأدوات، فلاتر الوقت، قِمع القرار، خنق التقارير.
> - **v13.37 — المرحلتان 2 و3** (في `CHANGELOG_v13.37_AR.md`): أهداف من السيولة بدل R أعمى، فلتر حالة سوق،
>   تعريف اتجاه واحد وبوّابة AND، EMA للـ MTF من هوستات `iMA`، قاطع خسارة يومي/تسلسلي، فحص `OrderCalcMargin`،
>   تقسيم الملف إلى `QSMC_Core.mqh` + مؤشر + EA، وأداتا تحقق (`tools/`).
> - **ما تبقّى فعلًا:** الترجمة في MetaEditor + الاختبار الاستراتيجي + المعايرة من سجل CSV حقيقي.
>   البنود 🔴 و🟠 أدناه تُقرأ الآن كسجل تاريخي للأسباب، لا كقائمة مهام.

---

## 0) الحكم السريع

| المحور | التقييم | ملاحظة مختصرة |
|---|---|---|
| بنية الكود وتنظيمه | 7/10 | مقسّم بمُعلّقات واضحة، أسماء مفهومة، لكنه ملف واحد 4000 سطر بلا أي طبقات أو اختبارات |
| صحة الرياضيات في محرك المناطق | 7.5/10 | منطق OB/FVG/Breaker/Tests ناضج فعلاً وأفضل من 90% مما يُنشر |
| صحة الإحصاء والمحاسبة | 4/10 | **انزلاق الدخول يُخصم مرتين** على صفقات الهدف + R مبني على ثوابت لا أسعار |
| إدارة المخاطر (Sizing) | 8.5/10 | fail-closed، تقريب للأسفل، يرفض حجم أدنى مخالف — عمل ممتاز |
| Order Flow | 3/10 | بروكسي تيك (منتصف السعر) وليس تدفق أوامر؛ الادعاء أكبر من الواقع |
| التقييم/الدرجات (Score) | 3.5/10 | المقياس **مشبع** (يمسك 100 بسهولة)، والدرجات غير معايرة، و"محسّن الأهداف" شبه ثابت |
| قابلية التحقق (Validation) | 2.5/10 | كل الإحصاء **in-sample** ونافذة عمرها = عمر الشارت، وتصفير عند إعادة التحميل |
| الأداء التشغيلي | 3.5/10 | حتى 1500 نداء `CopyTicksRange` عند أول تحميل + كتابة ملفين في كل شمعة |
| دعم الأدوات المتعددة | 3/10 | مستويات نفسية 10/50، خط بروفايل 0.25، سقف سبريد 320، تنسيق `%.1f` = كلها ذهب فقط |
| تجربة المتداول (اللوحة/السرد) | 8/10 | أفضل جزء للمستخدم: نصوص واضحة، MTF بصرية، شفافية عند كون البيانات بروكسي |

**الخلاصة:** هذا **محرك مناطق وبنية سوق جيد جداً** (Zone/Structure/Liquidity) مغلّف بـ **طبقة "ذكاء" تجميلية** (Order Flow, RR optimizer, Score) لا تحمل ميزة إحصائية مُثبتة، مع **أخطاء محاسبة تُفسد الإحصاء** الذي تبني عليه الثقة. لا يُستخدم على حساب حقيقي قبل إصلاح المرحلة 1 + تحقق خارج العينة.

---

## 1) ما هو النظام فعلياً (خريطة التدفق)

```
OnCalculate (كل شمعة مغلقة فقط)
  └─ ResetEngineState عند full_recalc / انزلاق التاريخ
  └─ for i = start_idx .. gN-2:
       ProcessBar(i)
         ├─ CalcDelta(i)            → تدفق تيك-بروكسي + CVD
         ├─ UpdatePOC(i)            → بروفايل نشاط (tick volume) يومي
         ├─ UpdateAsiaAndJudas(i)   → نطاق آسيا + Judas Swing
         ├─ UpdateLiquidity(i)      → فركتالات السيولة + swept
         ├─ UpdateZoneBar(z,i)      → Mitigation / Tests / Breaker
         ├─ UpdateStructure(i)      → BOS / CHoCH / MSS + OnBreak
         ├─ DetectFVG(i)            → فجوات ثلاث شموع
         ├─ AbsorptionAt(i) + UpdateDivergence(i)
         └─ تنظيف المناطق الميتة
       ComputeHTF / ComputeRange / ComputeBias / RefreshKeyLevels
       ScoreAndRank(price, i)      → ScoreZone + Rank + أفضل شراء/بيع
       TryCreateSetup(i, live)     → READY → RETEST → CONFIRMED
       UpdateActiveSetup(i, live)  → محاكاة TP/SL عبر M1
  └─ DrawZones / DrawSetup / Dashboards / Reports
```

**ملاحظة مهمة:** كل القرارات تُتخذ على **إغلاق شمعة** (`gT[i]`, `DecisionTime(i)`)، وهذا يمنع look-ahead حقيقياً. هذه نظافة جيدة تُحسب لك.

**وملاحظة ثانية مهمة:** النظام **مؤشر**. اللوحة تكتب `ACT: BUY 0.100L` وهذا **محاكاة**، وملف JSON يقول `"execution_enabled": false` بصدق. لكن المتداول يرى "BUY 0.100L" ويظن أن هناك تنفيذاً. لازم وسم واضح: `SIM`.

---

## 2) نقاط القوة الحقيقية (لا تُهدَم في أي إعادة كتابة)

1. **محرك المناطق ناضج:** `UpdateZoneBar` (1371) يميّز mitigation بالإغلاق عن الفتيل، ويعدّ **الزيارات المنفصلة** لا اللمسات المتتالية (`has_left && inside && !inside_prev`) — بتفصيل نادر.
2. **Breaker/Role-Reversal بمنطق صحيح** (1371–1420): يحتاج شمعة معاكسة بجسم ≥ `ImpulseBodyATR` ونسبة جسم/مدى ≥ 0.65.
3. **إدارة مخاطر fail-closed بامتياز** (`ComputePositionSizing` 900): يستخدم `TICK_VALUE_LOSS`، يقرّب **للأسفل**، ويرفض تماماً إذا كان أقل حجم أكبر من المخاطرة المستهدفة. هذا سلوك مؤسسي حقيقي.
4. **مرشّح العوائق (Obstacle Friction)** 1898: فكرة ممتازة — يمنع الدخول نحو هدف يمرّ عبر POC/آسيا/مناطق مضادة مضادة للاتجاه. قليل من يفعلها.
5. **عدم إساءة استخدام مؤشرات الفوليوم:** `volume/tick_volume` لم يُستخدم كأنه حجم حقيقي، بل POC "تقديري" وموسوم كذلك.
6. **الشفافية:** `QF_SameSource` (86) تمنع مقارنة CVD من مصدرين مختلفين، و`delta_source` مكتوب في JSON، و`"flow_measure": "tick_volume_proxy_not_bid_ask_delta"` — صدق نادر.
7. **المحاكاة بالدقيقة (M1)** 3135: يحلّ الغموض داخل الشمعة، وعند التعارض **يسجّل خسارة** (Conservative) ويزيد عدّاد `g_st_ambig`. هذا أفضل من 99% من "الباك-تست" المنشور.
8. **عزل الصفقات:** `IsUsed(zone_id)` + صفقة واحدة نشطة = منع overtrading و نافذة صادقة للقياس.

---

## 3) العيوب — مرتّبة بالخطورة

### 🔴 حرجة (تُفسد الإحصاء أو تُعطي قراراً خاطئاً)

#### C1 — انزلاق الدخول يُخصم **مرتين** على صفقات الهدف (سطر 2783 + 3005–3008)
```mql5
// 2816
double risk  = MathAbs(entry - sl);          // R بدون انزلاق
// 2759
double entry_eff = buy ? (entry + slip_price) : (entry - slip_price);   // السعر يحتوي الانزلاق
// 2783
g_active.cost_entry_r = slip_price / risk;   // ثم يُخصم مرة أخرى كتكلفة R
// 3007
if(outcome != SETUP_INVALID) total_cost_r += g_active.cost_entry_r;
```
- **الخسارة:** `gross_r` ثابت `-1.0` (سطر 3113) ثم يُضاف `slip_r` → النتيجة صحيحة اتفاقاً.
- **الربح:** `gross_r = rr2` (3.5) لكن التنفيذ الفعلي يعطي `rr2 - slip_r`، ثم يُخصم `slip_r` مرة أخرى → **`rr2 - 2·slip_r`**.
- **الأثر العددي (XAUUSD):** `InpSlippagePoints=15` × 0.01 = 0.15$. مخاطرة 1.0 ATR ≈ 1.2–2.0$ → `slip_r ≈ 0.08–0.12R`. أي **خصم مضاعف ≈ 0.1R لكل صفقة رابحة**. مع 20% صفقات كاملة الهدف يعني ~0.02R على التوقع الكلي — صغير رقمياً لكنه **يجعل أرقام "Net R / PF / Expectancy" في لوحة PERF غير صحيحة**، وهي نفس الأرقام التي تبني عليها قرار الثقة. لذلك حرجة كعلم، لا كحجم.
- **إصلاح:** وحّد مصدر الحقيقة: R يجب أن يُقاس من **سعر التنفيذ الفعلي**، ويُحذف `cost_entry_r` نهائياً (باتش P1).

#### C2 — كل الـ R مبني على **ثوابت** لا على الأسعار (3113, 3167, 3169, 3201)
```mql5
FinalizeClosedTrade(i, SETUP_LOSS, -1.0, stop_slip_r, ...);            // خسارة = -1 دائماً
double gross_r = g_active.tp1_hit ? (0.5*g_tr_rr1 + 0.5*g_tr_rr2) : g_tr_rr2;  // ربح = أرقام الطلب
```
إذا تغيّر الانزلاق أو تم تعديل SL إلى BE أو حصل gap، تبقى الأرقام "نظرية". **الخطر:** أي تعديل مستقبلي في إدارة الصفقة (trailing مثلاً) لن يظهر في الإحصاء إطلاقاً.
- **إصلاح:** احسب `gross_r` من الأسعار الفعلية والمخاطرة الفعلية (`risk_eff`) دائماً.

#### C3 — مقياس الـ Score **مشبع** والدرجات غير معايرة (1826 + 771)
```mql5
z.score = (int)MathMax(0, MathMin(100, MathRound(s * 100.0 / 160.0)));
```
اختبرت المقياس رقمياً على كل التوليفات الواقعية:

| الحالة | مجموع الأوزان الخام | ما تعرضه اللوحة |
|---|---|---|
| OB عادي (BOS + خصم + HTF + جديد + KZ) | 62 | **39** |
| OB بـ MSS + Sweep + Discount + OTE + POC + HTF | 104 | **65** |
| OB بـ MSS+Sweep+Absorption+Div+Judas+HTF+OTE | 165 | **100 (مشبع)** |
| Breaker مثالي | 187 | **100 (مشبع)** |

المشاكل الثلاث:
1. المقام `160` **ليس مجموع الأوزان** (المجموع النظري 189) → التشبع عند ~85% من الحقيقة، وأي منطقة "جيدة" تظهر 100.
2. `GradeOf`: `S+ ≥ 88` = خام 141، `A+ ≥ 78` = خام 125. أي أن **كل الدرجات تتكدّس في A/B**، والفرق بين 100 و100 = صفر معلومة.
3. الأوزان **مضافة** لأحداث **مترابطة** (Sweep + MSS + Breaker + Judas غالباً نفس الحدث) → **عدّ مزدوج للدليل** يرفع الثقة بلا مبرر.
- **إصلاح:** مقياس غير مشبع (لوجستي/أُسّي) + إعادة معايرة الحدود، ثم **وزن العوامل من ملف المعايرة الذي يصدّره النظام أصلاً** (باتش P2).

#### C4 — "محسّن الأهداف" وهمي (1949)
`OptimizeTargetsHeuristic` يزن `EV` على احتمال مُختلق:
```mql5
double p_base = 0.35 + 0.45 * (score/100);      // منطقة 60 → احتمال 62% لـ 2R!
double p_tp1  = p_base * MathExp(-0.18 * r1 * risk_atr_ratio);
```
شغّلت الدالة على كل الفضاء (Score 40–100 × risk 0.45–3.2 ATR):

> **النتيجة: 6 مخرجات فقط** → `(2.00, 2.98)` في 80%+ من الحالات، وأحياناً `(2.1–2.6, 2.98–4.55)`.

أي أن الميزة التي تسمّيها "AI Target Optimization" تُخرج **RR ثابتاً تقريباً**، وتضيف معامِلاً غير معاير لا يعرف التكاليف (لا commission ولا slippage داخل EV). احتمال 62% لـ 2R على ذهب M5 مبالغة صريحة.
- **إصلاح:** احذفها أو استبدلها بـ **هدف مبني على السيولة التالية** (مستويات `g_key`, `m_liq`, `m_zones` المعاكسة) — البنية موجودة أصلاً في `LiquidityObstacleScore`، فقط استخدمها لتحديد TP لا للحجب فقط.

#### C5 — الأداء: حتى 1500 قراءة تكات + كتابة ملفين في **كل شمعة**
```mql5
// 1131 داخل CalcDelta (تُنادى لكل شمعة)
bool ok = InpUseTickDelta && i >= gN - InpTickHistoryBars &&
          QF_BuildTickFlow(_Symbol, gT[i], PeriodSeconds(), InpMinTicksPerBar, f);
```
- `InpTickHistoryBars = 1500` → عند أول تحميل / تغيير فريم / تغيير سجل: **1500 استدعاء `CopyTicksRange`** كل واحد ينسخ عشرات آلاف التكات في ساعات الذروة. هذا تجميد محتمل للشارت (وفي التستر أبطأ بكثير)، ثم يتكرر كلما تغيّر أول شمعة.
- `ExportPerformanceAndCalibrationReports()` يُنادى على **كل شمعة مغلقة** (3957) ويكتب ملفين (`FileOpen/FILE_COMMON`) — مع 5 شارتات مفتوحة = 10 كتابات/شمعة.
- **إصلاح:** بناء التدفق في **مرور واحد** على كل التكات (باتش P5) + خنق التصدير (باتش P7).

#### C6 — "Multi-Asset" في العنوان، لكن كل الأرقام ذهب
| السطر | الثابت | الأثر على EURUSD / USDJPY |
|---|---|---|
| 203–204 | `InpGoldPsychStep=10`, `InpGoldMajorStep=50` | مستويات "نفسية" 10 و50 = 1000 و5000 نقطة → لا معنى |
| 255 | `InpProfileStep=0.25` | 0.25 على زوج سعره 1.08 = **ربع السعر**! POC يصبح رقم واحد |
| 2915 | `spread_pts > 320` | على ذهب = 3.2$ (سبريد كارثي مقبول)، على EURUSD = 32 بيب (يمرّر أي سبريد) |
| 2548, 2568, 3262 | `StringFormat("%.1f", price)` | EURUSD 1.0845 → يُعرض `1.1-1.1` (بلا معنى) |
- **إصلاح:** اشتقاق تلقائي من `_Digits / _Point / g_adr`، وتنسيق عبر `DoubleToString(price,_Digits)` (باتش P6).

#### C7 — فلاتر "الأوقات الميتة" الافتراضية **تقتل أفضل أوقات التداول**
```mql5
// 263
input string InpDeadWindowsGMT = "21:30-00:30,11:30-12:45";   // 11:30-12:45 GMT = تداخل لندن/نيويورك!
// 969–977
bool IsHolidaySeason(const datetime t) { if(dt.mon==12 && dt.day>=22) return true; if(dt.mon==1 && dt.day<=3) return true; }
```
- **22 ديسمبر – 3 يناير** ليست عطلة: هي من **أفضل** فترات السيولة في الذهب (نهاية السنة/بداية يناير). هذا الفلتر **مفعّل افتراضياً** ويحجب 13 يوماً سنوياً.
- `11:30–12:45 GMT` هو **بالضبط** تداخل لندن–نيويورك = أعلى سيولة وتوسع في الذهب. تعليمه "ميت" يضرب صميم استراتيجية الاختراق.
- **Killzone** (1110) ثابت بدون توقيت صيفي (BST/EDT) → ينزلق ساعة في نصف السنة.
- **إصلاح:** اجعل العطلة قابلة للتحديد ومعطّلة افتراضياً، واحسب الأوقات الميتة من **إحصاء السيولة الفعلي** (مثلاً ترتيب الساعة بوسيط ATR/السبريد) لا من حدس (باتش P6).

---

### 🟠 عالية (تُنتج إشارات خاطئة أو تناقضات)

| # | المشكلة | الموقع | الأثر | الإصلاح |
|---|---|---|---|---|
| H1 | **CVD يبدأ من صفر في منتصف التاريخ**: عند `full_recalc` يبدأ الحساب من `start_idx` بينما `BufCVD[start_idx-1] = 0`، و`g_flow` أصفار → `from_ticks=false` للطرفين → `QF_SameSource` ترى "نفس المصدر" وتقارن CVD من قاعدة صفرية | 3905, 1137, 86 | **تشعبات كاذبة** في أول ~20 شمعة من كل نافذة | علم `g_cvd_from` واشترط `q > g_cvd_from+5` (P3) |
| H2 | **POC يبقى من اليوم السابق**: عند تغيير اليوم يُصفَّر `g_vp_best` لكن `g_poc` لا | 1147–1153 | تسعير المناطق/العوائق على مستوى POC أمس (حتى أول بن جديد) | `g_poc = 0.0;` + حماية `g_poc > 0` في ScoreZone |
| H3 | **بايس الـ MTF يعتمد على طول النافذة**: EMA8/21 مبدوء بسعر `rates[0].close` | 2261 | تغيير `InpMTFStructureLookback` يقلب البايس → معامل غير مستقر | استخدم `iMA` handles لكل فريم (P8) |
| H4 | **ثلاثة تعريفات متعارضة للاتجاه**: `g_trend` (كسر سوينغ LTF) + `g_htf_bias` (متوسط 5/20 على H4) + `g_mtf_consensus` (هيكل+EMA) | 1542, 1665, 2307 | اللوحة تعرض `BIAS HTF: BULL` و`MTF: BEAR` في نفس اللحظة → المتداول يجمّد | تعريف واحد مُوحّد، والباقي "تفاصيل" |
| H5 | **بوابة الاتجاه مفتوحة عملياً**: `align_trend OR align_htf OR has_mss` | 2861 | تكاد لا تحجب شيئاً (كل منطقة OB أصلها كسر = MSS/CHOCH) | صارم: **AND** مع Trend/HTF + استثناء واضح للنطاقات |
| H6 | **`AtrAt` يُخفي فشل البيانات**: `a = _Point * 80` | 758–762 | لو فشل ATR يصبح `g_atr=0.8` على ذهب (الحقيقي 1.5–2.5) → كل بوابات ATR والمخاطرة تُحسب على رقم خاطئ بصمت | أعِد 0 واجعل المتصلين يرفضون + `Block("NO ATR")` |
| H7 | **ملفات التقارير بلا اسم الرمز** | 3557–3560 | شارتان (XAUUSD/EURUSD) يكتبان نفس الملف → إحصاءات متداخلة | أضف `_Symbol_Timeframe` للاسم (P7) |
| H8 | **حالات ميتة في آلة الحالة**: `FinalizeClosedTrade` يعيد `ResetSetup` فوراً → `SETUP_WIN/LOSS/PARTIAL` لا تُلاحظ أبداً؛ والفرع في 2882 كود ميت | 3075, 2882 | كود مضلّل لمن يطوّر لاحقاً | إمّا لاحظ الحالة شمعة واحدة أو احذف الفرع |
| H9 | **لا حد خسارة يومي / لا قاطع تسلسل** | — | 1% لكل صفقة بلا سقف يومي = سحب 6–8% ممكن في جلسة | أضف `InpMaxDailyLossR`, `InpMaxConsecLoss` |
| H10 | **بدون swap ولا rollover** في التكلفة، والحد الأقصى 90 شمعة M5 (7.5 ساعة) قد تعبر الإغلاق اليومي حيث يتضخم السبريد | 3002 | تفاؤل منهجي في نتائج الصفقات التي تنتهي بالمهلة | أضف كلفة سواب/ليلة + سبريد متغير بالجلسة |

---

### 🟡 متوسطة

1. `InpSkipIfBelowMinLot` (232) **مدخل غير مستخدم** نهائياً.
2. `out_risk_pct` يُقسم على **الرصيد** حتى في وضع `RISK_PERCENT_EQUITY` (957).
3. لا تحقق من الهامش (`OrderCalcMargin`) ولا `SYMBOL_TRADE_STOPS_LEVEL` — إلزامي لو صار EA.
4. **`InpEnableDijkstraFilter` اسم مضلّل:** `LiquidityObstacleScore` مجموع أوزان خطي، ليس بحث مسار في رسم بياني. (السلوك سليم، الاسم دعائي.)
5. إعادة رسم **كل** كائنات `QSMC13_Z_` كل شمعة (3392+) + كائنات `HIST` تتراكم بلا حد.
6. أوزان MTF `{2,3,3,2,1,1}` وعتبات 3/7 اعتباطية وغير موثّقة (2323).
7. سيناريوهات SNE تستهدف `major_high/low` (قمة/قاع النافذة) بلا فحص RR (2563–2580) → أهداف بعيدة غير قابلة للتحقق.
8. `IsDeadVol` عتبات ثابتة (14/50، 0.5) بدل نسب ATR (1098).
9. تحديث اللوحة على كل تيك (`ObjectSetString` × ~25) — أخنقه إلى 4/ثانية.
10. تحويلات `int = MathMax(int,int)` تُنتج تحذيرات كثيرة عند البناء → نظّفها بـ `(int)`.
11. حدود اليوم مختلفة: `DayKey` على توقيت السيرفر، والجلسات على GMT → VWAP/CVD يقطعون في ساعة والسشن في ساعة أخرى.
12. لا `OnTester` ولا معيار تحسين مخصص (مهم جداً للأوبتمايزيشن).
13. تعارض إصدارات: العنوان `v13_34` والخاصية `13.35` واللوحة `v13.35`.
14. `InpMinHistoryBars` / `InpMaxHistoryBars=3000` معالجة ثقيلة بلا تعليم المستخدم بالكلفة.
15. لا سجل لقرارات الرفض: `g_blocker` يحتفظ **بأول سبب فقط** لكل شمعة → لا يمكنك معرفة "ليش ما في صفقات" (باتش P9 — عالي القيمة).
16. لا إعادة دخول لمنطقة فشلت (متعمد، لكن يستحق خيار `InpReentryAfterLossBars`).

---

## 4) تقييم كل ميزة كما يراها المتداول (لا كما يراها الكود)

| الميزة | ما تفعله فعلياً | الحكم | ما يلزم |
|---|---|---|---|
| **POI / OB / FVG** | جسم/كامل الشمعة + فجوة 3 شموع، مع replay للمصير | ✅ **قوية** — أفضل ما في النظام | اشترط `has_left` قبل الدخول؛ حدّد الحجم بـ ATR لا يدوياً |
| **Breaker / Role Reversal** | قلب المنطقة عند كسر بجسم قوي | ✅ مفيدة | مشكلة: `z.id` و`z.bullish` يتغيّران أثناء وجود Setup عليها → قد تُدخل في الاتجاه المعكوس |
| **Liquidity Sweeps / BSL-SSL** | فركتال + اختراق + إغلاق رافض | ✅ جيدة ومنطقية | النافذة 36 شمعة M5 = 3 ساعات (معقولة) |
| **Judas Swing** | اختراق نطاق آسيا ثم إغلاق داخله بين 07:00–11:00 | ⚠️ مفيدة بشرط | تعتمد على نطاق آسيا فقط، بلا توقيت صيفي، وبلا اشتراط displacement |
| **Premium/Discount + OTE** | موقع منتصف نطاق السوينغ + 0.618–0.786 | ⚠️ مفيدة بشرط | النطاق من آخر سوينغين فقط → يمكن أن يكون ضيقاً كاذباً؛ OTE تمنح 8 نقاط بلا دليل |
| **HTF Bias** | متوسط إغلاق 5 مقابل 20 على H4 | ❌ **ضعيفة** — ليست هيكلاً | استبدلها بهيكل H4/D1 الحقيقي (موجود عندك في `AnalyseMarketTF`) |
| **MTF Matrix** | 6 فريمات: BOS/HH-HL + EMA | ✅ ممتازة للعرض | أصلح EMA المبدوء (H3)، وأضف تحديث عند تغيّر الشمعة لا كل تيك |
| **M5 Candle Battle** | تصنيف نصي للشمعة (sweep/reclaim/absorption/displacement) | ✅ ممتازة **تعليمياً** | ليست إشارة تنفيذ (والكود لا يستخدمها كذلك) — جيد |
| **Absorption** | حجم تيك > 1.5× + فتيل ≥ 50% | ⚠️ تجميلية | نفس المعلومات موجودة في شكل الشمعة؛ بروكسي التيك لا يضيف "من امتص" |
| **CVD Divergence** | تيك-رول على منتصف السعر vs CVD | ⚠️ ضعيفة | قاعده `CopyTicksRange` على الفوركس/CFD وتصنيف منتصف = ليس عدوانية حقيقية |
| **Delta Flip** | min/max delta داخل الشمعة بعتبات 0.15/0.25 | ❌ تجميلية | ثوابت غير مختبرة (اعترف الكود بذلك)؛ لا تدخل في Score — ممتاز أنها tag فقط |
| **POC / Value Area** | بروفايل بـ tick volume موزّع أفقياً بالتساوي | ✅ مفيدة كمرجع | سمّها "Activity Profile"؛ خطوة البن يجب أن تُشتق من ADR |
| **Obstacle Filter** | مجموع أوزان للعوائق بين الدخول والهدف | ✅ **فكرة ممتازة** | أعد تسميتها؛ وعاير الأوزان من إحصاء `g_factor_stats` |
| **RR Optimizer** | Argmax لـ EV على احتمالات مُختلقة | ❌ **وهمية** (6 مخرجات) | استبدلها بهدف سيولة |
| **Dead Zones / News** | نوافذ GMT + تقويم USD | ⚠️ مفيدة لكن الإعدادات ضارة | صحّح C7 |
| **Position Sizing** | TICK_VALUE_LOSS + floor + fail-closed | ✅ **ممتازة** | أضف فحص هامش |
| **Trade Management** | TP1 عند 2R ثم BE، TP2 عند 3.5R، مهلة 90 شمعة | ⚠️ مقبولة | لا حماية قبل 2R؛ أضف دفعة جزئية عند 1R أو انقل TP1 لأقرب سيولة |

**ما ينقص النظام فعلاً (بترتيب الأثر):**
1. **تحليل قِمع القرار (Funnel)**: كم منطقة ظهرت؟ كم أُهّلت؟ كم وصلت RETEST؟ كم رُفضت ولماذا؟ — بدونه أنت تعاير في الظلام.
2. **هدف مبني على السيولة** لا على RR ثابت.
3. **حالة سوق (Regime)**: ADX percentile + ATR percentile + spread percentile → 3 سلال إحصائية.
4. **قاطع خسارة يومي/تسلسلي**.
5. **حماية تعارض المراكز** (لو صار متعدد الأدوات).

---

## 5) الخلاصة العلمية (لماذا لا تُصدَّق أرقام PERF الآن)

1. الإحصاء **in-sample** بالكامل: نفس البيانات التي وُلدت منها القواعد هي التي تُقاس عليها.
2. عمر الإحصاء = عمر الشارت: إعادة تحميل المؤشر = `ResetEngineState` = تصفير. لا يوجد تراكم بين الجلسات.
3. عتبات الدخول (52/60/35 + أوزان) **لم تُشتق** من بيانات؛ هي حدس. والنظام **يملك** أداة الاشتقاق (`g_factor_stats` + تقرير CSV) لكنه لا يستخدمها رجعياً.
4. لا Walk-Forward، لا Out-of-Sample، لا Monte Carlo، لا اختبار حساسية للتكاليف.
5. `PF` مسقوفة عند 9.99 وتُحسب من `net_r` بعد خصم مزدوج (C1) → رقم غير موثوق.

---

## 6) خطة الإصلاح

### المرحلة 1 — قبل أي استخدام (يوم–يومان)
| # | العمل | الملف/السطر |
|---|---|---|
| P1 | توحيد محاسبة R على أسعار التنفيذ + حذف `cost_entry_r` | 2751, 3002 |
| P2 | مقياس Score غير مشبع + عتبات معايرة جديدة | 1826, 771 |
| P3 | `g_cvd_from` لمنع تشعبات القاعدة الصفرية | 3905, 1190 |
| P4 | تصفير `g_poc` يومياً + حماية | 1147, 1819 |
| P5 | بناء تدفق التكات في مرور واحد | 1119–1137 |
| P6 | اشتقاق نفسي/بروفايلية/سبريد/تنسيق لكل أداة | 203, 255, 2915, 2548 |
| P7 | تصدير مقيّد + أسماء ملفات بها الرمز | 3557, 3957 |
| P8 | إصلاح فلاتر العطلة/المناطق الميتة | 263, 969, 1110 |
| P9 | عدّادات أسباب الرفض في CSV (قِمع القرار) | جديد |

### المرحلة 2 — هيكلة (أسبوع)
- فصل `Core.mqh` / `Indicator.mq5` / `EA.mq5`: المنطق مشترك، التنفيذ في EA فقط.
- `iMA` handles للـ MTF بدل EMA محلي (H3).
- تعريف اتجاه واحد (H4) + بوابة AND (H5) + `AtrAt` fail-closed (H6).
- Regime filter + قاطع خسارة يومي (H9).
- إعادة تسمية `Dijkstra` → `Friction`, حذف/استبدال `OptimizeTargetsHeuristic`.

### المرحلة 3 — تحقق (أسبوعان)
- Tester: **Every tick based on real ticks**، XAUUSD M5، ≥ 2 سنة، 3 وسطاء إن أمكن.
- تقسيم: 60% بناء / 20% ضبط / 20% خارج العينة **يُفتح مرة واحدة**.
- حساسية: تكاليف ×2، سبريد ×1.5، انزلاق ×3 → إن انهار التوقع فهو غير موجود.
- معايير القبول المقترحة: ≥ 200 صفقة، Expectancy_net ≥ +0.15R، PF_net ≥ 1.30، MaxDD ≤ 15R، واستقرار على المعاملات المجاورة (بلا حافة/cliff).
- ثم **Demo 6–8 أسابيع** مع مقارنة الصفقات الحقيقية بالمحاكاة (fill quality).

---

## 7) باتشات جاهزة

### P1 — محاسبة R صحيحة (بديل رأس `ConfirmSetupExecution`)
```mql5
void ConfirmSetupExecution(CZone *best, const int i, const double entry, const double sl,
                           const double risk, const double rr1, const double rr2,
                           const double tp1, const double tp2, const double friction, const bool live)
{
   bool buy = best.bullish;
   double slip_price = InpSlippagePoints * _Point;
   double entry_eff  = buy ? (entry + slip_price) : (entry - slip_price);
   // v13.36: R يُقاس من سعر التنفيذ الفعلي — لا خصم مزدوج للانزلاق
   double risk_eff = MathAbs(entry_eff - sl);
   if(risk_eff <= _Point || !MathIsValidNumber(risk_eff)) return;

   double lots = 0.0, risk_usd = 0.0, risk_pct = 0.0, comm_r = 0.0;
   ComputePositionSizing(risk_eff, lots, risk_usd, risk_pct, comm_r);
   ...
   g_tr_risk = risk_eff;
   g_tr_cost = friction;
   g_tr_rr1  = MathAbs(tp1 - entry_eff) / risk_eff;
   g_tr_rr2  = MathAbs(tp2 - entry_eff) / risk_eff;
   ...
   g_active.cost_entry_r = 0.0;      // الانزلاق مدمج في السعر
}
```
وفي `RecordClosedTradeStats` (3005):
```mql5
   // الانزلاق مدمج في سعر الدخول، والسوّاب/العمولة فقط تُخصم هنا
   double total_cost_r = g_active.cost_comm_r + exit_slip_r;
   double net_r = gross_r - total_cost_r;
```

### P2 — Score غير مشبع
```mql5
   // 1826: مقياس لوجستي بلا سقف اصطناعي
   double s_pos = MathMax(0.0, (double)s);
   z.score = (int)MathRound(100.0 * (1.0 - MathExp(-s_pos / 55.0)));
```
تحويل العتبات المقترح (تحقّقت منه رقمياً): `MinDraw 35→45`, `MinTrade 52→78`, `MinGolden 60→85`
و`GradeOf`: `S+ ≥ 92`, `A+ ≥ 88`, `A ≥ 82`, `B ≥ 70`.
> بعد المعايرة يجب **إعادة قياس** التوقع على كل سلّة Score — هذه لحظة استحقاقك الحقيقية: إن لم يزد التوقع خطياً مع الدرجة، فالأوزان خطأ.

### P3 — منع CVD من قاعدة صفرية
```mql5
int g_cvd_from = 1;                    // أول شمعة يبدأ عندها تسلسل CVD صالح
...
// بعد حساب start_idx
   g_cvd_from = start_idx;
// في UpdateDivergence (1190)
   if(q < g_cvd_from + 5) continue;
```

### P4 — POC لا يعبر الأيام
```mql5
   if(DayKey(gT[i]) != g_vp_day)
   {
      g_vp_day = DayKey(gT[i]);
      ArrayResize(g_vp, POC_BINS);
      ArrayInitialize(g_vp, 0.0);
      g_vp_base = (long)MathFloor(mid / step) - POC_BINS / 2;
      g_vp_best = -1;
      g_poc     = 0.0;                 // v13.36: لا POC من الأمس
   }
// وفي ScoreZone (1819)
   if(g_poc > 0.0 && g_poc >= z.bot && g_poc <= z.top) { s += 8; z.mask |= MASK_POC; }
```

### P5 — تدفق التكات في مرور واحد (الأهم للأداء)
```mql5
int QF_BuildTickFlowRange(const string symbol, const int first_bar, const int last_bar)
{
   if(first_bar < 1 || last_bar >= gN || first_bar > last_bar) return 0;
   MqlTick tk[]; ArraySetAsSeries(tk, false);
   ulong from_ms = (ulong)gT[first_bar] * 1000;
   ulong to_ms   = ((ulong)gT[last_bar] + (ulong)PeriodSeconds()) * 1000 - 1;
   int n = CopyTicksRange(symbol, tk, COPY_TICKS_ALL, from_ms, to_ms);
   for(int i = first_bar; i <= last_bar; i++)
   { g_flow[i].buy = g_flow[i].sell = g_flow[i].delta = 0.0;
     g_flow[i].max_delta = g_flow[i].min_delta = 0.0; g_flow[i].from_ticks = false; }
   if(n <= 0) return 0;

   double eps = SymbolInfoDouble(symbol, SYMBOL_POINT) * 0.1;
   int b = first_bar, dir = 0; double prev_mid = 0.0;
   for(int k = 0; k < n && b <= last_bar; k++)
   {
      if(tk[k].bid <= 0.0 || tk[k].ask <= 0.0) continue;
      while(b < last_bar && tk[k].time >= gT[b] + PeriodSeconds())
      { b++; dir = 0; prev_mid = 0.0; }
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
   int okc = 0;
   for(int i = first_bar; i <= last_bar; i++)
   {
      g_flow[i].delta = g_flow[i].buy - g_flow[i].sell;
      g_flow[i].from_ticks = (g_flow[i].buy + g_flow[i].sell >= InpMinTicksPerBar);
      if(g_flow[i].from_ticks) okc++;
   }
   return okc;
}
// CalcDelta يصبح O(1):
void CalcDelta(const int i)
{
   SBarFlow f = g_flow[i];
   if(!f.from_ticks) QF_ClvFlow(gH[i], gL[i], gC[i], gV[i], f);
   g_flow[i] = f;
   BufDelta[i] = f.delta;
   BufCVD[i]   = (i > 0 && DayKey(gT[i]) == DayKey(gT[i-1])) ? BufCVD[i-1] + f.delta : f.delta;
}
// وفي OnCalculate قبل الحلقة: QF_BuildTickFlowRange(_Symbol, start_idx, gN-2);
```
> كسب متوقع: من 1500 نداء نسخ إلى **نداء واحد** (وفي التحديث العادي: شمعة واحدة). اختبرها على بياناتك قبل الاعتماد.

### P6 — اشتقاق لكل أداة
```mql5
double RoundStepForSymbol()                 // بدل InpGoldPsychStep/MajorStep
{
   double step = 10.0 * _Point;
   double mag  = MathPow(10.0, MathFloor(MathLog10(step)));
   double m    = step / mag;
   if(m < 1.5) m = 1.0; else if(m < 3.5) m = 2.0; else if(m < 7.5) m = 5.0; else m = 10.0;
   return m * mag;
}
double ProfileStepForSymbol()               // InpProfileStep = 0 → تلقائي
{
   if(InpProfileStep > 0.0) return InpProfileStep;
   double rng = (g_adr > 0.0) ? g_adr : 100.0 * _Point;
   return NormalizeDouble(MathMax(_Point, rng / 240.0), _Digits);
}
// وعتبة السبريد: InpMaxSpreadATR بدل 320 نقطة ثابتة
if((spread_pts * _Point) > AtrAt(i) * InpMaxSpreadATR) { Block("SPREAD/ATR"); return; }
```

### P7 — تصدير مقيّد + اسم رمز
```mql5
   static datetime last_export = 0;
   if(TimeCurrent() - last_export < 60) return;    // مرة في الدقيقة كحد أقصى
   last_export = TimeCurrent();
   string sfx = _Symbol + "_" + EnumToString((ENUM_TIMEFRAMES)_Period);
   StringReplace(sfx, "/", "_");
   int hr = FileOpen("QuantumSMC_Performance_" + sfx + ".txt", FILE_WRITE|FILE_TXT|FILE_ANSI|FILE_COMMON);
```

### P8 — العطلة قابلة للتحكم ومعطّلة افتراضياً
```mql5
input bool   InpHolidayFilter    = false;   // v13.36: افتراضياً معطّل
input string InpHolidayFromMMDD  = "12-24";
input string InpHolidayToMMDD    = "01-02";
```
+ اجعل `InpDeadWindowsGMT = "21:30-00:30"` افتراضياً (أزل تداخل لندن/نيويورك)، واحسب نافذة الموت من إحصاء ATR/السبريد بالساعة.

### P9 — قِمع القرار (أعلى قيمة تشغيلية بأقل كود)
```mql5
#define BLOCK_REASONS 12
int g_block_cnt[BLOCK_REASONS];
enum ENUM_BLOCK { BLK_CHOP=0, BLK_SPREAD, BLK_DEAD, BLK_RISK, BLK_LOT, BLK_FRICTION,
                  BLK_NOTOUCH, BLK_NOREJECT, BLK_TIMEOUT, BLK_LEFTZONE, BLK_ZONEDEAD, BLK_QUALIFY };
// في كل نقطة رفض: g_block_cnt[BLK_xxx]++;
// وأضف صنفاً للـ CSV: "BLOCK", MaskBitName(...), ...
```
هذا وحده سيخبرك أي فلتر يقتل 80% من الصفقات — وهو الفلتر الذي يجب أن تحذفه أولاً.

---

## 8) ملاحظات MQL5 تقنية (خلال البناء والتشغيل)

- `ArraySetAsSeries()` على مصفوفات `OnCalculate` المدخلة يعمل لكنه غير موصى به؛ أنت تنسخها أصلاً عبر `ArrayCopy` → احذف التعديل على المدخلات.
- `CopyBuffer(handle, 0, 0, gN, BufXxx)` يكتب مباشرة في مخزن المؤشر: يعمل، لكن الأفضل مصفوفة مؤقتة ثم `ArrayCopy` (أماناً مع إدارة التيرمينال).
- `return(prev_calculated)` عند عدم جهوزية المؤشرات صحيح، لكنه يعني لوحات قديمة (stale) لثانية أو ثانيتين — أضف مؤشر "DATA SYNCING" في اللوحة.
- `Alert()` محمي بـ `!g_tester` — ممتاز.
- `FileOpen(..., FILE_COMMON)` سيفشل بصمت إذا كان الملف مفتوحاً في Excel → تحقق من `INVALID_HANDLE` وأعد المحاولة/اكتب بديلاً.
- `iBarShift` داخل حلقة الشموع مكلف؛ خزّنه مؤقتاً (وهو يفعل عبر `g_htf_shift` — جيد).
- في التستر: `CopyTicksRange` يعمل فقط في "Every tick based on real ticks"؛ وإلا سيعود للـ CLV بصمت → **نتائج التستر ستختلف اختلافاً جوهرياً حسب نوع النمذجة**. وثّق ذلك في التقرير، واطبعه في اللوحة عند غياب التكات.
- `CalendarValueHistory` لا يعمل في التستر → فلتر الأخبار معطّل هناك (الفارق مع الحقيقي = مصدر انحراف إضافي).
- بعض أسطر `int x = MathMax(a,b)` تُنتج تحذيرات تحويل؛ نظّفها بـ `(int)` قبل توزيع الكود.
- لا يوجد `#property strict` (غير ضروري) لكن لا يوجد `#property description` ولا `link` — أضفهما للنشر.

---

## 9) ما أحتاجه لأكمل المراجعة بشكل قاطع

1. هل الهدف النهائي **مؤشر تعليمي** أم **EA للتشغيل**؟ (يغيّر نصف التوصيات)
2. الرمز والفريم والإعدادات التي رصدت عليها أرقام PERF (وهل التستر بنمذجة Real Ticks؟).
3. هل عندك `QuantumSMC_Calibration_Report.csv` من تشغيل حقيقي؟ سأشتق منه الأوزان بدل الحدس.
4. سياسة المخاطرة: نسبة الصفقة، أقصى خسارة يومية، عدد الصفقات المتوازية.
5. هل تريد الإبقاء على مفهوم Order Flow (مع تصحيح التسمية) أم حذفه من العرض؟

---

### كلمة أخيرة كمتداول
المنطقة الوحيدة في هذا النظام التي أعطتني ثقة هي **محرك المنطقة + البنية + فلتر العوائق + حجم المركز**. أما الطبقة التي تسمّى "AI/Order Flow/Optimization" فهي **نصوص جيدة على لوحة** لا أكثر. ابدأ بتقليم النظام لا بإضافة ميزات: احذف `OptimizeTargetsHeuristic`، اجعل Order Flow علامة بصرية فقط (وهو كذلك فعلياً)، وأعد معايرة الـ Score من ملفك. عندها فقط ستعرف إن كانت لديك ميزة حقيقية أم مجرد رسم جميل.
