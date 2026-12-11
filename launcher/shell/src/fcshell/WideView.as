package fcshell
{
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.MovieClip;
   import flash.display.Sprite;
   import flash.display.Stage;
   import flash.events.Event;
   import flash.geom.Matrix;
   import flash.system.ApplicationDomain;
   import flash.utils.Dictionary;
   import flash.utils.getQualifiedClassName;

   /**
    * Makes FC2's levels fill screens wider than 16:9 (see Screen), without stretching them.
    * Games whose profile has no `sky` are left alone (FC1, for now).
    *
    * - Sky: FC2 draws its levels without clipping, so they already continue past the 1136x640
    *   layout, but its sky is a 1136x640 gradient drawn once on the game's root. We redraw it
    *   much wider. That also matters for input: the game listens for presses on its root,
    *   which only receives them where it has something drawn.
    *
    * - Centring: FC2's levels still work in the game's original 700x500 view (centred on
    *   350, 250: zoom, scrolling limits, the level's starting position), which sits at the left
    *   of the 1136 layout; its menus were moved to the middle (x = 218). While a level is open
    *   we move the game's root right by the same 218, so levels are centred like the menus,
    *   on any screen. Everything in the game moves together, so its own coordinates still agree.
    *
    * - HUD: the level's toolbar and graphics toggle (left), timer, piece count and level name
    *   (right) and the game's sound button are moved out to the screen edges. Pop-ups
    *   (victory, badges) stay centred.
    */
   public class WideView
   {
      private var painted:Sprite;   // the game root whose sky is already widened
      private var frame:int;
      /** HUD item -> {base: the game's own x, set: the x we gave it}. Weak: arenas come and go. */
      private var moved:Dictionary = new Dictionary(true);

      private static const LEFT:Object = {"DashboardImpl": 1, "contraption.menu::ToggleGraphicsButton": 1, "contraption.menu::MuteButton": 1};
      private static const RIGHT:Object = {"contraption.menu::TickCounter": 1, "contraption.menu::TextArea": 1, "flash.text::TextField": 1};

      /** The right edge for the shell's own buttons: the screen's, if the game fills it. */
      public static function get hudRight() : Number
      {
         return ShellBase.profile != null && ShellBase.profile.sky != null ? Screen.right : Screen.W;
      }

      public function WideView(stage:Stage)
      {
         if(ShellBase.profile.sky == null)
         {
            return;
         }
         Hooks.on(stage, Event.ENTER_FRAME, function(e:Event):void { apply(++frame % 6 == 0); });
         Hooks.on(Screen.events, Event.RESIZE, function(e:Event):void
         {
            painted = null;
            apply(true);
         });
      }

      private function apply(full:Boolean) : void
      {
         var game:Sprite = GameHost.game as Sprite;
         if(game == null)
         {
            return;
         }
         if(game != painted)
         {
            painted = game;
            paintSky(game);
         }
         // Every frame: a level opening or closing must not show a frame in the wrong place.
         hideParkedCurtain(game);
         var arena:DisplayObjectContainer = levelArena(game);
         var shift:Number = arena ? (Screen.W - ShellBase.profile.viewW) / 2 : 0;
         if(game.x != shift)
         {
            game.x = shift;
            full = true;
         }
         if(full)
         {
            anchor(game, game.x);
            if(arena != null)
            {
               anchor(arena, game.x + arena.x);
            }
         }
      }

      /**
       * FC2's scene change (BubbleSceneChange, in menuCanvas) often stays in the scene after it
       * has run, stopped at frame 1 with its bubbles parked just outside the 1136x640 layout.
       * On a wider screen they would be visible (and block presses), so hide it while parked.
       */
      private static function hideParkedCurtain(game:DisplayObjectContainer) : void
      {
         var canvas:DisplayObjectContainer = game.numChildren > 0 ? game.getChildAt(0) as DisplayObjectContainer : null;
         for(var i:int = 0; canvas && i < canvas.numChildren; i++)
         {
            var mc:MovieClip = canvas.getChildAt(i) as MovieClip;
            if(mc != null && getQualifiedClassName(mc) == "BubbleSceneChange")
            {
               mc.visible = mc.isPlaying || mc.currentFrame != 1;
            }
         }
      }

      /** The open level (or tutorial), focused or not: a direct child of the game's menuCanvas. */
      private static function levelArena(game:DisplayObjectContainer) : DisplayObjectContainer
      {
         var d:ApplicationDomain = GameHost.domain;
         var arenaClass:Class = d.hasDefinition("contraption.Arena") ? d.getDefinition("contraption.Arena") as Class : null;
         if(arenaClass == null)
         {
            return null;
         }
         for(var i:int = game.numChildren - 1; i >= 0; i--)
         {
            var c:DisplayObjectContainer = game.getChildAt(i) as DisplayObjectContainer;
            for(var j:int = c ? c.numChildren - 1 : -1; j >= 0; j--)
            {
               var a:DisplayObject = c.getChildAt(j);
               if(a is arenaClass && a.visible)
               {
                  return a as DisplayObjectContainer;
               }
            }
         }
         return null;
      }

      /** The game's own sky (Contraption's constructor), extended far beyond the screen edges. */
      private static function paintSky(game:Sprite) : void
      {
         var m:Matrix = new Matrix();
         m.createGradientBox(Screen.W, Screen.H, Math.PI / 2, 0, 0);
         game.graphics.clear();
         game.graphics.beginGradientFill("linear", ShellBase.profile.sky, [1, 1], [0, 255], m);
         // Wide enough for the screen whatever the game's root shift.
         game.graphics.drawRect(Screen.left - Screen.W, Screen.top, Screen.right - Screen.left + 2 * Screen.W, Screen.bottom - Screen.top);
         game.graphics.endFill();
      }

      /**
       * Moves the known HUD items among `parent`'s children out to the screen edges.
       * `offset`: where `parent`'s x = 0 is in layout coordinates.
       */
      private function anchor(parent:DisplayObjectContainer, offset:Number) : void
      {
         for(var i:int = 0; i < parent.numChildren; i++)
         {
            var d:DisplayObject = parent.getChildAt(i);
            var name:String = getQualifiedClassName(d);
            var left:Boolean = LEFT[name] != null;
            if(!left && RIGHT[name] == null)
            {
               continue;
            }
            var m:Object = moved[d];
            if(m == null || d.x != m.set)
            {
               m = moved[d] = {base: d.x};   // new, or the game has placed it again
            }
            // Right-hand text fields only (the arena also has empty debug fields at 0, 0).
            if(!left && m.base < Screen.W / 2)
            {
               continue;
            }
            // The game laid these out for a 1136 screen with its root at x = 0.
            d.x = m.base - offset + (left ? Screen.left : Screen.right - Screen.W);
            m.set = d.x;   // as stored (x is kept in twentieths of a pixel)
         }
      }
   }
}
