# Copyright (c) 2022 zenywallet

import hex

when defined(js):
  import std/jsffi
  import std/json
  import std/typetraits
  import jslib

  var ArrayMod = JsObject{}
  var Module: JsObject

  type
    ArrayError* = object of CatchableError

  type
    Array*[T] = object
      handle*: JsObject

  proc `=destroy`*[T](x: var Array[T]) =
    if not x.handle.isNull:
      when T is tuple:
        let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
        var p = a.getUint32(8, true).to(int)
        for t in default(T).fields:
          when distinctBase(t) is Array[byte]:
            ArrayMod.destroy(p.toJs)
            inc(p, csizeof(typeof(t)))
          else:
            raise newException(ArrayError, "unsupported =destroy tuple " & $typeof(T))
      ArrayMod.destroy(x.handle)
      Module.free(x.handle)
      #x.handle = jsNull # wasMoved

  proc `=copy`*[T](a: var Array[T]; b: Array[T]) =
    if a.handle == b.handle: return
    when T is Ordinal:
      `=destroy`(a)
      wasMoved(a)
      a.newArray()
      discard ArrayMod.newArrayT(b.len, csizeof(T), a.handle)
      var p32 = b.handle.to(cint) div 4
      var uint8Array = newUint8Array(Module.HEAPU8.buffer, Module.HEAPU32[p32 + 2].to(int), Module.HEAPU32[p32].to(int) * csizeof(T)).to(Uint8Array)
      Module.HEAPU8.set(uint8Array, Module.HEAPU32[a.handle.to(cint) div 4 + 2].to(int))
    else:
      `=destroy`(a)
      wasMoved(a)
      a.newArray(b.len)
      for i in 0..<a.len:
        a[i] = b[i]

  proc `=dup`*[T](x: Array[T]): Array[T] =
    when T is Ordinal:
      result.newArray(x.len)
      var p32 = x.handle.to(cint) div 4
      var uint8Array = newUint8Array(Module.HEAPU8.buffer, Module.HEAPU32[p32 + 2].to(int), Module.HEAPU32[p32].to(int) * csizeof(T)).to(Uint8Array)
      discard Module.HEAPU8.set(uint8Array, Module.HEAPU32[result.handle.to(cint) div 4 + 2].to(int))
    else:
      result.newArray(x.len)
      for i in 0..<x.len:
        result[i] = x[i]

  proc `=sink`*[T](a: var Array[T]; b: Array[T]) =
    `=destroy`(a)
    wasMoved(a)
    a.handle = b.handle

  type
    ArrayByte* = Array[byte]

    Hash {.borrow: `.`.} = distinct Array[byte]
    InternalExportedHash* {.deprecated: "use hash.Hash instead".} = Hash

    Script {.borrow: `.`.} = distinct Array[byte]
    InternalExportedScript* {.deprecated: "use script.Script instead".} = Script

    Sig {.borrow: `.`.} = distinct Array[byte]
    InternalExportedSig* {.deprecated: "use tx_types.Sig instead".} = Sig

    TxInObj = tuple[tx: Hash, n: uint32, sig: Sig, sequence: uint32]
    TxIn = object
      handle*: JsObject
    InternalExportedTxIn* {.deprecated: "use tx_types.TxIn instead".} = TxIn

    TxOutObj = tuple[value: uint64, script: Script]
    TxOut = object
      handle*: JsObject
    InternalExportedTxOut* {.deprecated: "use tx_types.TxOut instead".} = TxOut

    ArrayTxInHandle* = distinct JsObject
    ArrayTxOutHandle* = distinct JsObject
    TxInHandle* = distinct JsObject
    TxOutHandle* = distinct JsObject

  template csizeof*(T: typedesc): int = (sizeof(T) + 3) div 4 * 4
  template csizeof*(T: typedesc[Hash | Script | Sig]): int = 16
  template csizeof*(T: typedesc[TxIn | InternalExportedTxIn]): int = 48
  template csizeof*(T: typedesc[TxOut | InternalExportedTxOut]): int = 24
  template csizeof*(T: typedesc[Array[byte]]): int = 16
  template csizeof*(T: typedesc[Array[tuple]]): int = 16
  template csizeof*(T: typedesc[Array[object]]): int = 16
  template csizeof*(T: typedesc[Array]): int = 16
  template csizeof*(T: typedesc[string]): int = 8
  template csizeof*(T: typedesc[tuple]): int =
    var tupleSize = 0
    for t in default(T).fields:
      inc(tupleSize, csizeof(typeof(t)))
    tupleSize
  template csizeof*(T: typedesc[object]): int =
    var objSize = 0
    for t in default(T).fields:
      inc(objSize, csizeof(typeof(t)))
    objSize

  proc init*(module: JsObject) =
    Module = module
    ArrayMod.newArrayT = Module.cwrap("array_new", jsNull, [NumVar, NumVar, NumVar])
    ArrayMod.destroy = Module.cwrap("array_destroy", jsNull, [NumVar])
    ArrayMod.realloc = Module.cwrap("array_realloc", jsNull, [NumVar, NumVar, NumVar])
    ArrayMod.setString = Module.cwrap("array_setstring", jsNull, [NumVar, NumVar, NumVar])

  proc newArray*[T](len: Natural): Array[T] =
    result.handle = Module.malloc(12)
    discard ArrayMod.newArrayT(len, csizeof(T), result.handle)

  proc newArray*[T](len: JsObject): Array[T] =
    result.handle = Module.malloc(12)
    discard ArrayMod.newArrayT(len, csizeof(T), result.handle)

  proc reallocArray*[T](a: var Array[T] | Array[T], newLen: Natural, sizeT: int) =
    ArrayMod.realloc(a.handle, newLen, sizeT)

  proc init*[T](x: var Array[T]) =
    `=destroy`(x)
    x.handle = Module.malloc(12)
    var zeroData = newUint8Array(12)
    Module.HEAPU8.set(zeroData, x.handle)

  proc newArray*[T](): Array[T] = result.init()

  proc newArray*[T](x: var Array[T], len: Natural) =
    x.handle = Module.malloc(12)
    discard ArrayMod.newArrayT(len, csizeof(T), x.handle)

  proc newArray*[T](x: var Array[T], len: JsObject) =
    x.handle = Module.malloc(12)
    discard ArrayMod.newArrayT(len, csizeof(T), x.handle)

  proc newArray*[T](x: var Array[T]) = x.init()

  proc len*[T](x: Array[T]): int = Module.HEAPU32[x.handle.to(cint) div 4].to(int)

  proc cap*[T](x: Array[T]): int = Module.HEAPU32[(x.handle.to(cint) + 4) div 4].to(int)

  proc data*[T](x: Array[T]): int = Module.HEAPU32[(x.handle.to(cint) + 8) div 4].to(int)

  proc toUint8Array*[T](x: Array[T]): Uint8Array =
    var p32 = x.handle.to(cint) div 4
    when T is byte:
      newUint8Array(Module.HEAPU8.buffer, Module.HEAPU32[p32 + 2].to(int), Module.HEAPU32[p32].to(int)).slice().to(Uint8Array)
    else:
      discard

  proc toUint8Array*[T](x: seq[T]): Uint8Array =
    when T is byte:
      result = newUint8Array(x.len)
      for i, d in x:
        result[i] = d
    else:
      discard

  proc toString*(x: Array[byte]): cstring =
    var p32 = x.handle.to(cint) div 4
    var uint8Array = newUint8Array(Module.HEAPU8.buffer, Module.HEAPU32[p32 + 2].to(int), Module.HEAPU32[p32].to(int)).slice()
    let textdec = newTextDecoder()
    result = textdec.decode(uint8Array).to(cstring)

  proc toBytes*(x: Array[byte]): Array[byte] = x

  proc toBytes*(uint8Array: Uint8Array): Array[byte] =
    result.newArray(uint8Array.length.to(int))
    let a = newDataView(Module.HEAPU8.buffer, result.handle.to(cint), 12)
    let p = a.getUint32(8, true).to(int)
    discard Module.HEAPU8.set(uint8Array, p)

  proc toBytes*(s: cstring): Array[byte] =
    var uint8Array = strToUint8Array(s)
    uint8Array.toBytes

  proc toBytes*(x: Hex): Array[byte] = x.cstring.hexToUint8Array.toBytes

  proc toBytesFromHex*(s: string): Array[byte] = s.cstring.hexToUint8Array.toBytes

  proc toHex*(x: Array[byte]): cstring =
    var arrayObj = newUint32Array(newUint8Array(Module.HEAPU8.buffer, x.handle.to(cint), 12).slice().buffer, 0, 3)
    var uint8Array = newUint8Array(Module.HEAPU8.buffer, arrayObj[2].to(int), arrayObj[0].to(int)).slice()
    result = uint8ArrayToHex(uint8Array)

  proc `$`*(x: Array[byte]): string = $x.toHex

  proc `$`*[T](a: Array[T]): string =
    if a.len > 0:
      when T is string:
        result = "@^[\"" & $a[0]
        for i in 1..<a.len:
          result.add("\", \"" & $a[i])
        result.add("\"]")
      else:
        result = "@^[" & $a[0]
        for i in 1..<a.len:
          result.add(", " & $a[i])
        result.add("]")
    else:
      result = "@^[]"

  proc `==`*[T](x: Array[T], y: Array[T]): bool =
    if x.len != y.len:
      return false
    for i in 0..<x.len:
      if x[i] != y[i]:
        return false
    result = true

  proc high*[T](x: Array[T]): int = x.len - 1

  proc low*[T](x: Array[T]): int = 0

  proc `@^`*[IDX, T](a: sink array[IDX, T]): Array[T] =
    when T is byte:
      result = newArray[T](a.len)
      var arrayObj = newUint32Array(newUint8Array(Module.HEAPU8.buffer, result.handle.to(cint), 12).slice().buffer, 0, 3)
      var pData = arrayObj[2].to(int)
      var y = newUint8Array(Module.HEAPU8.buffer, pData, arrayObj[0].to(int))
      for i in 0..<a.len:
        y[i] = a[i]
    elif T is int or T is uint or T is cint or T is cuint:
      result = newArray[T](a.len)
      let d = newDataView(Module.HEAPU8.buffer, result.handle.to(cint), 12)
      let y = newUint32Array(Module.HEAPU8.buffer, d.getUint32(8, true).to(int), d.getUint32(0, true).to(int))
      for i in 0..<a.len:
        y[i] = a[i]
    else:
      raise newException(ArrayError, "unsupported @^ " & $typeof(T))

  proc concat*[T](arrays: varargs[Array[T]]): Array[T] =
    var allLen = 0
    for a in arrays:
      inc(allLen, a.len)
    result.newArray(allLen)
    var i = 0
    for a in arrays:
      for item in a:
        result[i] = item
        inc(i)

  proc concat*[T](arrays: Array[Array[T]]): Array[T] =
    var allLen = 0
    for a in arrays:
      inc(allLen, a.len)
    result.newArray(allLen)
    var i = 0
    for a in arrays:
      for item in a:
        result[i] = item
        inc(i)

  proc handle*(x: ArrayTxInHandle | ArrayTxOutHandle): JsObject = cast[JsObject](x)
  proc handle*(x: TxInHandle | TxOutHandle): JsObject = cast[JsObject](x)
  converter toTxInHandle(j: JsObject): TxInHandle = j.TxInHandle
  converter toTxOutHandle(j: JsObject): TxOutHandle = j.TxOutHandle

  proc `[]`*(x: ArrayTxInHandle; i: Natural): TxInHandle =
    let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
    let p = a.getUint32(8, true).to(int) + i * csizeof(TxIn)
    p.toJs

  proc `[]`*(x: ArrayTxOutHandle; i: Natural): TxOutHandle =
    let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
    let p = a.getUint32(8, true).to(int) + i * csizeof(TxOut)
    p.toJs

  proc len*(x: ArrayTxInHandle | ArrayTxOutHandle): int =
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      a.getUint32(0, true).to(int)

  proc high*(x: ArrayTxInHandle | ArrayTxOutHandle): int = x.len - 1

  proc low*(x: ArrayTxInHandle | ArrayTxOutHandle): int = 0

  proc `[]`*[T](x: Array[T]; i: Natural): T =
    when T is byte:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let d = newDataView(Module.HEAPU8.buffer, a.getUint32(8, true).to(int) + i, 1)
      result = d.getUint8(0).to(byte)
    elif T is TxIn:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      result.handle = p.toJs
    elif T is TxOut:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      result.handle = p.toJs
    elif T is Array[byte]:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      let a2 = newDataView(Module.HEAPU8.buffer, p, 12)
      let p2 = a2.getUint32(8, true).to(int)
      let a2len = a2.getUint32(0, true).to(int)
      let d = newUint8Array(Module.HEAPU8.buffer, p2, a2len)
      result.newArray(a2len)
      let ra = newDataView(Module.HEAPU8.buffer, result.handle.to(cint), 12)
      let rp = ra.getUint32(8, true).to(int)
      discard Module.HEAPU8.set(d, rp)
    elif T is Hash:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      let a2 = newDataView(Module.HEAPU8.buffer, p, 12)
      let p2 = a2.getUint32(8, true).to(int)
      let a2len = a2.getUint32(0, true).to(int)
      let d = newUint8Array(Module.HEAPU8.buffer, p2, a2len)
      result.handle = Module.malloc(12)
      discard ArrayMod.newArrayT(a2len, csizeof(byte), result.handle)
      let ra = newDataView(Module.HEAPU8.buffer, result.handle.to(cint), 12)
      let rp = ra.getUint32(8, true).to(int)
      discard Module.HEAPU8.set(d, rp)
    elif T is string:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      let a2 = newDataView(Module.HEAPU8.buffer, p, 12)
      var uint8Array = newUint8Array(Module.HEAPU8.buffer, a2.getUint32(4, true).to(int) + 4, a2.getUint32(0, true).to(int))
      result = $uint8ArrayToStr(uint8Array)
    elif T is int or T is uint or T is cint or T is cuint:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let d = newDataView(Module.HEAPU8.buffer, a.getUint32(8, true).to(int) + i * csizeof(T), csizeof(T))
      result = d.getUint32(0, true).to(T)
    elif T is tuple:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      var p = a.getUint32(8, true).to(int) + i * csizeof(T)
      for j, t in default(T).fieldPairs:
        for k, dest in result.fieldPairs:
          when k == j:
            when distinctBase(dest) is not Array[byte]:
              raise newException(ArrayError, "unsupported [] tuple " & $typeof(T))
            let a2 = newDataView(Module.HEAPU8.buffer, p, 12)
            let p2 = a2.getUint32(8, true).to(int)
            let a2len = a2.getUint32(0, true).to(int)
            let d = newUint8Array(Module.HEAPU8.buffer, p2, a2len)
            dest.handle = Module.malloc(12)
            discard ArrayMod.newArrayT(a2len, csizeof(byte), dest.handle)
            let ra = newDataView(Module.HEAPU8.buffer, dest.handle.to(cint), 12)
            let rp = ra.getUint32(8, true).to(int)
            discard Module.HEAPU8.set(d, rp)
            inc(p, csizeof(typeof(t)))
    else:
      raise newException(ArrayError, "unsupported [] " & $typeof(T))

  proc `$`*(a: Array[uint]): string =
    result = "@^[" & $a[0]
    for i in 1..<a.len:
      result.add(", " & $a[i])
    result.add("]")

  proc tx*(txIn: TxIn | TxInHandle): Hash =
    let a = newDataView(Module.HEAPU8.buffer, txIn.handle.to(cint), 12)
    let len = a.getUint32(0, true).to(int)
    let p = a.getUint32(8, true).to(int)
    let d = newUint8Array(Module.HEAPU8.buffer, p, len)
    result.handle = Module.malloc(12)
    discard ArrayMod.newArrayT(len, csizeof(byte), result.handle)
    let a2 = newDataView(Module.HEAPU8.buffer, result.handle.to(cint), 12)
    let p2 = a2.getUint32(8, true).to(int)
    discard Module.HEAPU8.set(d, p2)

  proc n*(txIn: TxIn | TxInHandle): uint32 =
    let d = newDataView(Module.HEAPU8.buffer, txIn.handle.to(cint) + csizeof(Hash), csizeof(uint32))
    d.getUint32(0, true).to(uint32)

  proc sig*(txIn: TxIn | TxInHandle): Sig =
    let a = newDataView(Module.HEAPU8.buffer, txIn.handle.to(cint) + csizeof(Hash) + csizeof(uint32) + 4, 12)
    let len = a.getUint32(0, true).to(int)
    let p = a.getUint32(8, true).to(int)
    let d = newUint8Array(Module.HEAPU8.buffer, p, len)
    result.handle = Module.malloc(12)
    discard ArrayMod.newArrayT(len, csizeof(byte), result.handle)
    let a2 = newDataView(Module.HEAPU8.buffer, result.handle.to(cint), 12)
    let p2 = a2.getUint32(8, true).to(int)
    discard Module.HEAPU8.set(d, p2)

  proc sequence*(txIn: TxIn | TxInHandle): uint32 =
    let d = newDataView(Module.HEAPU8.buffer, txIn.handle.to(cint) + csizeof(Hash) +
                        csizeof(uint32) + 4 + csizeof(Sig), csizeof(uint32))
    d.getUint32(0, true).to(uint32)

  proc `tx=`*(txIn: TxIn | TxInHandle, txid: Hash) =
    let h = txIn.handle.to(cint)
    let a = newDataView(Module.HEAPU8.buffer, h, 12)
    let a2 = newDataView(Module.HEAPU8.buffer, txid.handle.to(cint), 12)
    let len2 = a2.getUint32(0, true).to(int)
    let p2 = a2.getUint32(8, true).to(int)
    ArrayMod.realloc(h.toJs, len2, sizeof(byte))
    let p = a.getUint32(8, true).to(int)
    let d = newUint8Array(Module.HEAPU8.buffer, p2, len2)
    discard Module.HEAPU8.set(d, p)

  proc `n=`*(txIn: TxIn | TxInHandle, n: uint32) =
    let d = newDataView(Module.HEAPU8.buffer, txIn.handle.to(cint) + csizeof(Hash), csizeof(uint32))
    d.setUint32(0, n, true)

  proc `sig=`*(txIn: TxIn | TxInHandle, sig: Sig) =
    let h = txIn.handle.to(cint) + csizeof(Hash) + csizeof(uint32) + 4
    let a = newDataView(Module.HEAPU8.buffer, h, 12)
    let a2 = newDataView(Module.HEAPU8.buffer, sig.handle.to(cint), 12)
    let len2 = a2.getUint32(0, true).to(int)
    let p2 = a2.getUint32(8, true).to(int)
    ArrayMod.realloc(h.toJs, len2, sizeof(byte))
    let p = a.getUint32(8, true).to(int)
    let d = newUint8Array(Module.HEAPU8.buffer, p2, len2)
    discard Module.HEAPU8.set(d, p)

  proc `sequence=`*(txIn: TxIn | TxInHandle, sequence: uint32) =
    let d = newDataView(Module.HEAPU8.buffer, txIn.handle.to(cint) + csizeof(Hash) +
                        csizeof(uint32) + 4 + csizeof(Sig), csizeof(uint32))
    d.setUint32(0, sequence, true)

  converter toTxIn*(txIn: TxInObj): TxIn =
    let p = Module.malloc(csizeof(TxIn))
    let a = newUint8Array(Module.HEAPU8.buffer, txIn.tx.handle.to(cint), 12)
    Module.HEAPU8.set(a, p.to(cint))
    let d = newDataView(Module.HEAPU8.buffer, p.to(cint) + csizeof(Hash), csizeof(uint32))
    d.setUint32(0, txIn.n, true)
    let a2 = newUint8Array(Module.HEAPU8.buffer, txIn.sig.handle.to(cint), 12)
    Module.HEAPU8.set(a2, p.to(cint) + csizeof(Hash) + csizeof(uint32) + 4)
    let d2 = newDataView(Module.HEAPU8.buffer, p.to(cint) + csizeof(Hash) +
                        csizeof(uint32) + 4 + csizeof(Sig), csizeof(uint32))
    d2.setUint32(0, txIn.sequence, true)
    result.handle = p

  proc value*(txOut: TxOut | TxOutHandle): uint64 =
    let d = newDataView(Module.HEAPU8.buffer, txOut.handle.to(cint), csizeof(uint64))
    d.getBigUint64(0, true).to(uint64)

  proc script*(txOut: TxOut | TxOutHandle): Script =
    let a = newDataView(Module.HEAPU8.buffer, (txOut.handle.to(cint) + csizeof(uint64)), 12)
    let len = a.getUint32(0, true).to(int)
    let p = a.getUint32(8, true).to(int)
    let d = newUint8Array(Module.HEAPU8.buffer, p, len)
    result.handle = Module.malloc(12)
    discard ArrayMod.newArrayT(len, csizeof(byte), result.handle)
    let a2 = newDataView(Module.HEAPU8.buffer, result.handle.to(cint), 12)
    let p2 = a2.getUint32(8, true).to(int)
    discard Module.HEAPU8.set(d, p2)

  proc `value=`*(txOut: TxOut | TxOutHandle, value: uint64) =
    let d = newDataView(Module.HEAPU8.buffer, txOut.handle.to(cint), csizeof(uint64))
    d.setBigUint64(0, value, true)

  proc `script=`*(txOut: TxOut | TxOutHandle, script: Script) =
    let h = txOut.handle.to(cint) + csizeof(uint64)
    let a = newDataView(Module.HEAPU8.buffer, h, 12)
    let a2 = newDataView(Module.HEAPU8.buffer, script.handle.to(cint), 12)
    let len2 = a2.getUint32(0, true).to(int)
    let p2 = a2.getUint32(8, true).to(int)
    ArrayMod.realloc(h.toJs, len2, sizeof(byte))
    let p = a.getUint32(8, true).to(int)
    let d = newUint8Array(Module.HEAPU8.buffer, p2, len2)
    discard Module.HEAPU8.set(d, p)

  converter toTxOut*(txOut: TxOutObj): TxOut =
    let p = Module.malloc(csizeof(TxOut))
    let d = newDataView(Module.HEAPU8.buffer, p.to(cint), csizeof(uint64))
    d.setBigUint64(0, txOut.value, true)
    let s = newUint8Array(Module.HEAPU8.buffer, txOut.script.handle.to(cint), 12)
    Module.HEAPU8.set(s, p.to(cint) + csizeof(uint64))
    result.handle = p

  proc `[]=`*[T](x: var Array[T] | Array[T]; i: Natural; y: sink T) =
    when T is byte:
      var p32 = x.handle.to(cint) div 4
      var ua = newUint8Array(Module.HEAPU8.buffer, Module.HEAPU32[p32 + 2].to(int), Module.HEAPU32[p32].to(int))
      ua[i] = y
    elif T is TxIn:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      let d = newDataView(Module.HEAPU8.buffer, p, csizeof(T))
      let tx = newUint8Array(Module.HEAPU8.buffer, y.tx.handle.to(cint), 12)
      Module.HEAPU8.set(tx, p)
      d.setUint32(csizeof(Hash), y.n, true)
      let sig = newUint8Array(Module.HEAPU8.buffer, y.sig.handle.to(cint), 12)
      Module.HEAPU8.set(sig, p  + csizeof(Hash) + csizeof(uint32) + 4)
      d.setUint32(csizeof(Hash) + csizeof(uint32) + 4 + csizeof(Sig), y.sequence, true)
    elif T is TxOut:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      let d = newDataView(Module.HEAPU8.buffer, p, csizeof(uint64))
      d.setBigUint64(0, y.value, true)
      let s = newUint8Array(Module.HEAPU8.buffer, y.script.handle.to(cint), 12)
      Module.HEAPU8.set(s, p + csizeof(uint64))
    elif T is Array[byte]:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      ArrayMod.realloc(p, y.len, csizeof(byte))
      let ya = newDataView(Module.HEAPU8.buffer, y.handle.to(cint), 12)
      let yp = ya.getUint32(8, true).to(int)
      let s = newUint8Array(Module.HEAPU8.buffer, yp, y.len)
      let a2 = newDataView(Module.HEAPU8.buffer, p, 12)
      let p2 = a2.getUint32(8, true).to(int)
      Module.HEAPU8.set(s, p2)
    elif T is Hash:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      ArrayMod.realloc(p, cast[Array[byte]](y).len, csizeof(byte))
      let ya = newDataView(Module.HEAPU8.buffer, y.handle.to(cint), 12)
      let yp = ya.getUint32(8, true).to(int)
      let s = newUint8Array(Module.HEAPU8.buffer, yp, cast[Array[byte]](y).len)
      let a2 = newDataView(Module.HEAPU8.buffer, p, 12)
      let p2 = a2.getUint32(8, true).to(int)
      Module.HEAPU8.set(s, p2)
    elif T is string or T is cstring:
      var strUint8Array = strToUint8Array(y.cstring)
      var p = Module.malloc(strUint8Array.length.to(int) + 1)
      Module.HEAPU8.set(strUint8Array, p)
      Module.HEAPU8[p.to(int) + strUint8Array.length.to(int)] = 0
      ArrayMod.setString(x.handle.to(cint), i, p)
      Module.free(p)
    elif T is uint or T is uint32:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      let d = newDataView(Module.HEAPU8.buffer, p, csizeof(T))
      d.setUint32(0, y, true)
    elif T is int or T is int32:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      let p = a.getUint32(8, true).to(int) + i * csizeof(T)
      let d = newDataView(Module.HEAPU8.buffer, p, csizeof(T))
      d.setInt32(0, y, true)
    elif T is tuple:
      let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
      var p = a.getUint32(8, true).to(int) + i * csizeof(T)
      for val in y.fields:
        when distinctBase(val) is not Array[byte]:
          raise newException(ArrayError, "unsupported []= tuple " & $typeof(T))
        ArrayMod.realloc(p, cast[Array[byte]](val).len, csizeof(byte))
        let ya = newDataView(Module.HEAPU8.buffer, val.handle.to(cint), 12)
        let yp = ya.getUint32(8, true).to(int)
        let s = newUint8Array(Module.HEAPU8.buffer, yp, cast[Array[byte]](val).len)
        let a2 = newDataView(Module.HEAPU8.buffer, p, 12)
        let p2 = a2.getUint32(8, true).to(int)
        Module.HEAPU8.set(s, p2)
        inc(p, csizeof(typeof(val)))
    else:
      raise newException(ArrayError, "unsupported []= " & $typeof(T))

  proc `[]=`*(x: ArrayTxInHandle; i: Natural; y: sink TxIn | sink TxInObj) =
    let a = x[i]
    a.tx = y.tx
    a.n = y.n
    a.sig = y.sig
    a.sequence = y.sequence

  proc `[]=`*(x: ArrayTxOutHandle; i: Natural; y: sink TxOut | sink TxOutObj) =
    let a = x[i]
    a.script = y.script
    a.value = y.value

  proc `[]`*[T](a: Array[T]; i: BackwardsIndex): T {.inline.} =
    a[a.len - int(i) + low(a)]

  proc `[]`*[T](a: var Array[T]; i: BackwardsIndex): var T {.inline.} =
    a[a.len - int(i) + low(a)]

  proc `[]`*[T; U, V: Ordinal](a: Array[T]; x: HSlice[U, V]): Array[T] =
    var xa, xb: int
    when x.a is BackwardsIndex:
      xa = a.len - x.a.int
    else:
      xa = x.a.int
    when x.b is BackwardsIndex:
      xb = a.len - x.b.int
    else:
      xb = x.b.int
    let len = xb - xa + 1
    result.newArray(len)
    var idx = 0
    for i in xa..xb:
      result[idx] = a[i]
      inc(idx)

  type
    ArrayPointer*[T] = distinct JsObject

  proc `[]`*[T](x: var Array[T], i: Natural): ArrayPointer[T] =
    let a = newDataView(Module.HEAPU8.buffer, x.handle.to(cint), 12)
    cast[result.type]((a.getUint32(8, true).to(int) + i * csizeof(T)).toJs)

  converter toByte*[T: byte](x: ArrayPointer[T]): byte =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 1)
    d.getUint8(0, true).to(byte)

  converter toUint*[T: uint | uint32](x: ArrayPointer[T]): uint =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 4)
    d.getUint32(0, true).to(uint)

  converter toInt*[T: int | int32](x: ArrayPointer[T]): int =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 4)
    d.getInt32(0, true).to(int)

  converter toArrayByte*[T: Array[byte]](x: ArrayPointer[T]): Array[byte] =
    let a = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 12)
    let alen = a.getUint32(0, true).to(int)
    let p = a.getUint32(8, true).to(int)
    let d = newUint8Array(Module.HEAPU8.buffer, p, alen)
    result.newArray(alen)
    let ra = newDataView(Module.HEAPU8.buffer, result.handle.to(cint), 12)
    let rp = ra.getUint32(8, true).to(int)
    discard Module.HEAPU8.set(d, rp)

  proc inc*(x: ArrayPointer[byte]; y: SomeInteger = 1) =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 1)
    d.setUint8(0, d.getUint8(0).to(byte) + y.byte, true)

  proc dec*(x: ArrayPointer[byte]; y: SomeInteger = 1) =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 1)
    d.setUint8(0, d.getUint8(0).to(byte) - y.byte, true)

  proc inc*(x: ArrayPointer[uint] | ArrayPointer[uint32]; y: SomeInteger = 1) =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 4)
    d.setUint32(0, d.getUint32(0, true).to(uint) + y.uint, true)

  proc dec*(x: ArrayPointer[uint] | ArrayPointer[uint32]; y: SomeInteger = 1) =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 4)
    d.setUint32(0, d.getUint32(0, true).to(uint) - y.uint, true)

  proc inc*(x: ArrayPointer[int] | ArrayPointer[int32]; y: SomeInteger = 1) =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 4)
    d.setInt32(0, d.getInt32(0, true).to(int) + y.int, true)

  proc dec*(x: ArrayPointer[int] | ArrayPointer[int32]; y: SomeInteger = 1) =
    let d = newDataView(Module.HEAPU8.buffer, cast[JsObject](x).to(cint), 4)
    d.setInt32(0, d.getInt32(0, true).to(int) - y.int, true)

  proc add*[T](x: var Array[T]; y: sink Array[T]) =
    if x.handle.isNull:
      x.newArray(y.len)
      for i, a in y:
        x[i] = a
    else:
      let curLen = x.len
      let newLen = curLen + y.len
      x.reallocArray(newLen, csizeof(T))
      for i, a in y:
        x[curLen + i] = a

  proc add*[T](x: Array[T]; y: sink Array[T]) =
    if x.handle.isNull:
      raise newException(ArrayError, "array is nil")
    else:
      let curLen = x.len
      let newLen = curLen + y.len
      x.reallocArray(newLen, csizeof(T))
      for i, a in y:
        x[curLen + i] = a

  proc add*[T](x: var Array[T]; y: sink T) =
    if x.handle.isNull:
      x.newArray(1)
      x[0] = y
    else:
      let curLen = x.len
      let newLen = curLen + 1
      x.reallocArray(newLen, csizeof(T))
      x[curLen] = y

  proc add*[T](x: Array[T]; y: sink T) =
    if x.handle.isNull:
      raise newException(ArrayError, "array is nil")
    else:
      let curLen = x.len
      let newLen = curLen + 1
      x.reallocArray(newLen, csizeof(T))
      x[curLen] = y

  proc add*[T](x: var Array[T]; y: sink seq[T]) =
    if x.handle.isNull:
      x.newArray(y.len)
      for i, a in y:
        x[i] = a
    else:
      let curLen = x.len
      let newLen = curLen + y.len
      x.reallocArray(newLen, csizeof(T))
      for i, a in y:
        x[curLen + i] = a

  proc add*[T](x: Array[T]; y: sink seq[T]) =
    if x.handle.isNull:
      raise newException(ArrayError, "array is nil")
    else:
      let curLen = x.len
      let newLen = curLen + y.len
      x.reallocArray(newLen, csizeof(T))
      for i, a in y:
        x[curLen + i] = a

  proc add*[T](x: var Array[T]; y: sink openArray[T]) =
    if x.handle.isNull:
      x.newArray(y.len)
      for i, a in y:
        x[i] = a
    else:
      let curLen = x.len
      let newLen = curLen + y.len
      x.reallocArray(newLen, csizeof(T))
      for i, a in y:
        x[curLen + i] = a

  proc add*[T](x: Array[T]; y: sink openArray[T]) =
    if x.handle.isNull:
      raise newException(ArrayError, "array is nil")
    else:
      let curLen = x.len
      let newLen = curLen + y.len
      x.reallocArray(newLen, csizeof(T))
      for i, a in y:
        x[curLen + i] = a

  proc add*(x: ArrayTxInHandle; y: sink TxIn | sink TxInObj) =
    if x.handle.isNull:
      raise newException(ArrayError, "array is nil")
    else:
      let curLen = x.len
      let newLen = curLen + 1
      ArrayMod.realloc(x.handle, newLen, csizeof(TxIn))
      x[curLen] = y

  proc add*(x: ArrayTxOutHandle; y: sink TxOut | sink TxOutObj) =
    if x.handle.isNull:
      raise newException(ArrayError, "array is nil")
    else:
      let curLen = x.len
      let newLen = curLen + 1
      ArrayMod.realloc(x.handle, newLen, csizeof(TxOut))
      x[curLen] = y

  proc toSeq*[T](x: Array[T]): seq[T] =
    result.newSeq(x.len)
    for i in 0..<x.len:
      result[i] = x[i]

  proc `%`*[T](a: Array[T]): JsonNode = %a.toSeq

  iterator items*[T](a: Array[T]): T =
    for i in 0..<a.len:
      yield a[i]

  iterator pairs*[T](a: Array[T]): tuple[key: int, val: T] =
    for i in 0..<a.len:
      yield (i, a[i])

  proc join*(a: Array[string], sep: string = ""): cstring =
    if a.len > 0:
      result.add(a[0])
      for i in 1..<a.len:
        result.add(sep & a[i])
    else:
      result = ""

  template borrowArrayProc*(typ: typedesc) =
    proc len*(x: typ): int {.borrow.}
    proc cap*(x: typ): int {.borrow.}
    proc data*(x: typ): int {.borrow.}
    proc toUint8Array*(x: typ): Uint8Array {.borrow.}
    proc toHex*(x: typ): cstring {.borrow.}

