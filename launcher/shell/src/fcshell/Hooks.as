package fcshell
{
   import flash.events.IEventDispatcher;

   /**
    * Every listener the shell adds to long-lived objects (the stage, NativeApplication, and
    * ENTER_FRAME, which keeps firing even off the display list) goes through here, so Quit
    * can remove them all and the launcher can start a game again in the same run.
    */
   public class Hooks
   {
      private static var all:Array = [];

      public static function on(target:IEventDispatcher, type:String, listener:Function, useCapture:Boolean = false, priority:int = 0) : void
      {
         target.addEventListener(type, listener, useCapture, priority);
         all.push([target, type, listener, useCapture]);
      }

      public static function removeAll() : void
      {
         for each(var h:Array in all)
         {
            IEventDispatcher(h[0]).removeEventListener(h[1], h[2], h[3]);
         }
         all = [];
      }
   }
}
