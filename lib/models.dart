// lib/models.dart

class Station {
  final String name, image, info, url, referer, userAgent;
  final String imdb; // เพิ่มฟิลด์ imdb

  Station({
    required this.name,
    required this.image,
    required this.info,
    required this.url,
    required this.referer,
    required this.userAgent,
    required this.imdb,
  });

  factory Station.fromJson(Map<String, dynamic> json) => Station(
        name: json['name'] ?? 'ไม่มีชื่อ',
        image: json['image'] ?? '',
        info: json['info'] ?? '',
        url: json['url'] ?? '',
        referer: json['referer'] ?? json['Referer'] ?? '',
        userAgent: json['user-agent'] ?? json['User-Agent'] ?? '',
        imdb:
            json['imdb'] ?? '', // ดึงค่า imdb จาก JSON (ถ้าไม่มีให้เป็นค่าว่าง)
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Station &&
          runtimeType == other.runtimeType &&
          url == other.url &&
          name == other.name;

  @override
  int get hashCode => url.hashCode ^ name.hashCode;
}

class SeriesGroup {
  final String groupName, groupImage;
  final String status; // สถานะ เช่น จบแล้ว / ยังไม่จบ
  final String imdb; // 1. เพิ่มฟิลด์ imdb
  final String info; // ข้อมูลเสียง/หมวดระดับกลุ่ม เช่น พากย์ไทย / ซับไทย
  final List<Station> stations;

  SeriesGroup({
    required this.groupName,
    required this.groupImage,
    this.status = '',
    required this.imdb, // 2. เพิ่มเข้าใน Constructor
    this.info = '',
    required this.stations,
  });

  // 3. เพิ่ม factory สำหรับแปลงข้อมูลจาก JSON
  factory SeriesGroup.fromJson(Map<String, dynamic> json) {
    var list = json['stations'] as List? ?? [];
    List<Station> stationsList = list.map((i) => Station.fromJson(i)).toList();
    return SeriesGroup(
      groupName: json['name'] ?? 'ไม่มีชื่อกลุ่ม',
      groupImage: json['image'] ?? '',
      status: json['status']?.toString() ?? '',
      imdb: json['imdb'] ?? '', // ดึงค่า imdb จาก JSON
      info: json['info']?.toString() ?? '',
      stations: stationsList,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SeriesGroup &&
          runtimeType == other.runtimeType &&
          groupName == other.groupName;

  @override
  int get hashCode => groupName.hashCode;
}
