package fcshell
{
   import fcshell.ui.IconButton;
   import fcshell.ui.UI;
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.display.Sprite;
   import flash.events.Event;
   import flash.events.MouseEvent;
   import flash.text.TextField;
   import flash.utils.Dictionary;
   import flash.utils.getQualifiedClassName;

   /**
    * Adds the shell's controls to the game's menus (they are rebuilt by the game, so we
    * re-check a few times a second; nothing is scanned while a level is being played):
    *  - a download/delete button beside every online level row (Play button with levelId > 0)
    *  - an "Offline Levels" button on the main menu
    */
   public class MenuDecorator
   {
      private var overlay:Sprite;
      private var frame:int = 0;
      private var rowButtons:Dictionary = new Dictionary(true);   // PlayLevelSmallButton -> OfflineRowButton
      private var decoratedMenus:Dictionary = new Dictionary(true);
      private var panel:Sprite;   // the open OfflineMenu / BackupMenu, if any

      public function MenuDecorator(overlay:Sprite)
      {
         this.overlay = overlay;
         Hooks.on(overlay, Event.ENTER_FRAME, onFrame);
      }

      private var gear:IconButton;

      public function get menuOpen() : Boolean
      {
         return panel != null && panel.parent != null;
      }


      public function openSettings() : void
      {
         open(new SettingsMenu());
      }

      public function openMenu() : void
      {
         open(new OfflineMenu());
      }


      private function open(p:Sprite) : void
      {
         if(menuOpen)
         {
            return;
         }
         panel = p;
         GameHost.blocked = true;
         panel.addEventListener(Event.REMOVED_FROM_STAGE, function(e:Event):void { GameHost.blocked = false; scan(); });
         overlay.addChild(panel);
      }

      public function closeMenu() : void
      {
         if(menuOpen)
         {
            Object(panel).close();
         }
      }

      private function onFrame(e:Event) : void
      {
         updateGear();
         if(++frame % 8 == 0)
         {
            scan();
         }
      }

      private function scan() : void
      {
         var game:DisplayObjectContainer = GameHost.game as DisplayObjectContainer;
         if(game == null || game.stage == null || GameHost.activeArena != null)
         {
            return;
         }
         try
         {
            visit(game, 0);
         }
         catch(err:Error)
         {
            Log.write("MenuDecorator: " + err.getStackTrace());
         }
      }

      private function visit(c:DisplayObjectContainer, depth:int) : void
      {
         for(var i:int = 0; i < c.numChildren; i++)
         {
            var d:DisplayObject = c.getChildAt(i);
            if(!d.visible)
            {
               continue;
            }
            var n:String = getQualifiedClassName(d);
            if(n == "PlayLevelSmallButton" && ShellBase.profile.offlineDownloads)
            {
               decorateRow(d);
               continue;
            }
            if(n == "contraption.menu::MainMenu")
            {
               decorateMainMenu(d as DisplayObjectContainer);
            }
            if(n == "contraption::Player" || n == "contraption::Editor" || n.indexOf("Arena") >= 0)
            {
               continue;   // levels can be large; nothing to decorate inside them
            }
            if(depth < 8 && d is DisplayObjectContainer && !(d is OfflineRowButton))
            {
               visit(d as DisplayObjectContainer, depth + 1);
            }
         }
      }

      private function decorateRow(play:DisplayObject) : void
      {
         var levelId:int = Object(play).levelId;
         var bg:DisplayObjectContainer = play.parent;
         // Online rows only (local saves use negative ids), in the game's standard row background.
         if(levelId <= 0 || getQualifiedClassName(bg) != "SavedLevelBackground")
         {
            return;
         }
         var existing:OfflineRowButton = rowButtons[play];
         if(existing)
         {
            existing.refresh();
            return;
         }
         var b:OfflineRowButton = new OfflineRowButton(levelId, authorOf(bg), overlay);
         // The row background is masked to its pill shape, so attach to the row itself,
         // just right of the pill, level with Play/Link.
         var row:DisplayObjectContainer = bg.parent;
         b.x = bg.x + (play.x + 110) * bg.scaleX;
         b.y = bg.y + play.y * bg.scaleY;
         row.addChild(b);
         rowButtons[play] = b;
      }

      /** The row's author link (a LinkButton, which is a TextField), if any. */
      private function authorOf(bg:DisplayObjectContainer) : String
      {
         for(var i:int = 0; i < bg.numChildren; i++)
         {
            var c:DisplayObject = bg.getChildAt(i);
            if(c is TextField && getQualifiedClassName(c).indexOf("LinkButton") >= 0)
            {
               return TextField(c).text;
            }
         }
         return "";
      }

      private function decorateMainMenu(mainMenu:DisplayObjectContainer) : void
      {
         if(decoratedMenus[mainMenu])
         {
            return;
         }
         decoratedMenus[mainMenu] = true;
         // Below the game's Sign In / New User buttons (y = 100, 160).
         var p:GameProfile = ShellBase.profile;
         var y:int = p.menuButtonY;
         if(p.offlineDownloads)
         {
            addMenuButton(mainMenu, "Downloads", "fcshellOfflineMenuButton", p.menuButtonX, y, openMenu);
            y += p.menuButtonGap;
         }
         if(p.settings)
         {
            addMenuButton(mainMenu, "Settings", "fcshellSettingsMenuButton", p.menuButtonX, y, openSettings);
            y += p.menuButtonGap;
         }
         // Back to the launcher's game selection (saves are backed up from there too).
         addMenuButton(mainMenu, "Quit", "fcshellQuitButton", p.menuButtonX, y, ShellBase.quit);
      }

      /** Gear button at the top right while a level is open, so settings can be tried in place. */
      private function updateGear() : void
      {
         if(!ShellBase.profile.settings)
         {
            return;
         }
         if(gear == null)
         {
            gear = new IconButton(IconButton.GEAR, UndoHistory.SIZE);
            gear.name = "fcshellGear";
            gear.x = WideView.hudRight - UndoHistory.SIZE - UndoHistory.EDGE;
            // Below the undo/redo buttons when they are present.
            gear.y = ShellBase.profile.undo ? UndoHistory.BOTTOM : UndoHistory.EDGE;
            gear.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { openSettings(); });
            gear.addEventListener(MouseEvent.MOUSE_DOWN, function(e:MouseEvent):void { e.stopPropagation(); });
            overlay.addChildAt(gear, 0);
         }
         gear.x = WideView.hudRight - UndoHistory.SIZE - UndoHistory.EDGE;
         gear.visible = !menuOpen && GameHost.activeArena != null;
      }

      private function addMenuButton(menu:DisplayObjectContainer, label:String, name:String, x:int, y:int, action:Function) : void
      {
         var b:DisplayObject = UI.gameButton(label);
         b.name = name;
         b.x = x;
         b.y = y;
         b.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { action(); });
         menu.addChild(b);
      }
   }
}
