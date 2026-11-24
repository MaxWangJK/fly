import 'existing_data.dart';
import '../../shared/domain/priority.dart';

Map<String, Object?> customerJson(Customer value) => {
  'id': value.id,
  'name': value.name,
  'companyName': value.companyName,
  'country': value.country,
  'city': value.city,
  'address': value.address,
  'website': value.website,
  'whatsapp': value.whatsapp,
  'email': value.email,
  'phone': value.phone,
  'facebook': value.facebook,
  'linkedIn': value.linkedIn,
  'alibaba': value.alibaba,
  'instagram': value.instagram,
  'wechat': value.wechat,
  'customsInfo': value.customsInfo,
  'categoryId': value.categoryId,
  'statusId': value.statusId,
  'sourceId': value.sourceId,
  'priority': value.priority.name,
  'notes': value.notes,
  'followUpRecurrence': value.followUpRecurrence.name,
  'nextAction': value.nextAction,
  'nextActionType': value.nextActionType?.name,
  'nextFollowUpDate': value.nextFollowUpDate?.toIso8601String(),
  'lastFollowUpAt': value.lastFollowUpAt?.toIso8601String(),
  'sortOrder': value.sortOrder,
  'createdAt': value.createdAt.toIso8601String(),
  'updatedAt': value.updatedAt.toIso8601String(),
  'deletedAt': value.deletedAt?.toIso8601String(),
  'version': value.version,
};
Customer customerFromJson(Map<String, dynamic> value) {
  return Customer(
    id: value['id'] as String,
    name: value['name'] as String,
    companyName: value['companyName'] as String,
    country: value['country'] as String,
    city: value['city'] as String,
    address: value['address'] as String,
    website: value['website'] as String,
    whatsapp: value['whatsapp'] as String,
    email: value['email'] as String,
    phone: value['phone'] as String,
    facebook: value['facebook'] as String,
    linkedIn: value['linkedIn'] as String,
    alibaba: value['alibaba'] as String,
    instagram: value['instagram'] as String,
    wechat: value['wechat'] as String,
    customsInfo: value['customsInfo'] as String,
    categoryId: value['categoryId'] as String?,
    statusId: value['statusId'] as String?,
    sourceId: value['sourceId'] as String?,
    priority: PriorityLevel.values.byName(value['priority'] as String),
    notes: value['notes'] as String,
    followUpRecurrence: FollowUpRecurrence.values.byName(
      value['followUpRecurrence'] as String,
    ),
    nextAction: value['nextAction'] as String,
    nextActionType: value['nextActionType'] == null
        ? null
        : NextActionType.values.byName(value['nextActionType'] as String),
    nextFollowUpDate: value['nextFollowUpDate'] == null
        ? null
        : DateTime.parse(value['nextFollowUpDate'] as String),
    lastFollowUpAt: value['lastFollowUpAt'] == null
        ? null
        : DateTime.parse(value['lastFollowUpAt'] as String),
    sortOrder: value['sortOrder'] as int,
    createdAt: DateTime.parse(value['createdAt'] as String),
    updatedAt: DateTime.parse(value['updatedAt'] as String),
    deletedAt: value['deletedAt'] == null
        ? null
        : DateTime.parse(value['deletedAt'] as String),
    version: value['version'] as int,
  );
}

Map<String, Object?> taskJson(FlyTask value) => {
  'id': value.id,
  'title': value.title,
  'description': value.description,
  'status': value.status.name,
  'priority': value.priority.name,
  'importance': value.importance,
  'urgency': value.urgency,
  'startDate': value.startDate?.toIso8601String(),
  'dueDate': value.dueDate?.toIso8601String(),
  'isAllDay': value.isAllDay,
  'listId': value.listId,
  'createdAt': value.createdAt.toIso8601String(),
  'updatedAt': value.updatedAt.toIso8601String(),
  'completedAt': value.completedAt?.toIso8601String(),
  'deletedAt': value.deletedAt?.toIso8601String(),
  'sortOrder': value.sortOrder,
  'version': value.version,
  'recurrenceRule': value.recurrenceRule,
  'recurrenceEndAt': value.recurrenceEndAt?.toIso8601String(),
};
FlyTask taskFromJson(Map<String, dynamic> value) {
  return FlyTask(
    id: value['id'] as String,
    title: value['title'] as String,
    description: value['description'] as String,
    status: TaskStatus.values.byName(value['status'] as String),
    priority: TaskPriority.values.byName(value['priority'] as String),
    importance: value['importance'] as bool,
    urgency: value['urgency'] as bool,
    startDate: value['startDate'] == null
        ? null
        : DateTime.parse(value['startDate'] as String),
    dueDate: value['dueDate'] == null
        ? null
        : DateTime.parse(value['dueDate'] as String),
    isAllDay: value['isAllDay'] as bool,
    listId: value['listId'] as String,
    createdAt: DateTime.parse(value['createdAt'] as String),
    updatedAt: DateTime.parse(value['updatedAt'] as String),
    completedAt: value['completedAt'] == null
        ? null
        : DateTime.parse(value['completedAt'] as String),
    deletedAt: value['deletedAt'] == null
        ? null
        : DateTime.parse(value['deletedAt'] as String),
    sortOrder: value['sortOrder'] as int,
    version: value['version'] as int,
    recurrenceRule: value['recurrenceRule'] as String?,
    recurrenceEndAt: value['recurrenceEndAt'] == null
        ? null
        : DateTime.parse(value['recurrenceEndAt'] as String),
  );
}
