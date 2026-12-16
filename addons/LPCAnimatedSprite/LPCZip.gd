@tool
extends RefCounted
## Random access reader for large ZIP files.
##
## ZIPReader.read_file() walks the central directory on every call. With the
## 95 000 entries of the Universal LPC archive that costs up to 200 ms per PNG.
## This reader indexes the directory once and then seeks straight to the data.

const END := 0x06054b50
const END_64 := 0x06064b50
const LOCATOR_64 := 0x07064b50
const ENTRY := 0x02014b50
const LOCAL := 0x04034b50
const LIMIT := 0xffffffff

## Path -> position of its record in the central directory.
var entries := {}
var _directory: PackedByteArray
var _file: FileAccess

func open(path: String) -> Error:
	close()
	_file = FileAccess.open(path, FileAccess.READ)
	if not _file:
		return FileAccess.get_open_error()
	if not _index():
		close()
		return ERR_FILE_CORRUPT
	return OK

func close() -> void:
	entries.clear()
	_directory.clear()
	_file = null

## Copy the wanted entries to a new ZIP without compressing them again.
static func pack(source: String, target: String, wanted: Callable) -> Error:
	var zip := new()
	var error: Error = zip.open(source)
	if error != OK:
		return error
	var output := FileAccess.open(target, FileAccess.WRITE)
	if not output:
		return FileAccess.get_open_error()
	var records := PackedByteArray()
	var count := 0
	for path: String in zip.entries:
		if not wanted.call(path):
			continue
		var at: int = zip.entries[path]
		var name_size: int = zip._directory.decode_u16(at + 28)
		var record: PackedByteArray = zip._directory.slice(at, at + 46 + name_size)
		var data: PackedByteArray = zip._packed_data(at)
		if data.size() != record.decode_u32(20):
			return ERR_FILE_CORRUPT
		# Sizes are known, so drop the data descriptor flag, extras and comment.
		record.encode_u16(8, record.decode_u16(8) & ~8)
		record.encode_u32(30, 0)
		record.encode_u32(42, output.get_position())
		var header := PackedByteArray()
		header.resize(4)
		header.encode_u32(0, LOCAL)
		header.append_array(record.slice(6, 30))
		header.append_array(PackedByteArray([0, 0]))
		header.append_array(record.slice(46))
		output.store_buffer(header)
		output.store_buffer(data)
		records.append_array(record)
		count += 1
	var start := output.get_position()
	output.store_buffer(records)
	var end := output.get_position()
	output.store_32(END_64)
	output.store_64(44)
	output.store_16(45)
	output.store_16(45)
	output.store_64(0)
	output.store_64(count)
	output.store_64(count)
	output.store_64(records.size())
	output.store_64(start)
	output.store_32(LOCATOR_64)
	output.store_32(0)
	output.store_64(end)
	output.store_32(1)
	output.store_32(END)
	output.store_32(0)
	output.store_16(mini(count, 0xffff))
	output.store_16(mini(count, 0xffff))
	output.store_32(records.size())
	output.store_32(start)
	output.store_16(0)
	return output.get_error()

func _index() -> bool:
	# The end record is followed by a comment of at most 65535 bytes.
	var length := _file.get_length()
	var start := maxi(0, length - 65535 - 22)
	_file.seek(start)
	var tail := _file.get_buffer(length - start)
	var at := tail.size() - 22
	while at >= 0 and not (tail[at] == 0x50 and tail.decode_u32(at) == END):
		at -= 1
	if at < 0:
		return false
	var count := tail.decode_u16(at + 10)
	var size := tail.decode_u32(at + 12)
	var offset := tail.decode_u32(at + 16)
	if at >= 20 and tail.decode_u32(at - 20) == LOCATOR_64:
		_file.seek(tail.decode_u64(at - 12))
		var record := _file.get_buffer(56)
		if record.size() < 56 or record.decode_u32(0) != END_64:
			return false
		count = record.decode_u64(32)
		size = record.decode_u64(40)
		offset = record.decode_u64(48)
	if offset + size > length:
		return false
	_file.seek(offset)
	_directory = _file.get_buffer(size)
	at = 0
	for i in count:
		if at + 46 > size or _directory.decode_u32(at) != ENTRY:
			return false
		var name_size := _directory.decode_u16(at + 28)
		entries[_directory.slice(at + 46, at + 46 + name_size).get_string_from_utf8()] = at
		at += 46 + name_size + _directory.decode_u16(at + 30) + _directory.decode_u16(at + 32)
	return true

func _packed_data(at: int) -> PackedByteArray:
	var packed := _directory.decode_u32(at + 20)
	var offset := _directory.decode_u32(at + 42)
	if packed == LIMIT or offset == LIMIT:
		return PackedByteArray()
	_file.seek(offset)
	var header := _file.get_buffer(30)
	if header.size() < 30 or header.decode_u32(0) != LOCAL:
		return PackedByteArray()
	_file.seek(offset + 30 + header.decode_u16(26) + header.decode_u16(28))
	return _file.get_buffer(packed)

func read_file(path: String) -> PackedByteArray:
	if not entries.has(path):
		return PackedByteArray()
	var at: int = entries[path]
	var method := _directory.decode_u16(at + 10)
	var size := _directory.decode_u32(at + 24)
	if size == 0 or size == LIMIT:
		return PackedByteArray()
	var data := _packed_data(at)
	if data.is_empty() or method == 0:
		return data
	if method != 8:
		return PackedByteArray()
	# Godot cannot inflate a raw stream, so wrap it as gzip.
	var stream := PackedByteArray([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255])
	stream.append_array(data)
	stream.append_array(_directory.slice(at + 16, at + 20))
	stream.append_array(_directory.slice(at + 24, at + 28))
	return stream.decompress(size, FileAccess.COMPRESSION_GZIP)
