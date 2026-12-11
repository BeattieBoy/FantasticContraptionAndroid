package fcshell
{
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.GraphicsSolidFill;
   import flash.display.IGraphicsData;
   import flash.display.MovieClip;
   import flash.display.Sprite;
   import flash.display.Stage;
   import flash.events.Event;
   import flash.geom.Matrix;
   import flash.geom.Rectangle;
   import flash.system.ApplicationDomain;
   import flash.utils.Dictionary;
   import flash.utils.getQualifiedClassName;

   /**
    * Makes the games' levels fill screens wider than 16:9 (see Screen), without stretching
    * them. Games whose profile has no `sky` are left alone.
    *
    * - Sky: both games' sky is a 1136x640 fill drawn once on the game's root. We redraw it
    *   much wider. That also matters for input: the games listen for presses on their root,
    *   which only receives them where it has something drawn.
    *
    * - Clipping: FC1 masks its root to 1136x640 (Contraption(): mask = a 1136x640 sprite).
    *   While a level is open we widen that mask to the screen; menus stay clipped, as their art
    *   is unfinished outside 1136x640. FC2 doesn't clip.
    *
    * - Centring (FC2; FC1's levels are already centred on the 1136 layout): FC2's levels still work in the game's original 700x500 view (centred on
    *   350, 250: zoom, scrolling limits, the level's starting position), which sits at the left
    *   of the 1136 layout; its menus were moved to the middle (x = 218). While a level is open
    *   we move the game's root right by the same 218, so levels are centred like the menus,
    *   on any screen. Everything in the game moves together, so its own coordinates still agree.
    *
    * - Settings.fullScreen off: none of the above; the game is clipped to its 1136x640 picture
    *   (FC2 with a scrollRect on its root) and ShellBase paints its sky in the bars beside it.
    *
    * - Pop-ups: the games' modal boxes (level intro, level complete...) and "Working..." overlay
    *   dim (or block) the game with a 1136x640 rectangle at the game's origin, which would leave
    *   the strips (and, with the centring shift, the left of the screen) undimmed and tappable.
    *   We add the same fill well beyond both sides.
    *
    * - HUD: the level's toolbar and graphics toggle (left), timer, piece count and level name
    *   (right) and the game's sound button are moved out to the screen edges. Pop-ups
    *   (victory, badges) stay centred.
    */
   public class WideView
   {
      private var painted:Sprite;   // the game root whose sky is already widened
      private var maskWide:int = -1; // FC1 mask state: -1 unknown, 0 1136x640, 1 whole screen
      private var frame:int;
      /** HUD item -> {base: the game's own x, set: the x we gave it}. Weak: arenas come and go. */
      private var moved:Dictionary = new Dictionary(true);
      /** Pop-ups whose dimmer is already widened. */
      private var dimmed:Dictionary = new Dictionary(true);

      private static const LEFT:Object = {"DashboardImpl": 1, "contraption.menu::ToggleGraphicsButton": 1, "contraption.menu::MuteButton": 1};
      private static const RIGHT:Object = {"contraption.menu::TickCounter": 1, "contraption.menu::PieceCounter": 1, "contraption.menu::TextArea": 1, "flash.text::TextField": 1};

      /** Levels fill wide screens: the game supports it and the player hasn't turned it off. */
      public static function get enabled() : Boolean
      {
         return ShellBase.profile != null && ShellBase.profile.sky != null && Settings.fullScreen;
      }

      /** The right edge for the shell's own buttons: the screen's, if the game fills it. */
      public static function get hudRight() : Number
      {
         return enabled ? Screen.right : Screen.W;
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
         Hooks.on(Settings.events, Event.CHANGE, function(e:Event):void { apply(true); });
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
            maskWide = -1;
            paintSky(game);
         }
         // Every frame: a level opening or closing must not show a frame in the wrong place.
         hideParkedCurtain(game);
         widenDimmers(game);
         var on:Boolean = enabled;
         var arena:DisplayObjectContainer = levelArena(game);
         // Full screen off: clip the game to its own 1136x640. FC1 has its own mask for that
         // (set below); a scrollRect on top of it breaks FC1's drawing, so only for FC2.
         var clip:Boolean = !on && game.mask == null;
         if(clip == (game.scrollRect == null))
         {
            game.scrollRect = clip ? new Rectangle(0, 0, Screen.W, Screen.H) : null;
         }
         var inLevel:Boolean = on && arena != null;
         var wide:int = inLevel ? 1 : 0;
         if(wide != maskWide)
         {
            maskWide = wide;
            paintMask(game, wide == 1);
         }
         var shift:Number = inLevel ? (Screen.W - ShellBase.profile.viewW) / 2 : 0;
         if(game.x != shift)
         {
            game.x = shift;
            full = true;
         }
         if(full)
         {
            // The sound button on the game's root: at the screen edge in levels only (FC1's
            // menus are clipped to 1136x640, which would hide it).
            anchor(game, game.x, inLevel);
            if(arena != null)
            {
               anchor(arena, game.x + arena.x, inLevel);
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

      /** Extends new pop-ups' 1136x640 dimmers (see the class comment). */
      private function widenDimmers(game:DisplayObjectContainer) : void
      {
         var d:ApplicationDomain = GameHost.domain;
         var modalClass:Class = d.hasDefinition("contraption.menu.ModalMenu") ? d.getDefinition("contraption.menu.ModalMenu") as Class : null;
         var spinnerClass:Class = d.hasDefinition("contraption.menu.Spinner") ? d.getDefinition("contraption.menu.Spinner") as Class : null;
         var canvas:DisplayObjectContainer = game.numChildren > 0 ? game.getChildAt(0) as DisplayObjectContainer : null;
         for(var i:int = 0; canvas && i < canvas.numChildren; i++)
         {
            var s:Sprite = canvas.getChildAt(i) as Sprite;
            if(s == null || dimmed[s] || !((modalClass && s is modalClass) || (spinnerClass && s is spinnerClass)))
            {
               continue;
            }
            dimmed[s] = true;
            // The dimmer is the first fill in its graphics (white at 40%, or invisible).
            var fill:GraphicsSolidFill = null;
            for each(var g:IGraphicsData in s.graphics.readGraphicsData(false))
            {
               fill = g as GraphicsSolidFill;
               if(fill) break;
            }
            if(fill == null)
            {
               continue;
            }
            // Generous: covers the screen whatever the game root's shift.
            s.graphics.beginFill(fill.color, fill.alpha);
            s.graphics.drawRect(-3 * Screen.W, -Screen.H, 3 * Screen.W, 3 * Screen.H);
            s.graphics.drawRect(Screen.W, -Screen.H, 3 * Screen.W, 3 * Screen.H);
            s.graphics.endFill();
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

      /** FC1's mask (a sprite on its root): the whole screen, or the game's own 1136x640. */
      private static function paintMask(game:Sprite, wide:Boolean) : void
      {
         var mask:Sprite = game.mask as Sprite;
         if(mask == null)
         {
            return;
         }
         mask.graphics.clear();
         mask.graphics.beginFill(0);
         if(wide)
         {
            mask.graphics.drawRect(Screen.left - Screen.W, Screen.top, Screen.right - Screen.left + 2 * Screen.W, Screen.bottom - Screen.top);
         }
         else
         {
            mask.graphics.drawRect(0, 0, Screen.W, Screen.H);
         }
         mask.graphics.endFill();
      }

      /**
       * Moves the known HUD items among `parent`'s children out to the screen edges.
       * `offset`: where `parent`'s x = 0 is in layout coordinates. `toEdges` false puts them
       * back where the game had them.
       */
      private function anchor(parent:DisplayObjectContainer, offset:Number, toEdges:Boolean) : void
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
            d.x = toEdges ? m.base - offset + (left ? Screen.left : Screen.right - Screen.W) : m.base;
            m.set = d.x;   // as stored (x is kept in twentieths of a pixel)
         }
      }
   }
}
