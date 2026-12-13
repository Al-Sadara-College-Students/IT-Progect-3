class PortalBundle {
  final Map<String, dynamic> student;
  final Map<String, dynamic> overview;
  final List<Map<String, dynamic>> grades;
  final List<Map<String, dynamic>> fees;
  final List<Map<String, dynamic>> payments;
  final List<Map<String, dynamic>> attendance;
  final List<Map<String, dynamic>> notifications;
  final List<Map<String, dynamic>> materials;
  final List<Map<String, dynamic>> curriculum;
  final List<String> demoSections;
  final bool isDemo;

  PortalBundle({
    required this.student,
    required this.overview,
    required this.grades,
    required this.fees,
    required this.payments,
    required this.attendance,
    required this.notifications,
    this.materials = const [],
    this.curriculum = const [],
    this.demoSections = const [],
    this.isDemo = false,
  });

  factory PortalBundle.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>> castList(dynamic list) {
      if (list is! List) return [];
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }

    return PortalBundle(
      student: Map<String, dynamic>.from(json['student'] ?? {}),
      overview: Map<String, dynamic>.from(json['overview'] ?? {}),
      grades: castList(json['grades']),
      fees: castList(json['fees']),
      payments: castList(json['payments']),
      attendance: castList(json['attendance']),
      notifications: castList(json['notifications']),
      materials: castList(json['materials']),
      curriculum: castList(json['curriculum']),
      demoSections: (json['demo_sections'] as List? ?? [])
          .map((item) => item.toString())
          .toList(),
      isDemo: json['is_demo'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'student': student,
        'overview': overview,
        'grades': grades,
        'fees': fees,
        'payments': payments,
        'attendance': attendance,
        'notifications': notifications,
        'materials': materials,
        'curriculum': curriculum,
        'demo_sections': demoSections,
        'is_demo': isDemo,
      };
}
