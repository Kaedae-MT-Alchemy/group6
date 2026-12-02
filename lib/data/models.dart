import 'package:flutter/material.dart';

class ServiceItem {
  final String title;
  final String summary;
  final String detail;
  final IconData icon;
  final Color accent;
  final String image;

  const ServiceItem({
    required this.title,
    required this.summary,
    required this.detail,
    required this.icon,
    required this.accent,
    required this.image,
  });
}

class Course {
  final String id;
  final String title;
  final String category;
  final String instructor;
  final String duration;
  final String level;
  final int modules;
  final double rating;
  final double price;
  final String image;
  final String blurb;
  final List<String> objectives;
  final List<String> curriculum;

  const Course({
    required this.id,
    required this.title,
    required this.category,
    required this.instructor,
    required this.duration,
    required this.level,
    required this.modules,
    required this.rating,
    required this.price,
    required this.image,
    required this.blurb,
    required this.objectives,
    required this.curriculum,
  });

  factory Course.fromJson(Map<String, dynamic> json) => Course(
        id: '${json['id']}',
        title: '${json['title']}',
        category: '${json['category'] ?? ''}',
        instructor: '${json['instructor'] ?? ''}',
        duration: '${json['duration'] ?? ''}',
        level: '${json['level'] ?? ''}',
        modules: (json['modules'] as num?)?.toInt() ?? 0,
        rating: (json['rating'] as num?)?.toDouble() ?? 0,
        price: (json['price'] as num?)?.toDouble() ?? 0,
        image: '${json['image'] ?? ''}',
        blurb: '${json['blurb'] ?? ''}',
        objectives: [
          for (final o in (json['objectives'] as List?) ?? const [])
            '$o',
        ],
        curriculum: [
          for (final c in (json['curriculum'] as List?) ?? const []) '$c',
        ],
      );
}

class Product {
  final String id;
  final String name;
  final String category;
  final double price;
  final bool isDigital;
  final String image;
  final String blurb;
  final int stock;

  /// Sample rating shown on the storefront (demo data until reviews exist).
  final double rating;
  final int reviews;

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.isDigital,
    required this.image,
    required this.blurb,
    this.stock = 40,
    this.rating = 4.8,
    this.reviews = 0,
  });

  factory Product.fromJson(Map<String, dynamic> json) => Product(
        id: '${json['id']}',
        name: '${json['name']}',
        category: '${json['category'] ?? ''}',
        price: (json['price'] as num?)?.toDouble() ?? 0,
        isDigital: json['is_digital'] == true,
        image: '${json['image'] ?? ''}',
        blurb: '${json['blurb'] ?? ''}',
        stock: (json['stock'] as num?)?.toInt() ?? 0,
        rating: (json['rating'] as num?)?.toDouble() ?? 0,
        reviews: (json['reviews'] as num?)?.toInt() ?? 0,
      );
}

class ImpactStory {
  final String title;
  final String clientType;
  final String programme;
  final int participants;
  final String objective;
  final String outcome;
  final String image;
  final List<String> tags;

  const ImpactStory({
    required this.title,
    required this.clientType,
    required this.programme,
    required this.participants,
    required this.objective,
    required this.outcome,
    required this.image,
    required this.tags,
  });
}

class Insight {
  final String title;
  final String category;
  final String readTime;
  final String image;

  const Insight({
    required this.title,
    required this.category,
    required this.readTime,
    required this.image,
  });
}

/// Quiz question as served to the client.
///
/// When grading happens on the server, [correctIndex] and [explanation]
/// are null on the wire and only returned after submission review.
class QuizQuestion {
  final String question;
  final List<String> options;
  final int? correctIndex;
  final String? explanation;
  final String? id;

  const QuizQuestion({
    required this.question,
    required this.options,
    this.correctIndex,
    this.explanation,
    this.id,
  });

  bool get hasAnswer => correctIndex != null;

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
        id: json['id']?.toString(),
        question: '${json['question']}',
        options: [
          for (final o in (json['options'] as List?) ?? const []) '$o',
        ],
        correctIndex: (json['correct_index'] as num?)?.toInt(),
        explanation: json['explanation']?.toString(),
      );
}

