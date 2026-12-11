package fcshell
{
   import flash.utils.ByteArray;
   import flash.utils.CompressionAlgorithm;
   import flash.utils.Endian;

   /**
    * Minimal ZIP writer/reader (stored + deflate, no zip64/encryption).
    * Compatible with zips made by Windows Explorer, 7-Zip, Python, Android file managers.
    */
   public class Zip
   {
      private static var crcTable:Vector.<uint>;

      private var entries:Array = [];   // {name:String, data:ByteArray}

      public function add(name:String, data:ByteArray) : void
      {
         entries.push({name: name, data: data});
      }

      public function toBytes() : ByteArray
      {
         var out:ByteArray = le();
         var central:ByteArray = le();
         var d:Date = new Date();
         var dosTime:int = (d.hours << 11) | (d.minutes << 5) | int(d.seconds / 2);
         var dosDate:int = ((d.fullYear - 1980) << 9) | ((d.month + 1) << 5) | d.date;
         for each(var e:Object in entries)
         {
            var name:ByteArray = le();
            name.writeUTFBytes(e.name);
            var raw:ByteArray = e.data;
            var crc:uint = crc32(raw);
            var packed:ByteArray = new ByteArray();
            packed.writeBytes(raw);
            packed.compress(CompressionAlgorithm.DEFLATE);
            var offset:uint = out.position;

            out.writeUnsignedInt(0x04034B50);
            out.writeShort(20);            // version needed
            out.writeShort(0x0800);        // UTF-8 names
            out.writeShort(8);             // deflate
            out.writeShort(dosTime);
            out.writeShort(dosDate);
            out.writeUnsignedInt(crc);
            out.writeUnsignedInt(packed.length);
            out.writeUnsignedInt(raw.length);
            out.writeShort(name.length);
            out.writeShort(0);
            out.writeBytes(name);
            out.writeBytes(packed);

            central.writeUnsignedInt(0x02014B50);
            central.writeShort(20);        // version made by
            central.writeShort(20);
            central.writeShort(0x0800);
            central.writeShort(8);
            central.writeShort(dosTime);
            central.writeShort(dosDate);
            central.writeUnsignedInt(crc);
            central.writeUnsignedInt(packed.length);
            central.writeUnsignedInt(raw.length);
            central.writeShort(name.length);
            central.writeShort(0);         // extra
            central.writeShort(0);         // comment
            central.writeShort(0);         // disk
            central.writeShort(0);         // internal attrs
            central.writeUnsignedInt(0);   // external attrs
            central.writeUnsignedInt(offset);
            central.writeBytes(name);
         }
         var cdOffset:uint = out.position;
         out.writeBytes(central);
         out.writeUnsignedInt(0x06054B50);
         out.writeShort(0);
         out.writeShort(0);
         out.writeShort(entries.length);
         out.writeShort(entries.length);
         out.writeUnsignedInt(central.length);
         out.writeUnsignedInt(cdOffset);
         out.writeShort(0);
         out.position = 0;
         return out;
      }

      /** Returns [{name:String, data:ByteArray}] for every file entry. Throws on corrupt/unsupported zips. */
      public static function read(bytes:ByteArray, maxTotal:uint = 200 * 1024 * 1024) : Array
      {
         var b:ByteArray = le();
         b.writeBytes(bytes);
         // End of central directory: scan back over a possible comment.
         var eocd:int = -1;
         for(var p:int = b.length - 22; p >= Math.max(0, b.length - 22 - 65535); p--)
         {
            b.position = p;
            if(b.readUnsignedInt() == 0x06054B50)
            {
               eocd = p;
               break;
            }
         }
         if(eocd < 0)
         {
            throw new Error("not a zip file");
         }
         b.position = eocd + 10;
         var count:int = b.readUnsignedShort();
         b.position = eocd + 16;
         var cd:uint = b.readUnsignedInt();
         var result:Array = [];
         var total:uint = 0;
         b.position = cd;
         for(var i:int = 0; i < count; i++)
         {
            if(b.readUnsignedInt() != 0x02014B50)
            {
               throw new Error("corrupt zip directory");
            }
            b.position += 4;
            var flags:int = b.readUnsignedShort();
            var method:int = b.readUnsignedShort();
            b.position += 4;
            var crc:uint = b.readUnsignedInt();
            var csize:uint = b.readUnsignedInt();
            var usize:uint = b.readUnsignedInt();
            var nlen:int = b.readUnsignedShort();
            var xlen:int = b.readUnsignedShort();
            var clen:int = b.readUnsignedShort();
            b.position += 8;
            var local:uint = b.readUnsignedInt();
            var name:String = b.readUTFBytes(nlen);
            var next:uint = b.position + xlen + clen;
            if((flags & 1) != 0)
            {
               throw new Error("encrypted zips are not supported");
            }
            if(name.charAt(name.length - 1) != "/")
            {
               total += usize;
               if(total > maxTotal)
               {
                  throw new Error("zip is too large");
               }
               b.position = local + 26;
               var lnlen:int = b.readUnsignedShort();
               var lxlen:int = b.readUnsignedShort();
               var data:ByteArray = new ByteArray();
               if(csize > 0)
               {
                  b.position = local + 30 + lnlen + lxlen;
                  b.readBytes(data, 0, csize);
               }
               if(method == 8)
               {
                  data.uncompress(CompressionAlgorithm.DEFLATE);
               }
               else if(method != 0)
               {
                  throw new Error("unsupported compression in " + name);
               }
               if(data.length != usize || crc32(data) != crc)
               {
                  throw new Error("damaged file in zip: " + name);
               }
               data.position = 0;
               result.push({name: name, data: data});
            }
            b.position = next;
         }
         return result;
      }

      public static function crc32(data:ByteArray) : uint
      {
         if(crcTable == null)
         {
            crcTable = new Vector.<uint>(256, true);
            for(var n:uint = 0; n < 256; n++)
            {
               var c:uint = n;
               for(var k:int = 0; k < 8; k++)
               {
                  c = (c & 1) ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
               }
               crcTable[n] = c;
            }
         }
         var crc:uint = 0xFFFFFFFF;
         for(var i:uint = 0; i < data.length; i++)
         {
            crc = crcTable[(crc ^ data[i]) & 0xFF] ^ (crc >>> 8);
         }
         return crc ^ 0xFFFFFFFF;
      }

      private static function le() : ByteArray
      {
         var b:ByteArray = new ByteArray();
         b.endian = Endian.LITTLE_ENDIAN;
         return b;
      }
   }
}
