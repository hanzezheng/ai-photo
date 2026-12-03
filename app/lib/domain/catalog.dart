class DesignTemplate {
  const DesignTemplate({
    required this.id,
    required this.category,
    required this.name,
    required this.blurb,
    required this.style,
    required this.background,
    required this.stickers,
  });

  final String id;
  final String category;
  final String name;
  final String blurb;
  final String style;
  final List<String> background;
  final List<String> stickers;

  factory DesignTemplate.fromJson(Map<String, dynamic> json) {
    return DesignTemplate(
      id: json['id'].toString(),
      category: json['category'].toString(),
      name: json['name'].toString(),
      blurb: json['blurb']?.toString() ?? '',
      style: json['style']?.toString() ?? 'minimal',
      background: (json['background'] as List?)?.map((item) => item.toString()).toList() ?? const ['#F6F1EB'],
      stickers: (json['stickers'] as List?)?.map((item) => item.toString()).toList() ?? const [],
    );
  }
}

const categoryLabels = {
  'travel': '旅行记录',
  'food': '美食分享',
  'pet': '萌宠日记',
  'daily': '日常生活',
  'portrait': '人像写真',
  'festival': '节日祝福',
};

const styleLabels = {
  'minimal': '简约风',
  'cute': '可爱风',
  'magazine': '杂志风',
};

const categoryOrder = ['travel', 'food', 'pet', 'daily', 'portrait', 'festival'];

const localTemplates = <DesignTemplate>[
  DesignTemplate(id: 'tpl_travel_note', category: 'travel', name: '旅途手记', blurb: '大留白和一行标题', style: 'minimal', background: ['#F4EDE4', '#E7D3C1'], stickers: []),
  DesignTemplate(id: 'tpl_travel_cover', category: 'travel', name: '城市封面', blurb: '杂志式大标题', style: 'magazine', background: ['#1F1B19', '#E07A5F'], stickers: ['line']),
  DesignTemplate(id: 'tpl_food_menu', category: 'food', name: '今日菜单', blurb: '暖色和贴纸', style: 'cute', background: ['#FFE8D2', '#F6C7A1'], stickers: ['heart', 'sparkle']),
  DesignTemplate(id: 'tpl_food_clean', category: 'food', name: '好好吃饭', blurb: '干净的餐桌卡片', style: 'minimal', background: ['#FFF8F1', '#F0D9C4'], stickers: []),
  DesignTemplate(id: 'tpl_pet_cute', category: 'pet', name: '毛孩子', blurb: '圆角和小心心', style: 'cute', background: ['#FDE8EF', '#F8C9D4'], stickers: ['heart', 'blossom']),
  DesignTemplate(id: 'tpl_pet_home', category: 'pet', name: '在家的一天', blurb: '轻柔的日常', style: 'minimal', background: ['#F7F1EA', '#E5D5C6'], stickers: ['sun']),
  DesignTemplate(id: 'tpl_daily_note', category: 'daily', name: '生活碎片', blurb: '适合随手一拍', style: 'minimal', background: ['#F6F1EB', '#E7DCD2'], stickers: []),
  DesignTemplate(id: 'tpl_daily_joy', category: 'daily', name: '小确幸', blurb: '软软的装饰', style: 'cute', background: ['#FFF1E4', '#F3C7A8'], stickers: ['sparkle', 'star']),
  DesignTemplate(id: 'tpl_portrait_cover', category: 'portrait', name: '封面肖像', blurb: '人物居中，标题压边', style: 'magazine', background: ['#241F1E', '#C4624A'], stickers: ['line']),
  DesignTemplate(id: 'tpl_portrait_soft', category: 'portrait', name: '柔光写真', blurb: '浅色边框', style: 'minimal', background: ['#F8F2EE', '#E8D2C8'], stickers: []),
  DesignTemplate(id: 'tpl_fest_hello', category: 'festival', name: '节日问候', blurb: '祝福语和贴纸', style: 'cute', background: ['#FDECEC', '#F3C1C1'], stickers: ['star', 'blossom']),
  DesignTemplate(id: 'tpl_fest_poster', category: 'festival', name: '节日海报', blurb: '醒目的一句祝福', style: 'magazine', background: ['#3A1D24', '#E07A5F'], stickers: ['star']),
];

const stickerKinds = ['heart', 'star', 'sparkle', 'blossom', 'tape', 'sun', 'moon', 'camera'];
