class Tag {
  const Tag({
    required this.id,
    required this.name,
    this.isDefault = false,
  });

  final int id;
  final String name;
  final bool isDefault;

  factory Tag.fromMap(Map<String, Object?> map) {
    return Tag(
      id: map['id']! as int,
      name: map['name']! as String,
      isDefault: (map['is_default'] as int? ?? 0) != 0,
    );
  }

  Map<String, Object?> toMap() {
    return <String, Object?>{
      'id': id,
      'name': name,
      'is_default': isDefault ? 1 : 0,
    };
  }

  Tag copyWith({
    int? id,
    String? name,
    bool? isDefault,
  }) {
    return Tag(
      id: id ?? this.id,
      name: name ?? this.name,
      isDefault: isDefault ?? this.isDefault,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Tag &&
        other.id == id &&
        other.name == name &&
        other.isDefault == isDefault;
  }

  @override
  int get hashCode => Object.hash(id, name, isDefault);

  @override
  String toString() => 'Tag(id: $id, name: $name, isDefault: $isDefault)';
}
