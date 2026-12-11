package fcshell
{
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.Stage;
   import flash.events.Event;
   import flash.utils.getQualifiedClassName;

   /**
    * Scales the game's in-level toolbar (Arena.dashboard, a DashboardImpl at the arena's
    * top-left: Start/Stop, tools, zoom buttons) by Settings.uiScale. Arenas are rebuilt for
    * every level, so this re-checks a few times a second.
    */
   public class HudScaler
   {
      private var frame:int;

      public function HudScaler(stage:Stage)
      {
         Hooks.on(stage, Event.ENTER_FRAME, function(e:Event):void
         {
            if(++frame % 6 == 0) apply();
         });
         Settings.events.addEventListener(Event.CHANGE, function(e:Event):void { apply(); });
      }

      private function apply() : void
      {
         var arena:DisplayObjectContainer = GameHost.activeArena as DisplayObjectContainer;
         if(arena == null)
         {
            return;
         }
         var s:Number = Settings.uiScale;
         for(var i:int = 0; i < arena.numChildren; i++)
         {
            var d:DisplayObject = arena.getChildAt(i);
            if(getQualifiedClassName(d) == "DashboardImpl" && d.scaleX != s)
            {
               d.scaleX = d.scaleY = s;   // anchored at its top-left (0, 0)
            }
         }
      }
   }
}
