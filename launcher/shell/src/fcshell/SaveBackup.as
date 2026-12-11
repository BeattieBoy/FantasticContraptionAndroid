package fcshell
{
   import flash.filesystem.File;
   import flash.filesystem.FileMode;
   import flash.filesystem.FileStream;
   import flash.net.SharedObject;
   import flash.utils.ByteArray;

   /**
    * Export / import of every save (the AIR SharedObject store, "#SharedObjects"):
    * the game's login, settings, locally saved levels and designs, and downloaded levels.
    *
    * Zip layout:  <GameProfile.saveFolderName>/#SharedObjects/...  + fc-saves.txt
    * This matches the desktop (Steam) AIR layout under
    *   %APPDATA%\<GameProfile.steamAppId>\Local Store\#SharedObjects
    * Import accepts any zip whose files sit somewhere under a "#SharedObjects/" folder.
    *
    * Import never touches live saves: the game holds its SharedObjects in memory and
    * rewrites them on exit. The zip is staged as a pending import, the app closes, and
    * applyPendingImport() runs at the next launch before anything opens a SharedObject.
    * The saves being replaced are zipped to fcshell-backups/ first (undo).
    */
   public class SaveBackup
   {
      public static const MARKER:String = "#SharedObjects/";
      private static const FOLDER:String = "FantasticContraption-saves";
      private static const LOCATOR:String = "fcshell_locator";
      private static const KEEP_BACKUPS:int = 5;

      private static function storage(path:String) : File
      {
         return File.applicationStorageDirectory.resolvePath(path);
      }

      private static function get pendingFile() : File
      {
         return storage("fcshell-pending-import.zip");
      }

      private static function get backupDir() : File
      {
         return storage("fcshell-backups");
      }

      /** The folder AIR keeps SharedObjects in, found by writing a marker object and locating its file. */
      public static function soDir() : File
      {
         var so:SharedObject = SharedObject.getLocal(LOCATOR, "/");
         so.data.t = new Date().time;
         so.flush();
         var guess:File = storage("#SharedObjects");
         if(guess.resolvePath(LOCATOR + ".sol").exists)
         {
            return guess;
         }
         var found:File = search(File.applicationStorageDirectory.parent, 5);
         if(found == null)
         {
            throw new Error("could not locate the save folder");
         }
         Log.write("SharedObjects found at " + found.nativePath);
         return found;
      }

      private static function search(dir:File, depth:int) : File
      {
         if(dir == null || !dir.exists || !dir.isDirectory || depth < 0)
         {
            return null;
         }
         if(dir.resolvePath(LOCATOR + ".sol").exists && dir.name == "#SharedObjects")
         {
            return dir;
         }
         for each(var c:File in dir.getDirectoryListing())
         {
            if(c.isDirectory)
            {
               var r:File = search(c, depth - 1);
               if(r)
               {
                  return r;
               }
            }
         }
         return null;
      }

      // ------------------------------------------------------------------ export

      /** All current saves (both games) as a zip. */
      public static function exportZip() : ByteArray
      {
         var root:File = soDir();
         var zip:Zip = new Zip();
         var files:Array = [];
         collect(root, root, files);
         for each(var f:Object in files)
         {
            zip.add(FOLDER + "/" + MARKER + f.rel, read(f.file));
         }
         var info:ByteArray = new ByteArray();
         var nl:String = "\r\n";
         info.writeUTFBytes("Fantastic Contraption saves (both games)" + nl +
            "Exported " + new Date().toString() + nl +
            files.length + " files. Import this zip from a game's Backup menu." + nl + nl +
            "Desktop (Steam): copy the files into %APPDATA%\\<game>\\Local Store\\#SharedObjects\\" + nl +
            "  Fantastic Contraption:   com.northwaygames.FantasticContraption1  (Contraption.swf, contraption_*)" + nl +
            "  Fantastic Contraption 2: com.northwaygames.FantasticContraption2  (FantasticContraption2.swf, contraption2_*)" + nl);
         zip.add(FOLDER + "/fc-saves.txt", info);
         return zip.toBytes();
      }

      /** Which game a save file belongs to: "fc1", "fc2", or null (launcher/other). */
      public static function gameOf(rel:String) : String
      {
         var top:String = rel.split("/")[0];
         if(top == "FantasticContraption2.swf" || top.indexOf("contraption2_") == 0 || top == "fcshell_settings_fc2.sol")
         {
            return "fc2";
         }
         if(top == "Contraption.swf" || top.indexOf("contraption_") == 0 || top == "fcshell_settings.sol" || top == "fcshell_offline_levels.sol")
         {
            return "fc1";
         }
         return null;
      }

      /** Games present in a backup, e.g. ["fc1", "fc2"]. */
      public static function gamesIn(saves:Array) : Array
      {
         var out:Array = [];
         for each(var s:Object in saves)
         {
            var g:String = gameOf(s.rel);
            if(g && out.indexOf(g) < 0) out.push(g);
         }
         return out.sort();
      }

      private static function collect(root:File, dir:File, out:Array) : void
      {
         for each(var f:File in dir.getDirectoryListing())
         {
            if(f.isDirectory)
            {
               collect(root, f, out);
            }
            else if(f.extension == "sol" && f.name != LOCATOR + ".sol")
            {
               out.push({file: f, rel: root.getRelativePath(f)});
            }
         }
      }

      // ------------------------------------------------------------------ import

      /**
       * Checks a backup zip and returns its save files as [{rel, data}] (paths relative to
       * #SharedObjects). Throws with a readable message if it isn't a usable backup.
       */
      public static function inspect(zipBytes:ByteArray) : Array
      {
         var saves:Array = [];
         for each(var e:Object in Zip.read(zipBytes))
         {
            var name:String = String(e.name).split("\\").join("/");
            var i:int = name.indexOf(MARKER);
            if(i < 0)
            {
               continue;
            }
            var rel:String = name.substr(i + MARKER.length);
            if(rel.substr(-4).toLowerCase() != ".sol" || !safe(rel) || rel == LOCATOR + ".sol")
            {
               continue;
            }
            saves.push({rel: rel, data: e.data});
         }
         if(gamesIn(saves).length == 0)
         {
            throw new Error("this zip doesn't contain Fantastic Contraption saves");
         }
         return saves;
      }

      private static function safe(rel:String) : Boolean
      {
         if(rel.length == 0 || rel.charAt(0) == "/" || rel.indexOf(":") >= 0)
         {
            return false;
         }
         for each(var part:String in rel.split("/"))
         {
            if(part == "" || part == "." || part == "..")
            {
               return false;
            }
         }
         return true;
      }

      /** Validates and stages a backup to replace all saves at the next launch. Returns the file count. */
      public static function stageImport(zipBytes:ByteArray) : int
      {
         var n:int = inspect(zipBytes).length;
         write(pendingFile, zipBytes);
         return n;
      }

      public static function get hasPendingImport() : Boolean
      {
         return pendingFile.exists;
      }

      public static function cancelPendingImport() : void
      {
         if(pendingFile.exists)
         {
            pendingFile.deleteFile();
         }
      }

      /**
       * Call first thing at startup, before the game loads. Returns a message for the
       * player if an import was applied (or failed), else null.
       */
      public static function applyPendingImport() : String
      {
         if(!pendingFile.exists)
         {
            return null;
         }
         var bytes:ByteArray = read(pendingFile);
         pendingFile.deleteFile();
         return applyImport(bytes);
      }

      /**
       * Replaces the saves of the game(s) in the backup now (keeping an undo copy). Only safe
       * when no game has run in this app session: a game keeps its saves in memory and
       * rewrites them later. Returns a message for the player.
       */
      public static function applyImport(bytes:ByteArray) : String
      {
         try
         {
            var saves:Array = inspect(bytes);
            var root:File = soDir();
            // Undo copy of what is being replaced.
            backupDir.createDirectory();
            write(backupDir.resolvePath("before-import-" + stamp() + ".zip"), exportZip());
            pruneBackups();
            // Replace the saves of the game(s) in the backup; any other game's saves stay.
            var games:Array = gamesIn(saves);
            var existing:Array = [];
            collect(root, root, existing);
            for each(var old:Object in existing)
            {
               if(games.indexOf(gameOf(old.rel)) >= 0) File(old.file).deleteFile();
            }
            for each(var s:Object in saves)
            {
               if(games.indexOf(gameOf(s.rel)) >= 0) write(root.resolvePath(s.rel), s.data);
            }
            Log.write("imported " + saves.length + " save files");
            return "Saves restored (" + games.map(function(g:String, ...a):String {
               return g == "fc1" ? "Fantastic Contraption" : "Fantastic Contraption 2"; }).join(" and ") + ").";
         }
         catch(e:Error)
         {
            Log.write("import failed: " + e.getStackTrace());
            return "Import failed: " + e.message + ". Your saves were not changed.";
         }
         return null;
      }

      // ------------------------------------------------------------------ undo

      /** Newest automatic pre-import backup, or null. */
      public static function get latestAutoBackup() : File
      {
         if(!backupDir.exists)
         {
            return null;
         }
         var list:Array = backupDir.getDirectoryListing().filter(function(f:File, ...a):Boolean { return f.extension == "zip"; });
         list.sortOn("name", Array.DESCENDING);
         return list.length ? list[0] : null;
      }

      private static function pruneBackups() : void
      {
         var list:Array = backupDir.getDirectoryListing().filter(function(f:File, ...a):Boolean { return f.extension == "zip"; });
         list.sortOn("name", Array.DESCENDING);
         for(var i:int = KEEP_BACKUPS; i < list.length; i++)
         {
            File(list[i]).deleteFile();
         }
      }

      // ------------------------------------------------------------------ helpers

      public static function stamp() : String
      {
         var d:Date = new Date();
         return d.fullYear + "-" + two(d.month + 1) + "-" + two(d.date) + "_" + two(d.hours) + two(d.minutes) + two(d.seconds);
      }

      private static function two(n:int) : String
      {
         return n < 10 ? "0" + n : String(n);
      }

      public static function read(f:File) : ByteArray
      {
         var b:ByteArray = new ByteArray();
         var fs:FileStream = new FileStream();
         fs.open(f, FileMode.READ);
         fs.readBytes(b);
         fs.close();
         return b;
      }

      public static function write(f:File, b:ByteArray) : void
      {
         var fs:FileStream = new FileStream();
         fs.open(f, FileMode.WRITE);
         fs.writeBytes(b);
         fs.close();
      }
   }
}
