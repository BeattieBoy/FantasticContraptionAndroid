package fcshell
{
   import flash.display.DisplayObject;
   import flash.display.DisplayObjectContainer;
   import flash.system.ApplicationDomain;

   /** Static access to the running game, resolved at runtime (no compile-time dependency on game code). */
   public class GameHost
   {
      private static var gameLayer:DisplayObjectContainer;
      /** True while a shell panel covers the game: touch features then leave the level alone. */
      public static var blocked:Boolean = false;

      /**
       * The application domain holding the game's classes (the shell's own domain). Lookups
       * use this explicitly: shared shell classes may be defined by the launcher's (parent)
       * domain, where ApplicationDomain.currentDomain would not see the game.
       */
      public static var domain:ApplicationDomain = ApplicationDomain.currentDomain;

      /** The running game's profile (null in the launcher). Set by ShellBase. */
      public static var profile:GameProfile;

      public static function init(layer:DisplayObjectContainer, gameDomain:ApplicationDomain) : void
      {
         gameLayer = layer;
         domain = gameDomain;
      }

      private static function def(name:String) : Class
      {
         var d:ApplicationDomain = domain;
         return d.hasDefinition(name) ? d.getDefinition(name) as Class : null;
      }

      /** The game's root instance (per GameProfile), or null before it exists. */
      public static function get game() : DisplayObject
      {
         var p:GameProfile = profile;
         if(p == null) return null;   // launcher (no game running)
         var c:Class = def(p.rootClass);
         return c ? c[p.instanceStatic] as DisplayObject : null;
      }

      /** The Arena (Player/Editor) that currently has input focus, or null in menus/tutorials. */
      public static function get activeArena() : Object
      {
         if(blocked)
         {
            return null;
         }
         var g:DisplayObjectContainer = game as DisplayObjectContainer;
         var arenaClass:Class = def("contraption.Arena");
         var tutorialClass:Class = def("contraption.tutorials.TutorialPlayer");
         if(g == null || arenaClass == null)
         {
            return null;
         }
         // Arenas live in Contraption.menuCanvas, a direct child of the game root.
         for(var i:int = g.numChildren - 1; i >= 0; i--)
         {
            var c:DisplayObjectContainer = g.getChildAt(i) as DisplayObjectContainer;
            if(c == null)
            {
               continue;
            }
            for(var j:int = c.numChildren - 1; j >= 0; j--)
            {
               var a:Object = c.getChildAt(j);
               if(a is arenaClass && !(tutorialClass && a is tutorialClass))
               {
                  try
                  {
                     if(a.hasFocus())
                     {
                        return a;
                     }
                  }
                  catch(e:Error)
                  {
                  }
               }
            }
         }
         return null;
      }

      public static function staticOf(className:String, prop:String) : *
      {
         var c:Class = def(className);
         return c ? c[prop] : undefined;
      }
   }
}
