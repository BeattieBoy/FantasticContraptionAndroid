package fcshell
{
   import flash.display.Stage;
   import flash.events.Event;
   import flash.events.EventDispatcher;
   import flash.events.IEventDispatcher;
   import flash.events.MouseEvent;
   import flash.events.TouchEvent;
   import flash.geom.Point;
   import flash.ui.Multitouch;
   import flash.ui.MultitouchInputMode;
   import flash.utils.getTimer;

   /**
    * Two-finger pinch-zoom and pan for the game's arena.
    *
    * AIR turns the first finger into mouse events, which the game uses for building.
    * While a level is open, a first-finger mouseDown is held back for up to HOLD_MS:
    *  - a second finger arrives      -> gesture; the game never sees that press
    *  - finger lifts / moves / times out -> the held mouseDown is replayed, and
    *                                    input carries on normally (no extra delay)
    * During a gesture every mouse event is swallowed until all fingers lift.
    * Outside levels (menus, tutorials) mouse events pass straight through.
    */
   public class TouchGestures
   {
      public static const HOLD_MS:int = 150;
      public static const MOVE_SLOP:Number = 8;   // layout units before a drag commits (stage units are pixels: x Screen.scale)

      private static const IDLE:int = 0;
      private static const PENDING:int = 1;     // first finger down, mouseDown held
      private static const PASS:int = 2;        // single-finger input going to the game
      private static const GESTURE:int = 3;

      private var stage:Stage;
      private var state:int = IDLE;
      private var touches:Object = {};          // touchPointID -> Point (stage coords)
      private var touchCount:int = 0;

      private var heldDown:MouseEvent;
      private var heldTarget:IEventDispatcher;
      private var heldAt:int;
      private var heldPos:Point;
      private var replaying:MouseEvent;
      private var lastSeen:Event;
      private var swallowUpUntil:int = 0;       // stray mouseUp/click right after a gesture

      private var view:ArenaView;
      private var gA:int = -1, gB:int = -1;     // the two touch ids driving the gesture
      private var lastCentroid:Point;
      private var lastDist:Number;

      private static var instance:TouchGestures;

      /** True for the press TouchGestures re-dispatches after holding it back (not a new touch). */
      public static function isReplay(e:Event) : Boolean
      {
         return instance != null && e != null && e === instance.replaying;
      }

      /** Fingers currently on the screen. */
      public static function get fingers() : int
      {
         return instance ? instance.touchCount : 0;
      }

      public function TouchGestures(stage:Stage)
      {
         instance = this;
         this.stage = stage;
         Multitouch.inputMode = MultitouchInputMode.TOUCH_POINT;
         for each(var t:String in [MouseEvent.MOUSE_DOWN, MouseEvent.MOUSE_MOVE, MouseEvent.MOUSE_UP, MouseEvent.CLICK])
         {
            // Capture phase on the stage runs before any game listener. The non-capture
            // registration covers events whose target is the stage itself.
            Hooks.on(stage, t, onMouse, true, int.MAX_VALUE);
            Hooks.on(stage, t, onMouse, false, int.MAX_VALUE);
         }
         Hooks.on(stage, TouchEvent.TOUCH_BEGIN, onTouchBegin, true, int.MAX_VALUE);
         Hooks.on(stage, TouchEvent.TOUCH_BEGIN, onTouchBegin, false, int.MAX_VALUE);
         Hooks.on(stage, TouchEvent.TOUCH_MOVE, onTouchMove, true, int.MAX_VALUE);
         Hooks.on(stage, TouchEvent.TOUCH_MOVE, onTouchMove, false, int.MAX_VALUE);
         Hooks.on(stage, TouchEvent.TOUCH_END, onTouchEnd, true, int.MAX_VALUE);
         Hooks.on(stage, TouchEvent.TOUCH_END, onTouchEnd, false, int.MAX_VALUE);
         Hooks.on(stage, Event.ENTER_FRAME, onFrame);
         Hooks.on(stage, Event.DEACTIVATE, reset);
      }

      // ---------------------------------------------------------------- mouse

      private function onMouse(e:MouseEvent) : void
      {
         if(e === replaying || e === lastSeen)
         {
            return;
         }
         lastSeen = e;

         if(state == GESTURE && touchCount == 0 && e.type == MouseEvent.MOUSE_DOWN)
         {
            reset();   // stale gesture (missed touch end): recover
         }

         switch(state)
         {
            case GESTURE:
               e.stopImmediatePropagation();
               if(e.type == MouseEvent.MOUSE_UP && touchCount == 0)
               {
                  state = IDLE;
               }
               return;

            case IDLE:
               if((e.type == MouseEvent.MOUSE_UP || e.type == MouseEvent.CLICK) && getTimer() < swallowUpUntil)
               {
                  e.stopImmediatePropagation();
                  return;
               }
               if(e.type == MouseEvent.MOUSE_DOWN)
               {
                  if(GameHost.activeArena == null)
                  {
                     state = PASS;
                     return;
                  }
                  e.stopImmediatePropagation();
                  heldDown = e.clone() as MouseEvent;
                  heldTarget = e.target as IEventDispatcher;
                  heldAt = getTimer();
                  heldPos = new Point(e.stageX, e.stageY);
                  state = PENDING;
               }
               return;

            case PENDING:
               if(e.type == MouseEvent.MOUSE_UP)
               {
                  commit();            // replay the press, then let this release through
                  state = IDLE;
               }
               else if(e.type == MouseEvent.MOUSE_MOVE &&
                       Point.distance(heldPos, new Point(e.stageX, e.stageY)) > MOVE_SLOP * Screen.scale)
               {
                  commit();
               }
               return;

            case PASS:
               if(e.type == MouseEvent.MOUSE_UP)
               {
                  state = IDLE;
               }
               return;
         }
      }

      private function commit() : void
      {
         state = PASS;
         if(heldDown != null && heldTarget != null)
         {
            replaying = heldDown;
            try
            {
               heldTarget.dispatchEvent(heldDown);
            }
            catch(err:Error)
            {
               Log.write("replay failed: " + err.message);
            }
            replaying = null;
         }
         heldDown = null;
         heldTarget = null;
      }

      private function onFrame(e:Event) : void
      {
         if(state == PENDING && getTimer() - heldAt >= HOLD_MS)
         {
            commit();
         }
      }

      // ---------------------------------------------------------------- touch

      private function onTouchBegin(e:TouchEvent) : void
      {
         if(e === lastSeen)
         {
            return;
         }
         lastSeen = e;
         if(touches[e.touchPointID] == null)
         {
            touchCount++;
         }
         touches[e.touchPointID] = new Point(e.stageX, e.stageY);

         if(touchCount >= 2)
         {
            if(state == PENDING || state == IDLE)
            {
               var arena:Object = GameHost.activeArena;
               if(arena != null)
               {
                  heldDown = null;     // the game never sees the first finger's press
                  heldTarget = null;
                  state = GESTURE;
                  view = new ArenaView(stage, arena);
               }
            }
            if(state == GESTURE)
            {
               pickGesturePair();
            }
         }
      }

      private function onTouchMove(e:TouchEvent) : void
      {
         if(e === lastSeen)
         {
            return;
         }
         lastSeen = e;
         if(touches[e.touchPointID] == null)
         {
            return;
         }
         touches[e.touchPointID] = new Point(e.stageX, e.stageY);
         if(state == GESTURE && (e.touchPointID == gA || e.touchPointID == gB))
         {
            updateGesture();
         }
      }

      private function onTouchEnd(e:TouchEvent) : void
      {
         if(e === lastSeen)
         {
            return;
         }
         lastSeen = e;
         if(touches[e.touchPointID] != null)
         {
            delete touches[e.touchPointID];
            touchCount--;
         }
         if(state == GESTURE)
         {
            if(touchCount >= 2)
            {
               pickGesturePair();
            }
            else
            {
               gA = gB = -1;   // stay in GESTURE (input blocked) until every finger lifts
               if(touchCount == 0)
               {
                  state = IDLE;
                  view = null;
                  swallowUpUntil = getTimer() + 500;
               }
            }
         }
      }

      private function pickGesturePair() : void
      {
         var ids:Array = [];
         for(var k:String in touches)
         {
            ids.push(int(k));
         }
         ids.sort(Array.NUMERIC);
         gA = ids[0];
         gB = ids[1];
         lastCentroid = centroid();
         lastDist = distance();
      }

      private function updateGesture() : void
      {
         if(gA < 0 || view == null || !view.valid)
         {
            return;
         }
         var c:Point = centroid();
         var d:Number = distance();
         var factor:Number = (lastDist > 10 && d > 10) ? d / lastDist : 1;
         view.move(lastCentroid, c, factor);
         lastCentroid = c;
         lastDist = d;
      }

      private function centroid() : Point
      {
         var a:Point = touches[gA], b:Point = touches[gB];
         return new Point((a.x + b.x) / 2, (a.y + b.y) / 2);
      }

      private function distance() : Number
      {
         return Point.distance(touches[gA], touches[gB]);
      }

      private function reset(e:Event = null) : void
      {
         state = IDLE;
         touches = {};
         touchCount = 0;
         heldDown = null;
         heldTarget = null;
         view = null;
         gA = gB = -1;
      }
   }
}
