package fcshell
{
   import flash.events.Event;
   import flash.events.IOErrorEvent;
   import flash.events.SecurityErrorEvent;
   import flash.net.SharedObject;
   import flash.net.URLLoader;
   import flash.net.URLRequest;
   import flash.net.URLRequestMethod;
   import flash.net.URLVariables;
   import flash.utils.ByteArray;

   /**
    * Offline copies of online player levels.
    *
    * A downloaded level is stored exactly as the server returned it, in the game's own
    * local-level slot format (SharedObject "contraption_level_<slot>", path "/",
    * data.xml = compressed AMF XML), at slot SLOT_BASE + levelId. The game's own
    * "My Levels" list only covers slots 1000-1500 via its index, so downloads never
    * appear there and can't be confused with (or re-uploaded as) the player's levels.
    *
    * Playing: Contraption.loadLevel(-slot) -> Arena.loadBlocks -> SaveManagerLocal.loadObject
    * -> loadRetrievedLevelFromXML, which takes levelId from the stored XML, so the level
    * keeps its real online id (ratings/solutions behave as for the online copy).
    *
    * Our own index (SharedObject "fcshell_offline_levels", path "/") lists what is saved.
    */
   public class OfflineLevels
   {
      public static const SLOT_BASE:int = 100000000;
      public static const SERVER:String = "http://www.fantasticcontraption.com/retrieveLevel.php";

      private static const INDEX:String = "fcshell_offline_levels";

      /** Saved levels: [{id:int, name:String, author:String, saved:Number}], sorted by name. */
      public static function list() : Array
      {
         var a:Array = index().data.levels as Array;
         a = a ? a.concat() : [];
         a.sortOn("name", Array.CASEINSENSITIVE);
         return a;
      }

      public static function has(id:int) : Boolean
      {
         return find(id) >= 0;
      }

      /** Downloads level `id` and stores it. done(ok:Boolean, message:String). */
      public static function download(id:int, author:String, done:Function) : void
      {
         var req:URLRequest = new URLRequest(SERVER);
         var vars:URLVariables = new URLVariables();
         vars.id = id;                       // same request the game makes
         req.data = vars;
         req.method = URLRequestMethod.POST;
         var loader:URLLoader = new URLLoader();
         loader.addEventListener(Event.COMPLETE, function(e:Event):void
         {
            var ok:Boolean = false, msg:String;
            try
            {
               store(id, new XML(loader.data), author);
               ok = true;
               msg = "Saved for offline play";
            }
            catch(err:Error)
            {
               Log.write("offline store " + id + " failed: " + err.message);
               msg = "Couldn't save: " + err.message;
            }
            done(ok, msg);
         });
         var fail:Function = function(e:Event):void
         {
            done(false, "No connection to the level server");
         };
         loader.addEventListener(IOErrorEvent.IO_ERROR, fail);
         loader.addEventListener(SecurityErrorEvent.SECURITY_ERROR, fail);
         loader.load(req);
      }

      public static function store(id:int, xml:XML, author:String) : void
      {
         if(xml.localName() != "retrieveLevel" || int(xml.levelId) != id || xml.level.length() == 0 || xml.level[0].children().length() == 0)
         {
            throw new Error("server returned no level " + id);
         }
         var so:SharedObject = slotObject(id);
         var bytes:ByteArray = new ByteArray();
         bytes.writeObject(xml);
         bytes.compress();
         so.data.xml = bytes;
         so.data.timestamp = new Date().time;
         so.flush();

         // Prove the game itself can read it back before we list it.
         var check:XML = GameHost.staticOf("contraption.SaveManagerLocal", "loadObject")(slot(id), true, false);
         if(check == null || int(check.levelId) != id)
         {
            so.clear();
            throw new Error("stored level could not be read back");
         }

         var levels:Array = (index().data.levels as Array) || [];
         var i:int = find(id);
         if(i >= 0)
         {
            levels.splice(i, 1);
         }
         levels.push({id: id, name: String(xml.name) || ("Level " + id), author: author || "", saved: new Date().time});
         index().data.levels = levels;
         index().flush();
      }

      public static function remove(id:int) : void
      {
         slotObject(id).clear();
         var levels:Array = index().data.levels as Array;
         var i:int = find(id);
         if(levels && i >= 0)
         {
            levels.splice(i, 1);
            index().data.levels = levels;
            index().flush();
         }
      }

      /** Opens the saved copy in the game (works with no network). */
      public static function play(id:int) : void
      {
         Object(GameHost.game).loadLevel(-slot(id));
      }

      public static function slot(id:int) : int
      {
         return SLOT_BASE + id;
      }

      private static function slotObject(id:int) : SharedObject
      {
         return SharedObject.getLocal("contraption_level_" + slot(id), "/");
      }

      private static function index() : SharedObject
      {
         return SharedObject.getLocal(INDEX, "/");
      }

      private static function find(id:int) : int
      {
         var levels:Array = index().data.levels as Array;
         if(levels)
         {
            for(var i:int = 0; i < levels.length; i++)
            {
               if(levels[i].id == id)
               {
                  return i;
               }
            }
         }
         return -1;
      }
   }
}
