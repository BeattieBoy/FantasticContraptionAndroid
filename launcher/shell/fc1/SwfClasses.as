package
{
   import flash.utils.ByteArray;
   import flash.utils.CompressionAlgorithm;
   import flash.utils.Endian;

   /**
    * Makes an in-memory copy of a SWF that defines all of its classes but has no document
    * class (the SymbolClass entry for character 0 is dropped), so loading the copy runs none
    * of the game's code. The file on disk is never changed.
    */
   public class SwfClasses
   {
      public static function withoutRootClass(swf:ByteArray) : ByteArray
      {
         swf.endian = Endian.LITTLE_ENDIAN;
         swf.position = 0;
         var sig:String = swf.readUTFBytes(3);
         var version:int = swf.readUnsignedByte();
         var fileLength:uint = swf.readUnsignedInt();
         var body:ByteArray = new ByteArray();
         body.endian = Endian.LITTLE_ENDIAN;
         if(sig == "FWS")
         {
            body.writeBytes(swf, 8);
         }
         else if(sig == "CWS")
         {
            body.writeBytes(swf, 8);
            body.uncompress(CompressionAlgorithm.ZLIB);
         }
         else if(sig == "ZWS")
         {
            // ZWS: compressed length (4), LZMA props (5), raw LZMA data. ByteArray wants the
            // "LZMA alone" layout: props (5), uncompressed size (8), data.
            var lz:ByteArray = new ByteArray();
            lz.endian = Endian.LITTLE_ENDIAN;
            lz.writeBytes(swf, 12, 5);
            lz.writeUnsignedInt(fileLength - 8);
            lz.writeUnsignedInt(0);
            lz.writeBytes(swf, 17);
            lz.uncompress(CompressionAlgorithm.LZMA);
            body.writeBytes(lz);
         }
         else
         {
            throw new Error("not a SWF file");
         }

         // Header: frame RECT (variable bits), frame rate (2), frame count (2).
         var nbits:int = body[0] >> 3;
         var headerLen:int = Math.ceil((5 + nbits * 4) / 8) + 4;
         var out:ByteArray = new ByteArray();
         out.endian = Endian.LITTLE_ENDIAN;
         out.writeBytes(body, 0, headerLen);
         body.position = headerLen;
         while(body.bytesAvailable >= 2)
         {
            var codeLen:int = body.readUnsignedShort();
            var code:int = codeLen >> 6;
            var len:uint = codeLen & 0x3F;
            if(len == 0x3F) len = body.readUnsignedInt();
            var data:ByteArray = new ByteArray();
            data.endian = Endian.LITTLE_ENDIAN;
            if(len > 0) body.readBytes(data, 0, len);
            if(code == 76)   // SymbolClass
            {
               data = dropRoot(data);
            }
            out.writeShort((code << 6) | 0x3F);   // always the long tag form
            out.writeUnsignedInt(data.length);
            out.writeBytes(data);
            if(code == 0) break;                 // End
         }
         var result:ByteArray = new ByteArray();
         result.endian = Endian.LITTLE_ENDIAN;
         result.writeUTFBytes("FWS");
         result.writeByte(version);
         result.writeUnsignedInt(out.length + 8);
         result.writeBytes(out);
         result.position = 0;
         return result;
      }

      private static function dropRoot(tag:ByteArray) : ByteArray
      {
         tag.position = 0;
         var n:int = tag.readUnsignedShort();
         var kept:Array = [];
         for(var i:int = 0; i < n; i++)
         {
            var id:int = tag.readUnsignedShort();
            var start:uint = tag.position;
            while(tag.readUnsignedByte() != 0) {}
            var name:ByteArray = new ByteArray();
            name.writeBytes(tag, start, tag.position - start);   // includes the terminator
            if(id != 0) kept.push({id: id, name: name});
         }
         var out:ByteArray = new ByteArray();
         out.endian = Endian.LITTLE_ENDIAN;
         out.writeShort(kept.length);
         for each(var k:Object in kept)
         {
            out.writeShort(k.id);
            out.writeBytes(k.name);
         }
         return out;
      }
   }
}
