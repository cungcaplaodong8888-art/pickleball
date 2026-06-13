const String kCourtTypeIndoor = 'indoor';
const String kCourtTypeOutdoor = 'outdoor';

const List<String> kCourtTypeOptions = <String>[
  kCourtTypeIndoor,
  kCourtTypeOutdoor,
];

const List<String> kCourtAmenityOptions = <String>[
  'coach',
  'drinks',
  'racket_rental',
  'food',
];

String courtTypeLabel(String? type) {
  switch (type) {
    case kCourtTypeIndoor:
      return 'Trong nhà';
    case kCourtTypeOutdoor:
      return 'Ngoài trời';
    default:
      return 'Chưa cập nhật';
  }
}

String amenityLabel(String amenity) {
  switch (amenity) {
    case 'coach':
      return 'HLV';
    case 'drinks':
      return 'Nước uống';
    case 'racket_rental':
      return 'Thuê vợt';
    case 'food':
      return 'Đồ ăn';
    default:
      return amenity;
  }
}
