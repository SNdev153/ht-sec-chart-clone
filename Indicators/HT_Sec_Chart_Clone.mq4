//+------------------------------------------------------------------+
//|                                HT_Sec_Chart_Clone.mq4             |
//| 5秒足サブウィンドウ表示インジケーター（クローン初期版）        |
//+------------------------------------------------------------------+
#property strict
#property indicator_separate_window
#property indicator_buffers 3

input int InpBarSeconds = 5;             // 秒足周期
input int InpDisplayBars = 500;          // 表示バー数
input double InpMinRangePips = 10.0;     // 最低表示値幅(Pips)
input bool InpAutoJapanTime = true;      // サーバー時刻から日本時間へ自動補正
input int InpManualJapanOffsetMinutes = 0; // 手動補正(分)

struct SecBar
{
   datetime time;
   double open;
   double high;
   double low;
   double close;
   int samples;
};

SecBar g_bars[];
double g_buf_high[];
double g_buf_low[];
double g_buf_current[];
double g_pip;
double g_last_price;
datetime g_last_added_time;
string g_prefix;
string g_short_name;

int PositiveSeconds()
{
   return(InpBarSeconds < 1 ? 1 : InpBarSeconds);
}

int PositiveDisplayBars()
{
   return(InpDisplayBars < 1 ? 1 : InpDisplayBars);
}

datetime BucketTime(datetime t)
{
   int seconds = PositiveSeconds();
   return ((datetime)(t - (t % seconds)));
}

void TrimBars()
{
   int count = ArraySize(g_bars);
   int keep = PositiveDisplayBars();
   if(count <= keep)
      return;

   int remove = count - keep;
   for(int i = 0; i < keep; i++)
      g_bars[i] = g_bars[i + remove];
   ArrayResize(g_bars, keep);
}

void InitBar(SecBar &bar, datetime time, double price)
{
   bar.time = time;
   bar.open = price;
   bar.high = price;
   bar.low = price;
   bar.close = price;
   bar.samples = 0;
}

void AddPrice(datetime tick_time, double price)
{
   if(tick_time <= 0 || price <= 0.0)
      return;

   datetime bucket = BucketTime(tick_time);
   int count = ArraySize(g_bars);

   if(count == 0)
   {
      ArrayResize(g_bars, 1);
      InitBar(g_bars[0], bucket, price);
   }
   else if(bucket > g_bars[count - 1].time)
   {
      double prior_close = g_bars[count - 1].close;
      datetime next = g_bars[count - 1].time + PositiveSeconds();

      while(next < bucket)
      {
         int n = ArraySize(g_bars);
         ArrayResize(g_bars, n + 1);
         InitBar(g_bars[n], next, prior_close);
         next += PositiveSeconds();
      }

      int n = ArraySize(g_bars);
      ArrayResize(g_bars, n + 1);
      InitBar(g_bars[n], bucket, prior_close);
   }
   else if(bucket < g_bars[count - 1].time)
   {
      return;
   }

   int last = ArraySize(g_bars) - 1;
   g_bars[last].high = MathMax(g_bars[last].high, price);
   g_bars[last].low = MathMin(g_bars[last].low, price);
   g_bars[last].close = price;
   g_bars[last].samples++;
   g_last_price = price;
   g_last_added_time = bucket;
   TrimBars();
}

void DeleteObjects()
{
   int total = ObjectsTotal(0, -1, -1);
   for(int i = total - 1; i >= 0; i--)
   {
      string name = ObjectName(0, i);
      if(StringFind(name, g_prefix) == 0)
         ObjectDelete(0, name);
   }
}

int SubWindow()
{
   int window = ChartWindowFind(0, g_short_name);
   if(window < 1)
      window = WindowFind(g_short_name);
   return window;
}

void PutTrend(string name, int window, datetime time1, double price1,
              datetime time2, double price2, color line_color, int width)
{
   if(window < 1)
      return;

   if(ObjectFind(0, name) < 0)
   {
      if(!ObjectCreate(0, name, OBJ_TREND, window, time1, price1, time2, price2))
         return;
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_RAY_LEFT, false);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   }
   else
   {
      ObjectMove(0, name, 0, time1, price1);
      ObjectMove(0, name, 1, time2, price2);
   }

   ObjectSetInteger(0, name, OBJPROP_COLOR, line_color);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
}

void PutRectangle(string name, int window, datetime time1, double price1,
                  datetime time2, double price2, color fill_color)
{
   if(window < 1)
      return;

   if(ObjectFind(0, name) < 0)
   {
      if(!ObjectCreate(0, name, OBJ_RECTANGLE, window,
                       time1, price1, time2, price2))
         return;
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
   }
   else
   {
      ObjectMove(0, name, 0, time1, price1);
      ObjectMove(0, name, 1, time2, price2);
   }

   ObjectSetInteger(0, name, OBJPROP_COLOR, fill_color);
   ObjectSetInteger(0, name, OBJPROP_FILL, true);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
}

