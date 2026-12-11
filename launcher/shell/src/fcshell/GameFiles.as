package fcshell
{
   import flash.filesystem.File;
   import flash.utils.ByteArray;

   /**
    * The player's own game files. Nothing from the games ships in the app: the launcher
    * imports them from the Steam folder (as Steam stores it) or a zip of it, checks them
    * against the known Steam versions, and copies what is needed into app storage:
    *   games/fc1/Contraption.swf
    *   games/fc2/FantasticContraption2.swf, games/fc2/music/*.mp3
    *   games/<id>/icon.png  (the game's own icon, for the launcher tile)
    * Only the SWFs are required: files marked optional (FC2's music) are imported when
    * found, and the game runs without them (MusicPlayer plays whatever tracks there are).
    */
   public class GameFiles
   {
      public static const GAMES:Array = [
         {id: "fc1", title: "Fantastic Contraption", folder: "contraption1", icon: "icons/icon_114.png", files: [
            {rel: "Contraption.swf", sha: "9404ccebd62b7fb78061ba1ca41d65bbb7ddb0edc5ffc92c307c8b7fa54ca42d"}]},
         {id: "fc2", title: "Fantastic Contraption 2", folder: "contraption2", icon: "icons/icon_114.png", files: [
            {rel: "FantasticContraption2.swf", sha: "803b9155494cc0c66af6a54be453fa7f3a402256e8855589af0040ef70dbc1ba"},
            {rel: "music/contraption3mix1.mp3", optional: true, sha: "47adba9377f4c9e027f8400bb8a80667c4df90b32d42245f7612963f2c72e514"},
            {rel: "music/contraption4mix4.mp3", optional: true, sha: "0cda1f5a6fdd3941bd316621856e5a72fffec6c85d10add280e6620296129850"},
            {rel: "music/mix1.mp3", optional: true, sha: "c9f684694b4ca8358afcbd3d1728a3445ac9e8cd43ac86346b59d815cadacb1c"},
            {rel: "music/mix2.mp3", optional: true, sha: "9a8d8fc236f0246b91a713c385c606c2fd3be1469b2dd9cfe41a9c73abb4040d"},
            {rel: "music/mix3.mp3", optional: true, sha: "0c21dc4e106819403ba9afc4814c381aaa68c7bd413a538a94e7c22bbad3de9c"},
            {rel: "music/mix4b.mp3", optional: true, sha: "2af8fdb85b37bd78bc86f025481d9664227b03395bb7899a1078096e3029276d"},
            {rel: "music/ts-2.mp3", optional: true, sha: "709cc7bf0e0c5ba9b9c9c72ae1ef64e79d9de5c6b020cb6ac3085e9d51225f8d"}]}
      ];

      public static function game(id:String) : Object
      {
         for each(var g:Object in GAMES) if(g.id == id) return g;
         return null;
      }

      public static function dir(id:String) : File
      {
         return File.applicationStorageDirectory.resolvePath("games/" + id);
      }

      public static function installed(id:String) : Boolean
      {
         for each(var f:Object in game(id).files)
         {
            if(!f.optional && !dir(id).resolvePath(f.rel).exists) return false;
         }
         return true;
      }

      public static function iconFile(id:String) : File
      {
         return dir(id).resolvePath("icon.png");
      }

      // ------------------------------------------------------------------ scanning

      /** Folders under the picked one where a game's files may sit, nearest first. */
      private static function bases(g:Object) : Array
      {
         var f:String = g.folder + "/";
         return ["", f, "Fantastic Contraption Classic/" + f, "Game Files/Fantastic Contraption Classic/" + f,
            "common/Fantastic Contraption Classic/" + f, "steamapps/common/Fantastic Contraption Classic/" + f];
      }

      /**
       * Looks for both games in a picked folder. Returns one result per game found:
       * {game, files:[{rel, data, ok}], missing:[rel], icon:ByteArray}.
       */
      public static function scanFolder(root:File) : Array
      {
         return scan(function(path:String):ByteArray
         {
            var f:File = root.resolvePath(path);
            return f.exists && !f.isDirectory ? SaveBackup.read(f) : null;
         }, function(g:Object):String
         {
            for each(var b:String in bases(g))
            {
               if(root.resolvePath(b + g.files[0].rel).exists) return b;
            }
            return searchFolder(root, g.files[0].rel, "", 4);
         });
      }

      /** Directory listing fallback (picked folder deeper than the usual layouts). */
      private static function searchFolder(dir:File, name:String, prefix:String, depth:int) : String
      {
         if(depth < 0) return null;
         var list:Array;
         try { list = dir.getDirectoryListing(); } catch(e:Error) { return null; }
         for each(var f:File in list)
         {
            if(!f.isDirectory && f.name == name) return prefix;
         }
         for each(f in list)
         {
            if(f.isDirectory)
            {
               var r:String = searchFolder(f, name, prefix + f.name + "/", depth - 1);
               if(r != null) return r;
            }
         }
         return null;
      }

      /** The same, for a zip of the folder (made by Windows, 7-Zip, etc.). */
      public static function scanZip(bytes:ByteArray) : Array
      {
         var entries:Object = {};
         for each(var e:Object in Zip.read(bytes, 300 * 1024 * 1024))
         {
            entries[String(e.name).split("\\").join("/")] = e.data;
         }
         return scan(function(path:String):ByteArray
         {
            return entries[path] as ByteArray;
         }, function(g:Object):String
         {
            var want:String = g.files[0].rel;
            var best:String = null;
            for(var name:String in entries)
            {
               if(name == want || name.substr(-want.length - 1) == "/" + want)
               {
                  var base:String = name.substr(0, name.length - want.length);
                  if(best == null || base.length < best.length) best = base;
               }
            }
            return best;
         });
      }

      private static function scan(read:Function, findBase:Function) : Array
      {
         var results:Array = [];
         for each(var g:Object in GAMES)
         {
            var base:String = findBase(g);
            if(base == null) continue;
            var r:Object = {game: g, files: [], missing: [], optionalMissing: [], icon: read(base + g.icon)};
            for each(var f:Object in g.files)
            {
               var data:ByteArray = read(base + f.rel);
               if(data == null)
               {
                  (f.optional ? r.optionalMissing : r.missing).push(f.rel);
               }
               else
               {
                  r.files.push({rel: f.rel, data: data, ok: Sha256.hex(data) == f.sha});
               }
            }
            results.push(r);
         }
         return results;
      }

      /** Optional files that weren't found and aren't already in app storage either. */
      public static function optionalAbsent(r:Object) : Array
      {
         var d:File = dir(r.game.id);
         return r.optionalMissing.filter(function(rel:String, ...a):Boolean { return !d.resolvePath(rel).exists; });
      }

      /** Files whose contents don't match the known Steam version. */
      public static function unknownFiles(r:Object) : Array
      {
         return r.files.filter(function(f:Object, ...a):Boolean { return !f.ok; }).map(function(f:Object, ...a):String { return f.rel; });
      }

      /**
       * Copies a scan result that has every required file into app storage. Files it has
       * replace any earlier copies; optional files it lacks (music) are kept from an
       * earlier import, so re-importing just a SWF doesn't take the music away.
       */
      public static function install(r:Object) : void
      {
         if(r.missing.length)
         {
            throw new Error("missing " + r.missing.join(", "));
         }
         var d:File = dir(r.game.id);
         for each(var f:Object in r.files)
         {
            SaveBackup.write(d.resolvePath(f.rel), f.data);
         }
         if(r.icon)
         {
            SaveBackup.write(iconFile(r.game.id), r.icon);
         }
      }
   }
}
