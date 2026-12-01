//+------------------------------------------------------------------+
//| HT_Sec_Chart_Clone_Sub.mq4                                       |
//| Realtime seconds candles in a separate MT4 indicator window.     |
//+------------------------------------------------------------------+
#property strict
#property indicator_separate_window
#property indicator_buffers 2

input int   InpBarSeconds   = 10;
input int   InpDisplayBars  = 500;
input color InpBullColor    = clrCrimson;
input color InpBearColor    = clrSkyBlue;
input color InpDojiColor    = clrWhite;
input double InpMinRangePips = 10.0;

struct SecBar
  {
   datetime bar_time;
   double   open;
   double   high;
   double   low;
   double   close;
   int      samples;
  };

SecBar   g_bars[];
double   g_scale_high=0.0;
double   g_scale_low=0.0;
double   g_last_price=0.0;
double   g_pip_size=0.0;
int      g_rates_total=0;
int      g_streak=0;
int      g_direction=0;
long     g_last_tick_msc=0;
datetime g_quote_time=0;
uint     g_quote_arrival_ms=0;
string   g_short_name="";
string   g_object_prefix="";
string   g_gv_prefix="";

double g_scale_high_buffer[];
double g_scale_low_buffer[];

//+------------------------------------------------------------------+
int BarSeconds()
  {
   if(InpBarSeconds<1) return(1);
   return(InpBarSeconds);
  }

//+------------------------------------------------------------------+
int DisplayBars()
  {
   if(InpDisplayBars<1) return(1);
   return(InpDisplayBars);
  }

//+------------------------------------------------------------------+
double ReadPrice(const MqlTick &tick)
  {
   if(tick.bid<=0.0) return(0.0);
   return(tick.bid);
  }

//+------------------------------------------------------------------+
datetime BucketTime(const datetime value)
  {
   int seconds=BarSeconds();
   return((datetime)(value-(value%seconds)));
  }

//+------------------------------------------------------------------+
void InitBar(SecBar &bar,const datetime start,const double price)
  {
   bar.bar_time=start;
   bar.open=price;
   bar.high=price;
   bar.low=price;
   bar.close=price;
   bar.samples=0;
  }

//+------------------------------------------------------------------+
void TrimBars()
  {
   int count=ArraySize(g_bars);
   int keep=DisplayBars();
   if(count<=keep) return;
   int remove=count-keep;
   for(int i=0;i<keep;i++) g_bars[i]=g_bars[i+remove];
   ArrayResize(g_bars,keep);
  }

//+------------------------------------------------------------------+
void AddPrice(const datetime value,const double price)
  {
   if(value<=0 || price<=0.0) return;
   datetime bucket=BucketTime(value);
   int count=ArraySize(g_bars);
   if(count==0)
     {
      ArrayResize(g_bars,1);
      InitBar(g_bars[0],bucket,price);
     }
   else if(bucket>g_bars[count-1].bar_time)
     {
      double prior=g_bars[count-1].close;
      int seconds=BarSeconds();
      datetime next=g_bars[count-1].bar_time+(datetime)seconds;
      while(next<bucket)
        {
         int n=ArraySize(g_bars);
         ArrayResize(g_bars,n+1);
         InitBar(g_bars[n],next,prior);
         next+=(datetime)seconds;
        }
      int n=ArraySize(g_bars);
      ArrayResize(g_bars,n+1);
      InitBar(g_bars[n],bucket,prior);
     }
   else if(bucket<g_bars[count-1].bar_time)
     {
      return;
     }

   int last=ArraySize(g_bars)-1;
   if(price>g_bars[last].high) g_bars[last].high=price;
   if(price<g_bars[last].low)  g_bars[last].low=price;
   g_bars[last].close=price;
   g_bars[last].samples++;
   g_last_price=price;
   TrimBars();
  }

//+------------------------------------------------------------------+
void UpdateScale()
  {
   int count=ArraySize(g_bars);
   if(count<=0) return;
   int first=count-DisplayBars();
   if(first<0) first=0;
   double low=DBL_MAX;
   double high=-DBL_MAX;
   for(int i=first;i<count;i++)
     {
      if(g_bars[i].low<low) low=g_bars[i].low;
      if(g_bars[i].high>high) high=g_bars[i].high;
     }
   if(low==DBL_MAX || high==-DBL_MAX) return;

   double minimum=InpMinRangePips*g_pip_size;
   if(minimum<_Point*10.0) minimum=_Point*10.0;
   if(high-low<minimum)
     {
      double middle=(high+low)*0.5;
      high=middle+minimum*0.5;
      low=middle-minimum*0.5;
     }
   double padding=(high-low)*0.05;
   if(padding<_Point*2.0) padding=_Point*2.0;
   high+=padding;
   low-=padding;
   if(low<=0.0) low=_Point;
   if(high<=low) high=low+minimum;
   g_scale_high=high;
   g_scale_low=low;
  }

//+------------------------------------------------------------------+
int SubWindow()
  {
   int window=ChartWindowFind(0,g_short_name);
   if(window<1) window=WindowFind(g_short_name);
   return(window);
  }