void UpdateScale()
{
   int count = ArraySize(g_bars);
   if(count == 0)
      return;

   int first = count - PositiveDisplayBars();
   if(first < 0)
      first = 0;

   double lowest = DBL_MAX;
   double highest = -DBL_MAX;

   for(int i = first; i < count; i++)
   {
      lowest = MathMin(lowest, g_bars[i].low);
      highest = MathMax(highest, g_bars[i].high);
   }

   double minimum = InpMinRangePips * g_pip;
   if(minimum < _Point * 10.0)
      minimum = _Point * 10.0;

   if(highest - lowest < minimum)
   {
      double middle = (highest + lowest) * 0.5;
      highest = middle + minimum * 0.5;
      lowest = middle - minimum * 0.5;
   }

   double padding = (highest - lowest) * 0.05;
   if(padding < _Point * 2.0)
      padding = _Point * 2.0;

   highest += padding;
   lowest -= padding;

   if(lowest <= 0.0)
      lowest = _Point;

   ArrayInitialize(g_buf_high, highest);
   ArrayInitialize(g_buf_low, lowest);
   ArrayInitialize(g_buf_current, g_last_price);
}

void Render()
{
   int count = ArraySize(g_bars);
   if(count == 0 || g_last_price <= 0.0)
      return;

   int window = SubWindow();
   if(window < 1)
      return;

   UpdateScale();

   int first = count - PositiveDisplayBars();
   if(first < 0)
      first = 0;

   int seconds = PositiveSeconds();
   double body_min = _Point * 2.0;

   for(int i = first; i < count; i++)
   {
      SecBar bar = g_bars[i];
      datetime center = bar.time + seconds / 2;

      double top = MathMax(bar.open, bar.close);
      double bottom = MathMin(bar.open, bar.close);

      color candle_color = clrWhite;
      if(bar.close > bar.open)
         candle_color = clrCrimson;
      else if(bar.close < bar.open)
         candle_color = clrSkyBlue;

      if(top - bottom < body_min)
      {
         double middle = (top + bottom) * 0.5;
         top = middle + body_min * 0.5;
         bottom = middle - body_min * 0.5;
      }

      string id = IntegerToString(i - first);
      PutTrend(g_prefix + "W" + id, window,
               center, bar.low, center, bar.high,
               candle_color, 1);
      PutRectangle(g_prefix + "B" + id, window,
                   bar.time, top,
                   bar.time + seconds, bottom,
                   candle_color);
   }

   for(int i = count - first; i < PositiveDisplayBars(); i++)
   {
      ObjectDelete(0, g_prefix + "W" + IntegerToString(i));
      ObjectDelete(0, g_prefix + "B" + IntegerToString(i));
   }

   datetime left = g_bars[first].time;
   datetime right = g_bars[count - 1].time + seconds * 2;
   PutTrend(g_prefix + "PRICE", window,
            left, g_last_price, right, g_last_price,
            clrSlateGray, 1);
}

int OnInit()
{
   g_pip = (_Digits == 3 || _Digits == 5) ? _Point * 10.0 : _Point;
   g_short_name = "S" + IntegerToString(PositiveSeconds());
   g_prefix = "HTSEC_NEW_" + IntegerToString((int)ChartID()) + "_";

   IndicatorDigits(_Digits);
   SetIndexBuffer(0, g_buf_high);
   SetIndexBuffer(1, g_buf_low);
   SetIndexBuffer(2, g_buf_current);

   for(int i = 0; i < 3; i++)
   {
      SetIndexStyle(i, DRAW_LINE, STYLE_SOLID, 1, clrNONE);
      SetIndexLabel(i, NULL);
      SetIndexEmptyValue(i, EMPTY_VALUE);
   }

   IndicatorShortName(g_short_name);
   ArrayResize(g_bars, 0);
   EventSetTimer(1);

   // Use broker/server tick time consistently. TimeLocal() can be ahead of
   // server time and would make subsequent ticks appear older and be rejected.
   MqlTick tick;
   if(SymbolInfoTick(_Symbol, tick) && tick.time > 0)
      AddPrice(tick.time, tick.bid);

   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   DeleteObjects();
   ArrayResize(g_bars, 0);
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
   MqlTick tick;
   if(SymbolInfoTick(_Symbol, tick))
      AddPrice(tick.time, tick.bid);

   Render();
   return(rates_total);
}

void OnTimer()
{
   MqlTick tick;
   if(SymbolInfoTick(_Symbol, tick))
   {
      AddPrice(tick.time, tick.bid);
      Render();
      ChartRedraw(0);
   }
}
//+------------------------------------------------------------------+