else:
  when defined(emscripten):
    const EXPORTED_FUNCTIONS* = ["_array_new", "_array_destroy", "_array_realloc",
      "_array_setstring"]

  import std/json

  type
    Array*[T] = object
      len*, cap*: int
      data* {.align(8).}: ptr UncheckedArray[T]

  when defined(emscripten):
    proc `=destroy`*[T](x: var Array[T]) =
      if x.cap > 0:
        when T is not Ordinal and T is not ptr and T is not pointer:
          for i in 0..<x.len:
            `=destroy`(x.data[i])
        x.data.deallocShared()
  else:
    when NimMajor >= 2:
      when compileOption("mm", "orc") or
          compileOption("mm", "arc") or
          compileOption("mm", "atomicArc"):
        proc `=destroy`*[T](x: Array[T]) =
          if x.cap > 0:
            when T is not Ordinal and T is not ptr and T is not pointer:
              for i in 0..<x.len:
                `=destroy`(x.data[i])
            x.data.deallocShared()
      else:
        proc `=destroy`*[T](x: var Array[T]) =
          if x.cap > 0:
            when T is not Ordinal and T is not ptr and T is not pointer:
              for i in 0..<x.len:
                `=destroy`(x.data[i])
            x.data.deallocShared()
    else:
      proc `=destroy`*[T](x: var Array[T]) =
        if x.cap > 0:
          when T is not Ordinal and T is not ptr and T is not pointer:
            for i in 0..<x.len:
              `=destroy`(x.data[i])
          x.data.deallocShared()

  proc `=copy`*[T](a: var Array[T]; b: Array[T]) =
    if a.data == b.data: return
    `=destroy`(a)
    wasMoved(a)
    a.len = b.len
    a.cap = b.cap
    if b.cap > 0:
      a.data = cast[typeof(a.data)](allocShared0(sizeof(T) * a.cap))
      when T is Ordinal or T is ptr or T is pointer:
        copyMem(a.data, b.data, sizeof(T) * a.len)
      else:
        for i in 0..<a.len:
          a.data[i] = b.data[i]

  proc `=sink`*[T](a: var Array[T]; b: Array[T]) =
    `=destroy`(a)
    wasMoved(a)
    a.len = b.len
    a.cap = b.cap
    a.data = b.data

  type
    ArrayPointer* = object
      len*, cap*: int
      data* {.align(8).}: pointer

    ArrayByte* = Array[byte]

  template toOpenArray*[T](x: Array[T]): openArray[T] = toOpenArray(x.data, 0, x.len - 1)

  template nextCap(cap: int): int =
    if cap <= 16:
      32
    else:
      cap * 2

  proc add*[T](x: var Array[T]; y: sink Array[T]) =
    let newLen = x.len + y.len
    if x.cap < newLen:
      x.cap = nextCap(newLen)
      x.data = cast[ptr UncheckedArray[T]](reallocShared0(x.data, sizeof(T) * x.len, sizeof(T) * x.cap))
    copyMem(addr x.data[x.len], addr y.data[0], sizeof(T) * y.len)
    x.len = newLen

  proc add*[T](x: var Array[T]; y: sink T) =
    let newLen = x.len + 1
    if x.cap < newLen:
      x.cap = nextCap(newLen)
      x.data = cast[ptr UncheckedArray[T]](reallocShared0(x.data, sizeof(T) * x.len, sizeof(T) * x.cap))
    x.data[x.len] = y
    x.len = newLen

  proc add*[T](x: var Array[T]; y: sink seq[T]) =
    let newLen = x.len + y.len
    if x.cap < newLen:
      x.cap = nextCap(newLen)
      x.data = cast[ptr UncheckedArray[T]](reallocShared0(x.data, sizeof(T) * x.len, sizeof(T) * x.cap))
    copyMem(addr x.data[x.len], unsafeAddr y[0], sizeof(T) * y.len)
    x.len = newLen

  proc add*[T](x: var Array[T]; y: sink openArray[T]) =
    let newLen = x.len + y.len
    if x.cap < newLen:
      x.cap = nextCap(newLen)
      x.data = cast[ptr UncheckedArray[T]](reallocShared0(x.data, sizeof(T) * x.len, sizeof(T) * x.cap))
    copyMem(addr x.data[x.len], unsafeAddr y[0], sizeof(T) * y.len)
    x.len = newLen

  template `[]`*[T](x: Array[T]; i: Natural): T =
    #assert 0 <= i and i < x.len
    x.data[i]

  template `[]`*[T](x: ptr Array[T]; i: Natural): T =
    #assert 0 <= i and i < x[].len
    x[].data[i]

  template `[]=`*[T](x: var Array[T]; i: Natural; y: sink T) =
    #assert 0 <= i and i < x.len
    x.data[i] = y

  proc len*[T](x: Array[T]): int {.inline.} = x.len

  proc newArray*[T](len: Natural): Array[T] =
    result.data = cast[typeof(result.data)](allocShared0(sizeof(T) * len))
    result.len = len
    result.cap = len

  proc newArray*[T](a: var Array[T], len: Natural) =
    `=destroy`(a)
    a.data = cast[typeof(a.data)](allocShared0(sizeof(T) * len))
    a.len = len
    a.cap = len

  proc newArray*[T](a: var Array[T]) =
    `=destroy`(a)
    a.data = nil
    a.len = 0
    a.cap = 0

  proc newArrayUninit*[T](len: Natural): Array[T] =
    result.data = cast[typeof(result.data)](allocShared(sizeof(T) * len))
    result.len = len
    result.cap = len

  proc newArrayUninit*[T](a: var Array[T], len: Natural): Array[T] =
    `=destroy`(a)
    a.data = cast[typeof(a.data)](allocShared(sizeof(T) * len))
    a.len = len
    a.cap = len

  template newArrayUninitialized*[T](len: Natural): Array[T] =
    newArrayUninit[T](len)

  template newArrayUninitialized*[T](a: var Array[T], len: Natural): Array[T] =
    newArrayUninit[T](a, len)

  proc newArrayOfCap*[T](len: Natural): Array[T] =
    result.data = cast[typeof(result.data)](allocShared0(sizeof(T) * len))
    result.len = 0
    result.cap = len

  proc newArrayOfCap*[T](a: var Array[T], len: Natural) =
    `=destroy`(a)
    a.data = cast[typeof(a.data)](allocShared0(sizeof(T) * len))
    a.len = 0
    a.cap = len

  proc newArray*[T](buf: ptr UncheckedArray[T], len: Natural): Array[T] =
    when T is Ordinal or T is ptr or T is pointer:
      let size = sizeof(T) * len
      result.data = cast[typeof(result.data)](allocShared0(size))
      copyMem(result.data, buf, size)
    else:
      result.data = cast[typeof(result.data)](allocShared0(sizeof(T) * len))
      for i in 0..<len:
        result.data[i] = buf[i]
    result.len = len
    result.cap = len

  proc toArray*[T](x: openArray[T]): Array[T] =
    if x.len > 0:
      when T is Ordinal or T is ptr or T is pointer:
        let size = sizeof(T) * x.len
        result.data = cast[typeof(result.data)](allocShared0(size))
        copyMem(result.data, unsafeAddr x[0], size)
      else:
        result.data = cast[typeof(result.data)](allocShared0(sizeof(T) * x.len))
        for i in 0..<x.len:
          result.data[i] = x[i]
      result.len = x.len
      result.cap = x.len

  proc toArray*[T](x: seq[T]): Array[T] =
    if x.len > 0:
      when T is Ordinal or T is ptr or T is pointer:
        let size = sizeof(T) * x.len
        result.data = cast[typeof(result.data)](allocShared0(size))
        copyMem(result.data, unsafeAddr x[0], size)
      else:
        result.data = cast[typeof(result.data)](allocShared0(sizeof(T) * x.len))
        for i in 0..<x.len:
          result.data[i] = x[i]
      result.len = x.len
      result.cap = x.len

  proc toArray*(x: string): Array[byte] = cast[seq[byte]](x).toArray()

  proc toSeq*[T](x: Array[T]): seq[T] =
    result.newSeq(x.len)
    for i in 0..<x.len:
      result[i] = x[i]

  proc `$`*[T](a: Array[T]): string =
    if a.len > 0:
      when T is string:
        result = "@^[\"" & $a[0]
        for i in 1..<a.len:
          result.add("\", \"" & $a[i])
        result.add("\"]")
      else:
        result = "@^[" & $a[0]
        for i in 1..<a.len:
          result.add(", " & $a[i])
        result.add("]")
    else:
      result = "@^[]"

  proc toHex*[T](a: Array[T]): string =
    when T is byte:
      a.data.toHex(a.len)
    else:
      var b = a.toBytes
      b.data.toHex(b.len)

  iterator items*[T](a: Array[T]): lent T =
    for i in 0..<a.len:
      yield a.data[i]

  iterator pairs*[T](a: Array[T]): tuple[key: int, val: lent T] =
    for i in 0..<a.len:
      yield (i, a.data[i])

  proc high*[T](x: Array[T]): int {.inline.} = x.len - 1

  proc low*[T](x: Array[T]): int {.inline.} = 0

  proc `@^`*[IDX, T](a: sink array[IDX, T]): Array[T] =
    result.newArray(a.len)
    for i in 0..a.len-1:
      result[i] = a[i]

  proc `@^`*[T](a: sink seq[T]): Array[T] =
    result.newArray(a.len)
    for i in 0..a.len-1:
      result[i] = a[i]

  proc concat*[T](arrays: varargs[Array[T]]): Array[T] =
    var allLen = 0
    for a in arrays:
      inc(allLen, a.len)
    result.newArray(allLen)
    var i = 0
    for a in arrays:
      for item in a:
        result[i] = item
        inc(i)

  proc concat*[T](arrays: Array[Array[T]]): Array[T] =
    var allLen = 0
    for a in arrays:
      inc(allLen, a.len)
    result.newArray(allLen)
    var i = 0
    for a in arrays:
      for item in a:
        result[i] = item
        inc(i)

  proc `[]`*[T](a: Array[T]; i: BackwardsIndex): T {.inline.} =
    a[a.len - int(i) + low(a)]

  proc `[]`*[T](a: var Array[T]; i: BackwardsIndex): var T {.inline.} =
    a[a.len - int(i) + low(a)]

  proc `[]`*[T; U, V: Ordinal](a: Array[T]; x: HSlice[U, V]): Array[T] =
    var xa, xb: int
    when x.a is BackwardsIndex:
      xa = a.len - x.a.int
    else:
      xa = x.a.int
    when x.b is BackwardsIndex:
      xb = a.len - x.b.int
    else:
      xb = x.b.int
    let len = xb - xa + 1
    result.newArray(len)
    var idx = 0
    for i in xa..xb:
      result[idx] = a[i]
      inc(idx)

  proc empty*[T](x: var Array[T]) =
    `=destroy`(x)
    x.data = nil
    x.len = 0
    x.cap = 0

  proc clear*[T](x: var Array[T]) {.inline.} =
    x.len = 0

  proc del*[T](x: var Array[T]; i: Natural) =
    let last = x.high
    x[i] = x[last]
    x.len = last

  proc delete*[T](x: var Array[T]; i: Natural) =
    let last = x.high
    if i != last:
      moveMem(addr x[i], addr x[i + 1], last - i)
    x.len = last

  proc `==`*[T](x: Array[T] or seq[T], y: Array[T]): bool =
    if x.len != y.len:
      return false
    for f in x.low..x.high:
      if x[f] != y[f]:
        return false
    result = true

  template `==`*[T](x: Array[T], y: seq[T]): bool = `==`(y, x)

  proc setLen*[T](x: var Array[T], newLen: Natural) =
    if x.cap < newLen:
      x.cap = nextCap(newLen)
      x.data = cast[ptr UncheckedArray[T]](reallocShared0(x.data, sizeof(T) * x.len, sizeof(T) * x.cap))
    x.len = newLen

  proc toString*(x: Array[byte] or Array[char]): string =
    let xlen = len(x)
    result = newString(xlen)
    copyMem(addr result[0], x.data, xlen)

  proc `%`*[T](a: Array[T]): JsonNode = %a.toSeq

  proc join*(a: Array[string], sep: string = ""): string =
    if a.len > 0:
      result.add(a[0])
      for i in 1..<a.len:
        result.add(sep & a[i])
    else:
      result = ""

  when defined(emscripten):
    proc newArrayT*(len, sizeT: int, result: var ArrayPointer) {.exportc: "array_new".} =
      result.data = cast[typeof(result.data)](allocShared0(sizeT * len))
      result.len = len
      result.cap = len

    proc destroy*(x: var ArrayPointer) {.exportc: "array_destroy".} =
      `=destroy`(cast[ptr Array[byte]](addr x)[])

    proc realloc*(x: var ArrayPointer, newLen, sizeT: int) {.exportc: "array_realloc".} =
      if newLen > x.cap:
        x.cap = nextCap(newLen)
        x.data = reallocShared0(x.data, sizeT * x.len, sizeT * x.cap)
      x.len = newLen

    proc setString*(x: var ArrayPointer, i: int, data: cstring) {.exportc: "array_setstring".} =
      var a = cast[ptr Array[string]](addr x)
      a[i] = $data