//+------------------------------------------------------------------+
void PutTrend(const string name,const int window,const datetime t1,
              const double p1,const datetime t2,const double p2,
              const color line_color,const int width)
  {
   if(window<1) return;
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_TREND,window,t1,p1,t2,p2)) return;
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_RAY_LEFT,false);
      ObjectSetInteger(0,name,OBJPROP_RAY_RIGHT,false);
     }
   else
     {
      ObjectMove(0,name,0,t1,p1);
      ObjectMove(0,name,1,t2,p2);
     }
   ObjectSetInteger(0,name,OBJPROP_COLOR,line_color);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,width);
   ObjectSetInteger(0,name,OBJPROP_STYLE,STYLE_SOLID);
  }

//+------------------------------------------------------------------+
void PutBody(const string name,const int window,const datetime t1,
             const double top,const datetime t2,const double bottom,
             const color body_color)
  {
   if(window<1) return;
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_RECTANGLE,window,t1,top,t2,bottom)) return;
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_BACK,false);
     }
   else
     {
      ObjectMove(0,name,0,t1,top);
      ObjectMove(0,name,1,t2,bottom);
     }
   ObjectSetInteger(0,name,OBJPROP_COLOR,body_color);
   ObjectSetInteger(0,name,OBJPROP_FILL,true);
   ObjectSetInteger(0,name,OBJPROP_WIDTH,1);
  }

//+------------------------------------------------------------------+
void PutLabel(const string name,const int window,const int corner,
              const int x,const int y,const string text,const color text_color)
  {
   if(window<1) return;
   if(ObjectFind(0,name)<0)
     {
      if(!ObjectCreate(0,name,OBJ_LABEL,window,0,0)) return;
      ObjectSetInteger(0,name,OBJPROP_SELECTABLE,false);
      ObjectSetInteger(0,name,OBJPROP_HIDDEN,true);
      ObjectSetString(0,name,OBJPROP_FONT,"Arial");
      ObjectSetInteger(0,name,OBJPROP_FONTSIZE,9);
     }
   ObjectSetInteger(0,name,OBJPROP_CORNER,corner);
   ObjectSetInteger(0,name,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,name,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,name,OBJPROP_COLOR,text_color);
   ObjectSetString(0,name,OBJPROP_TEXT,text);
  }

//+------------------------------------------------------------------+
void WriteGlobals(const double price)
  {
   if(price<=0.0 || ArraySize(g_bars)<=0) return;
   int last=ArraySize(g_bars)-1;
   double pips=MathAbs(price-g_bars[last].open)/g_pip_size;
   double elapsed=(double)(TimeCurrent()-g_bars[last].bar_time);
   if(elapsed<1.0) elapsed=1.0;
   double tps=(double)g_bars[last].samples/elapsed;
   int score=0;
   if(g_streak>=5) score++;
   if(pips>=1.0) score++;
   datetime updated=TimeCurrent();
   if(updated<=0) updated=TimeLocal();

   GlobalVariableSet(g_gv_prefix+"BID",price);
   GlobalVariableSet(g_gv_prefix+"STREAK",(double)g_streak);
   GlobalVariableSet(g_gv_prefix+"DIR",(double)g_direction);
   GlobalVariableSet(g_gv_prefix+"PIPS",pips);
   GlobalVariableSet(g_gv_prefix+"TPS",tps);
   GlobalVariableSet(g_gv_prefix+"BRK60",0.0);
   GlobalVariableSet(g_gv_prefix+"SCORE",(double)score);
   GlobalVariableSet(g_gv_prefix+"BAR_SEC",(double)BarSeconds());
   GlobalVariableSet(g_gv_prefix+"UPDATED",(double)updated);
  }

//+------------------------------------------------------------------+
void FillScaleBuffers(const int rates_total)
  {
   if(rates_total<=0 || g_scale_high<=0.0 || g_scale_low<=0.0) return;
   int limit=rates_total;
   if(ArraySize(g_scale_high_buffer)<limit) limit=ArraySize(g_scale_high_buffer);
   if(ArraySize(g_scale_low_buffer)<limit) limit=ArraySize(g_scale_low_buffer);
   for(int i=0;i<limit;i++)
     {
      g_scale_high_buffer[i]=g_scale_high;
      g_scale_low_buffer[i]=g_scale_low;
     }
  }

