package fcshell
{
   import flash.events.Event;
   import flash.events.EventDispatcher;
   import flash.net.SharedObject;

   /**
    * Player settings, stored in SharedObject "fcshell_settings" (path "/", so it is
    * included in Backup & Restore). Dispatches Event.CHANGE on Settings.events.
    */
   public class Settings
   {
      public static const events:EventDispatcher = new EventDispatcher();

      /** Connection snap / touch tolerance multiplier (1 = the game's own distances). */
      public static const SNAP_STEPS:Array = [1, 1.5, 2, 2.5, 3];
      /** In-level toolbar scale. */
      public static const UI_STEPS:Array = [1, 1.15, 1.3, 1.5];
      /** Zoom bubble magnification (0 = off). */
      public static const BUBBLE_STEPS:Array = [0, 1.5, 2, 3];

      /** Zoom bubble size, relative to the original bubble. */
      public static const BUBBLE_SIZE_STEPS:Array = [1, 1.25, 1.5, 1.75, 2];
      /** Full screen on wide phones: 1 = levels fill the screen, 0 = the original 16:9 picture. */
      public static const FULL_SCREEN_STEPS:Array = [0, 1];

      private static var so:SharedObject;

      private static function get data() : Object
      {
         if(so == null)
         {
            so = SharedObject.getLocal(ShellBase.profile.settingsName, "/");
         }
         return so.data;
      }

      public static function get snap() : Number   { return pick("snap", SNAP_STEPS, 1); }
      public static function get uiScale() : Number { return pick("uiScale", UI_STEPS, 1); }
      public static function get bubble() : Number  { return pick("bubble", BUBBLE_STEPS, 0); }
      public static function get bubbleSize() : Number { return pick("bubbleSize", BUBBLE_SIZE_STEPS, 1); }
      public static function set bubbleSize(v:Number) : void { put("bubbleSize", v); }
      public static function get fullScreen() : Boolean { return pick("fullScreen", FULL_SCREEN_STEPS, 1) == 1; }
      public static function set fullScreen(v:Boolean) : void { put("fullScreen", v ? 1 : 0); }

      public static function set snap(v:Number) : void    { put("snap", v); }
      public static function set uiScale(v:Number) : void { put("uiScale", v); }
      public static function set bubble(v:Number) : void  { put("bubble", v); }

      public static function reset() : void
      {
         delete data.snap;
         delete data.uiScale;
         delete data.bubble;
         delete data.bubbleSize;
         delete data.fullScreen;
         so.flush();
         events.dispatchEvent(new Event(Event.CHANGE));
      }

      /** Stored value if it is one of the allowed steps, else the default. */
      private static function pick(key:String, steps:Array, def:Number) : Number
      {
         var v:* = data[key];
         return (v is Number && steps.indexOf(v) >= 0) ? v : def;
      }

      private static function put(key:String, v:Number) : void
      {
         data[key] = v;
         so.flush();
         events.dispatchEvent(new Event(Event.CHANGE));
      }
   }
}