class Employee {
  final String id;
  final String name;
  final String department;
  final String course;
  final int progress;

  /// Latest assessment score (0 = not attempted).
  final int score;
  final String status;
  final String email;
  final String role;

  const Employee({
    required this.name,
    required this.department,
    required this.course,
    required this.progress,
    required this.status,
    this.id = '',
    this.score = 0,
    this.email = '',
    this.role = 'Learner',
  });

  factory Employee.fromJson(Map<String, dynamic> json) => Employee(
        id: '${json['id'] ?? ''}',
        name: '${json['name']}',
        department: '${json['department'] ?? ''}',
        course: '${json['course'] ?? 'Not assigned'}',
        progress: (json['progress'] as num?)?.toInt() ?? 0,
        score: (json['score'] as num?)?.toInt() ?? 0,
        status: '${json['status'] ?? 'Invited'}',
        email: '${json['email'] ?? ''}',
        role: '${json['role'] ?? 'Learner'}',
      );
}

class CartLine {
  final Product product;
  int qty;

  CartLine(this.product, this.qty);

  Map<String, dynamic> toJson() =>
      {'product_id': product.id, 'qty': qty};

  static CartLine? fromJson(Map<String, dynamic> json, Product product) {
    if ('${json['product_id']}' != product.id) return null;
    final qty = (json['qty'] as num?)?.toInt() ?? 0;
    if (qty <= 0) return null;
    return CartLine(product, qty);
  }
}

/// Order status values (server-authoritative state machine).
class OrderStatus {
  OrderStatus._();

  static const pending = 'pending';
  static const paid = 'paid';
  static const failed = 'failed';
  static const fulfilled = 'fulfilled';
  static const refunded = 'refunded';
  static const cancelled = 'cancelled';

  static const all = [pending, paid, failed, fulfilled, refunded, cancelled];

  static String label(String status) => switch (status) {
        pending => 'Pending',
        paid => 'Paid',
        failed => 'Failed',
        fulfilled => 'Fulfilled',
        refunded => 'Refunded',
        cancelled => 'Cancelled',
        _ => status,
      };
}

class OrderLine {
  final String name;
  final int qty;
  final bool digital;
  final double price;

  const OrderLine({
    required this.name,
    required this.qty,
    required this.digital,
    required this.price,
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'qty': qty,
        'digital': digital,
        'price': price,
      };

  factory OrderLine.fromJson(Map<String, dynamic> json) => OrderLine(
        name: '${json['name']}',
        qty: (json['qty'] as num?)?.toInt() ?? 1,
        digital: json['digital'] == true,
        price: (json['price'] as num?)?.toDouble() ?? 0,
      );
}

class Order {
  final String id;
  final String displayId;
  final String date;
  final double amount;
  final String status;
  final String customer;
  final String type;
  final String items;
  final List<OrderLine> lines;

  const Order({
    required this.id,
    required this.displayId,
    required this.date,
    required this.amount,
    required this.status,
    required this.customer,
    required this.type,
    required this.items,
    required this.lines,
  });

  String get amountLabel => 'RM${amount.toStringAsFixed(2)}';

  factory Order.fromJson(Map<String, dynamic> json) {
    final rawLines = (json['lines'] as List?) ?? const [];
    final lines = [
      for (final l in rawLines)
        if (l is Map<String, dynamic>) OrderLine.fromJson(l),
    ];
    final type = '${json['type'] ?? 'digital'}';
    return Order(
      id: '${json['id']}',
      displayId: '${json['display_id'] ?? json['id']}',
      date: '${json['date'] ?? ''}',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      status: '${json['status'] ?? OrderStatus.pending}',
      customer: '${json['customer'] ?? ''}',
      type: type,
      items: '${json['items'] ?? ''}',
      lines: lines,
    );
  }
}

class Enquiry {
  final String id;
  final String name;
  final String email;
  final String type;
  final String message;
  final String date;