//+------------------------------------------------------------------+
void Render(const double price)
  {
   int count=ArraySize(g_bars);
   int window=SubWindow();
   if(count<=0 || price<=0.0 || window<1) return;
   UpdateScale();
   if(g_scale_high<=0.0 || g_scale_low<=0.0) return;

   int first=count-DisplayBars();
   if(first<0) first=0;
   int seconds=BarSeconds();
   datetime left=g_bars[first].bar_time-(datetime)seconds;
   datetime right=g_bars[count-1].bar_time+(datetime)(seconds*2);
   double min_body=_Point*2.0;

   for(int i=first;i<count;i++)
     {
      SecBar bar=g_bars[i];
      datetime center=bar.bar_time+(datetime)(seconds/2);
      double top=MathMax(bar.open,bar.close);
      double bottom=MathMin(bar.open,bar.close);
      color candle_color=InpDojiColor;
      if(bar.close>bar.open) candle_color=InpBullColor;
      else if(bar.close<bar.open) candle_color=InpBearColor;
      if(top-bottom<min_body)
        {
         double middle=(top+bottom)*0.5;
         top=middle+min_body*0.5;
         bottom=middle-min_body*0.5;
        }

      string id=IntegerToString(i-first);
      PutTrend(g_object_prefix+"W_"+id,window,center,bar.low,center,bar.high,candle_color,1);
      PutBody(g_object_prefix+"B_"+id,window,bar.bar_time,top,
              bar.bar_time+(datetime)seconds,bottom,candle_color);
     }

   for(int stale=count-first;stale<DisplayBars();stale++)
     {
      ObjectDelete(0,g_object_prefix+"W_"+IntegerToString(stale));
      ObjectDelete(0,g_object_prefix+"B_"+IntegerToString(stale));
     }

   PutTrend(g_object_prefix+"PRICE_LINE",window,left,price,right,price,clrSlateGray,1);
   string state="LIVE  "+IntegerToString(count)+" bars";
   PutLabel(g_object_prefix+"STATE",window,CORNER_LEFT_UPPER,42,3,state,clrSilver);
   PutLabel(g_object_prefix+"PRICE",window,CORNER_RIGHT_UPPER,8,3,
            DoubleToString(price,_Digits),clrWhite);
   FillScaleBuffers(g_rates_total);
  }

//+------------------------------------------------------------------+
void ProcessQuote(const MqlTick &tick)
  {
   if(tick.time<=0) return;
   double price=ReadPrice(tick);
   if(price<=0.0) return;
   if(tick.time_msc>0 && tick.time_msc!=g_last_tick_msc)
     {
      if(g_last_price>0.0 && price!=g_last_price)
        {
         int direction=(price>g_last_price ? 1 : -1);
         if(direction==g_direction) g_streak++;
         else { g_direction=direction; g_streak=1; }
        }
      AddPrice(tick.time,price);
      g_last_tick_msc=tick.time_msc;
      g_quote_time=tick.time;
      g_quote_arrival_ms=GetTickCount();
     }
   WriteGlobals(price);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   g_pip_size=(_Digits==3 || _Digits==5 ? _Point*10.0 : _Point);
   int seconds=BarSeconds();
   g_short_name="S"+IntegerToString(seconds);
   g_object_prefix="HTSEC_"+IntegerToString((int)ChartID())+"_";
   g_gv_prefix="HTSEC_SYNC_"+_Symbol+"_";

   IndicatorDigits(_Digits);
   SetIndexBuffer(0,g_scale_high_buffer);
   SetIndexBuffer(1,g_scale_low_buffer);
   ArraySetAsSeries(g_scale_high_buffer,true);
   ArraySetAsSeries(g_scale_low_buffer,true);
   SetIndexStyle(0,DRAW_LINE,STYLE_SOLID,1,clrNONE);
   SetIndexStyle(1,DRAW_LINE,STYLE_SOLID,1,clrNONE);
   SetIndexLabel(0,NULL);
   SetIndexLabel(1,NULL);
   SetIndexEmptyValue(0,EMPTY_VALUE);
   SetIndexEmptyValue(1,EMPTY_VALUE);
   IndicatorShortName(g_short_name);
   ArrayResize(g_bars,0);
   EventSetTimer(1);
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   EventKillTimer();
   int total=ObjectsTotal(0,-1,-1);
   for(int i=total-1;i>=0;i--)
     {
      string name=ObjectName(0,i);
      if(StringFind(name,g_object_prefix)==0) ObjectDelete(0,name);
     }
   string keys[9]={"BID","STREAK","DIR","PIPS","TPS","BRK60","SCORE","BAR_SEC","UPDATED"};
   for(int k=0;k<9;k++) GlobalVariableDel(g_gv_prefix+keys[k]);
  }

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,const int prev_calculated,
                const datetime &time[],const double &open[],const double &high[],
                const double &low[],const double &close[],const long &tick_volume[],
                const long &volume[],const int &spread[])
  {
   g_rates_total=rates_total;
   MqlTick tick;
   if(SymbolInfoTick(_Symbol,tick)) ProcessQuote(tick);
   if(g_scale_high>0.0 && g_scale_low>0.0) FillScaleBuffers(rates_total);
   double price=g_last_price;
   if(price>0.0) Render(price);
   return(rates_total);
  }

//+------------------------------------------------------------------+
void OnTimer()
  {
   MqlTick tick;
   if(SymbolInfoTick(_Symbol,tick))
     {
      double price=ReadPrice(tick);
      if(price>0.0)
        {
         datetime sample_time=TimeLocal();
         if(g_quote_time>0)
           {
            uint elapsed=GetTickCount()-g_quote_arrival_ms;
            sample_time=g_quote_time+(datetime)(elapsed/1000);
           }
         if(sample_time>0) AddPrice(sample_time,price);
         WriteGlobals(price);
         Render(price);
         FillScaleBuffers(g_rates_total);
         ChartRedraw(0);
        }
     }
  }
//+------------------------------------------------------------------+
