import 'package:flutter/material.dart';

const iconMap = <String, IconData>{
  'restaurant': Icons.restaurant_rounded,
  'bus': Icons.directions_bus_rounded,
  'shopping': Icons.shopping_bag_rounded,
  'receipt': Icons.receipt_long_rounded,
  'movie': Icons.movie_rounded,
  'health': Icons.favorite_rounded,
  'school': Icons.school_rounded,
  'home': Icons.home_rounded,
  'flight': Icons.flight_rounded,
  'gift': Icons.card_giftcard_rounded,
  'pets': Icons.pets_rounded,
  'more': Icons.more_horiz_rounded,
  'salary': Icons.payments_rounded,
  'work': Icons.work_rounded,
  'laptop': Icons.laptop_mac_rounded,
  'trending': Icons.trending_up_rounded,
  'coffee': Icons.local_cafe_rounded,
  'fitness': Icons.fitness_center_rounded,
  'phone': Icons.smartphone_rounded,
  'savings': Icons.savings_rounded,
  'car': Icons.directions_car_rounded,
  'fuel': Icons.local_gas_station_rounded,
  'groceries': Icons.local_grocery_store_rounded,
  'game': Icons.sports_esports_rounded,
  'music': Icons.music_note_rounded,
  'book': Icons.menu_book_rounded,
  'beauty': Icons.spa_rounded,
  'child': Icons.child_care_rounded,
  'tools': Icons.build_rounded,
  'wifi': Icons.wifi_rounded,
  'bolt': Icons.bolt_rounded,
  'insurance': Icons.shield_rounded,
  'charity': Icons.volunteer_activism_rounded,
  'tax': Icons.account_balance_rounded,
  'cash': Icons.account_balance_wallet_rounded,
  'bank': Icons.account_balance_rounded,
  'card': Icons.credit_card_rounded,
  'ewallet': Icons.smartphone_rounded,
  'invest': Icons.show_chart_rounded,
};

const categoryIconKeys = [
  'restaurant', 'coffee', 'groceries', 'bus', 'car', 'fuel', 'shopping', 'receipt',
  'movie', 'game', 'music', 'health', 'fitness', 'beauty', 'school', 'book', 'home',
  'tools', 'wifi', 'bolt', 'flight', 'gift', 'pets', 'child', 'insurance', 'charity',
  'tax', 'salary', 'work', 'laptop', 'trending', 'savings', 'phone', 'more',
];

IconData iconFor(String key) => iconMap[key] ?? Icons.category_rounded;

const palette = <int>[
  0xFFEF4444, 0xFFF97316, 0xFFF59E0B, 0xFF84CC16, 0xFF16A34A, 0xFF14B8A6,
  0xFF0EA5E9, 0xFF3B82F6, 0xFF6366F1, 0xFF8B5CF6, 0xFFD946EF, 0xFFEC4899,
  0xFFA16207, 0xFF64748B,
];

const accountTypes = <String, String>{
  'cash': 'cash',
  'bank': 'bank',
  'card': 'card',
  'ewallet': 'ewallet',
  'savings': 'savings',
  'invest': 'invest',
};