  const Enquiry({
    required this.name,
    required this.email,
    required this.type,
    required this.message,
    required this.date,
    this.id = '',
  });

  factory Enquiry.fromJson(Map<String, dynamic> json) => Enquiry(
        id: '${json['id'] ?? ''}',
        name: '${json['name']}',
        email: '${json['email']}',
        type: '${json['type']}',
        message: '${json['message']}',
        date: '${json['date'] ?? ''}',
      );
}

/// Certificate record with a public verification URL.
class Certificate {
  final String id;
  final String code;
  final String learnerName;
  final String courseTitle;
  final String issuedAt;
  final String verifyUrl;

  const Certificate({
    required this.id,
    required this.code,
    required this.learnerName,
    required this.courseTitle,
    required this.issuedAt,
    required this.verifyUrl,
  });

  factory Certificate.fromJson(Map<String, dynamic> json) {
    final code = '${json['code']}';
    return Certificate(
      id: '${json['id'] ?? code}',
      code: code,
      learnerName: '${json['learner_name'] ?? ''}',
      courseTitle: '${json['course_title'] ?? ''}',
      issuedAt: '${json['issued_at'] ?? ''}',
      verifyUrl: '${json['verify_url'] ?? ''}',
    );
  }
}

class QuizAttempt {
  final String id;
  final String courseId;
  final int score;
  final int total;
  final bool passed;
  final String submittedAt;
  final List<int> answers;
  final List<int?> correct;

  const QuizAttempt({
    required this.id,
    required this.courseId,
    required this.score,
    required this.total,
    required this.passed,
    required this.submittedAt,
    required this.answers,
    required this.correct,
  });

  double get ratio => total == 0 ? 0 : score / total;

  factory QuizAttempt.fromJson(Map<String, dynamic> json) {
    final answers = [
      for (final a in (json['answers'] as List?) ?? const [])
        (a as num).toInt(),
    ];
    final correct = [
      for (final c in (json['correct'] as List?) ?? const [])
        c == null ? null : (c as num).toInt(),
    ];
    return QuizAttempt(
      id: '${json['id'] ?? ''}',
      courseId: '${json['course_id'] ?? ''}',
      score: (json['score'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      passed: json['passed'] == true,
      submittedAt: '${json['submitted_at'] ?? ''}',
      answers: answers,
      correct: correct,
    );
  }
}

/// Individual lesson item inside a course.
class CourseLesson {
  final String id;
  final String courseId;
  final int moduleIndex;
  final String title;
  final String lessonType; // 'video', 'pdf', 'reading', 'quiz'
  final int durationMinutes;
  final String contentMarkdown;
  final String? videoUrl;
  final String? resourcePath;
  final int sortOrder;

  const CourseLesson({
    required this.id,
    required this.courseId,
    required this.moduleIndex,
    required this.title,
    required this.lessonType,
    required this.durationMinutes,
    this.contentMarkdown = '',
    this.videoUrl,
    this.resourcePath,
    this.sortOrder = 0,
  });

  bool get isVideo => lessonType == 'video';
  bool get isQuiz => lessonType == 'quiz';
  bool get hasStorageVideo =>
      videoUrl != null &&
      videoUrl!.isNotEmpty &&
      !videoUrl!.startsWith('http://') &&
      !videoUrl!.startsWith('https://');

  factory CourseLesson.fromJson(Map<String, dynamic> json) => CourseLesson(
        id: '${json['id']}',
        courseId: '${json['course_id'] ?? ''}',
        moduleIndex: (json['module_index'] as num?)?.toInt() ?? 1,
        title: '${json['title'] ?? ''}',
        lessonType: '${json['lesson_type'] ?? 'video'}',
        durationMinutes: (json['duration_minutes'] as num?)?.toInt() ?? 15,
        contentMarkdown: '${json['content_markdown'] ?? ''}',
        videoUrl: json['video_url']?.toString(),
        resourcePath: json['resource_path']?.toString(),
        sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      );
}
