class_name NetSnapshot
extends RefCounted
## One packed picture of every moving body. Numbers are squeezed into 16 bits: a pen
## costs 27 bytes and a prop 14, so a full update fits easily in one small packet.

const HEADER_BYTES := 15
const PEN_BYTES := 27
const PROP_BYTES := 14
const FLAG_CUT := 1

## 16-bit steps per world unit (range is about +/-65 units, precision 0.002).
const POSITION_SCALE := 500.0
const ROTATION_SCALE := 32767.0
const VELOCITY_SCALE := 250.0
const INT16_MAX := 32767.0

## Grows with every update ever sent; clients drop anything older than what they have.
var sequence: int = 0
## Host physics tick this picture was taken on.
var tick: int = 0
## Host clock in milliseconds; clients replay updates on this timeline.
var time_ms: int = 0
## true = bodies were teleported (new round, reposition): jump there, do not slide.
var is_cut: bool = false
## One PenBody.get_net_state() array per pen.
var pens: Array[Array] = []
## [position, rotation] per movable prop.
var props: Array[Array] = []


func encode() -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	buffer.put_u8(FLAG_CUT if is_cut else 0)
	buffer.put_u32(sequence)
	buffer.put_u32(tick)
	buffer.put_u32(time_ms)
	buffer.put_u8(pens.size())
	buffer.put_u8(props.size())
	for pen in pens:
		_put_vector(buffer, pen[0], POSITION_SCALE)
		_put_rotation(buffer, pen[1])
		_put_vector(buffer, pen[2], VELOCITY_SCALE)
		_put_vector(buffer, pen[3], VELOCITY_SCALE)
		buffer.put_u8(1 if pen[4] else 0)
	for prop in props:
		_put_vector(buffer, prop[0], POSITION_SCALE)
		_put_rotation(buffer, prop[1])
	return buffer.data_array


## Returns null when the bytes are not a complete snapshot.
static func decode(bytes: PackedByteArray) -> NetSnapshot:
	if bytes.size() < HEADER_BYTES:
		return null
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	var out := NetSnapshot.new()
	out.is_cut = buffer.get_u8() & FLAG_CUT != 0
	out.sequence = buffer.get_u32()
	out.tick = buffer.get_u32()
	out.time_ms = buffer.get_u32()
	var pen_count := buffer.get_u8()
	var prop_count := buffer.get_u8()
	if bytes.size() != HEADER_BYTES + pen_count * PEN_BYTES + prop_count * PROP_BYTES:
		return null
	for i in pen_count:
		out.pens.append([
			_get_vector(buffer, POSITION_SCALE), _get_rotation(buffer),
			_get_vector(buffer, VELOCITY_SCALE), _get_vector(buffer, VELOCITY_SCALE),
			buffer.get_u8() != 0,
		])
	for i in prop_count:
		out.props.append([_get_vector(buffer, POSITION_SCALE), _get_rotation(buffer)])
	return out


## Everything between two snapshots; weight 0 = a, 1 = b.
static func blend(a: NetSnapshot, b: NetSnapshot, weight: float) -> NetSnapshot:
	if weight >= 1.0 or b.pens.size() != a.pens.size() or b.props.size() != a.props.size():
		return b
	var out := NetSnapshot.new()
	for i in a.pens.size():
		var from := a.pens[i]
		var to := b.pens[i]
		out.pens.append([
			(from[0] as Vector3).lerp(to[0], weight), (from[1] as Quaternion).slerp(to[1], weight),
			(from[2] as Vector3).lerp(to[2], weight), (from[3] as Vector3).lerp(to[3], weight), from[4],
		])
	for i in a.props.size():
		out.props.append([
			(a.props[i][0] as Vector3).lerp(b.props[i][0], weight),
			(a.props[i][1] as Quaternion).slerp(b.props[i][1], weight),
		])
	return out


static func _put_scaled(buffer: StreamPeerBuffer, value: float, scale: float) -> void:
	buffer.put_16(int(clampf(roundf(value * scale), -INT16_MAX, INT16_MAX)))


static func _put_vector(buffer: StreamPeerBuffer, v: Vector3, scale: float) -> void:
	for axis in 3:
		_put_scaled(buffer, v[axis], scale)


static func _put_rotation(buffer: StreamPeerBuffer, q: Quaternion) -> void:
	for part: float in [q.x, q.y, q.z, q.w]:
		_put_scaled(buffer, part, ROTATION_SCALE)


static func _get_vector(buffer: StreamPeerBuffer, scale: float) -> Vector3:
	return Vector3(buffer.get_16(), buffer.get_16(), buffer.get_16()) / scale


static func _get_rotation(buffer: StreamPeerBuffer) -> Quaternion:
	var q := Quaternion(buffer.get_16(), buffer.get_16(), buffer.get_16(), buffer.get_16())
	return q.normalized() if q.length_squared() > 0.0 else Quaternion.IDENTITY
