import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../core/dates.dart';
import '../models/assignment.dart';
import '../models/blockout.dart';
import '../models/catalog.dart';
import '../models/member.dart';
import '../models/service_event.dart';
import '../models/team_config.dart';
import '../scheduler/auto_scheduler.dart';

/// All Firestore reads and writes in one place.
///
/// Collections:
///   users/{uid}                              AppUser
///   users/{uid}/blockouts/{id}               Blockout
///   config/teams                             TeamConfig (min / max overrides)
///   services/{id}                            ServiceEvent
///   services/{id}/assignments/{pos}_{index}  Assignment
class FirestoreRepository {
  FirestoreRepository([FirebaseFirestore? db]) : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _services => _db.collection('services');
  DocumentReference<Map<String, dynamic>> get _teamConfig => _db.collection('config').doc('teams');
  DocumentReference<Map<String, dynamic>> get _catalog => _db.collection('config').doc('catalog');

  // ---------------- People ----------------

  /// Creates a 'pending' profile the first time someone signs in.
  /// [name] is the name from the sign-up form, when there is one.
  Future<void> ensureUserDoc(User user, {String? name}) async {
    final ref = _users.doc(user.uid);
    final snap = await ref.get();
    if (snap.exists) return;
    final displayName = (name?.trim().isNotEmpty ?? false) ? name!.trim() : user.displayName?.trim();
    await ref.set({
      'name': (displayName?.isNotEmpty ?? false) ? displayName : (user.email ?? 'New member'),
      'email': user.email ?? '',
      'role': Role.pending.name,
      'leads': <String>[],
      'positions': <String>[],
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<AppUser?> watchUser(String uid) =>
      _users.doc(uid).snapshots().map((s) => s.exists ? AppUser.fromDoc(s) : null);

  Stream<List<AppUser>> watchMembers() => _users.orderBy('name').snapshots().map(
        (q) => q.docs.map(AppUser.fromDoc).toList(),
      );

  Future<void> updateMember(AppUser m) => _users.doc(m.uid).update({
        'name': m.name,
        'role': m.role.name,
        'leads': m.role == Role.lead ? m.leads : <String>[],
        'positions': m.positions,
      });

  Future<void> updateMyName(String uid, String name) => _users.doc(uid).update({'name': name.trim()});

  /// The end of the first-time sign-up: their name and what they asked to serve
  /// as. The Admin sees this when approving them.
  Future<void> submitSignUp(String uid, {required String name, required List<String> requested}) =>
      _users.doc(uid).update({'name': name.trim(), 'requested': requested, 'onboarded': true});

  /// Lets someone waiting for approval go back and change their sign-up answers.
  Future<void> reopenSignUp(String uid) => _users.doc(uid).update({'onboarded': false});

  /// Admin: takes someone off SSS (or turns down a sign-up). They come off
  /// every upcoming Sunday too, so no roster shows a "Removed member".
  Future<void> removeMember(String uid) async {
    final upcoming = await _db.collectionGroup('assignments').where('date', isGreaterThanOrEqualTo: todayKey()).get();
    final batch = _db.batch();
    for (final d in upcoming.docs.where((d) => d.data()['memberId'] == uid)) {
      batch.delete(d.reference);
    }
    batch.delete(_users.doc(uid));
    await batch.commit();
  }

  /// Removes the signed-in person's profile and blockouts (for "Delete account").
  Future<void> deleteMyData(String uid) async {
    final blockouts = await _users.doc(uid).collection('blockouts').get();
    final batch = _db.batch();
    for (final d in blockouts.docs) {
      batch.delete(d.reference);
    }
    batch.delete(_users.doc(uid));
    await batch.commit();
  }

  // ---------------- Team sizes ----------------

  Stream<TeamConfig> watchTeamConfig() =>
      _teamConfig.snapshots().map((s) => TeamConfig.fromMap(s.data()));

  Future<TeamConfig> getTeamConfig() async => TeamConfig.fromMap((await _teamConfig.get()).data());

  Future<void> setLimits(String positionId, PositionLimits limits) => _teamConfig.set({
        'limits': {positionId: limits.toMap()},
      }, SetOptions(merge: true));

  // ---------------- Event types, extra teams and roles ----------------

  Stream<Catalog> watchCatalog() => _catalog.snapshots().map((s) => Catalog.fromMap(s.data()));

  /// Saves the Admin's event types, teams and roles, and lets the people they
  /// picked serve the new roles ([grants]: uid → role ids).
  Future<void> saveCatalog(Catalog c, {Map<String, Set<String>> grants = const {}}) async {
    final batch = _db.batch();
    batch.set(_catalog, c.toMap());
    for (final e in grants.entries) {
      if (e.value.isEmpty) continue;
      batch.update(_users.doc(e.key), {'positions': FieldValue.arrayUnion(e.value.toList())});
    }
    await batch.commit();
  }

  // ---------------- Blockouts ----------------

  Stream<List<Blockout>> watchMyBlockouts(String uid) => _users
      .doc(uid)
      .collection('blockouts')
      .orderBy('start')
      .snapshots()
      .map((q) => q.docs.map(Blockout.fromDoc).toList());

  /// Everyone's blockouts. Leaders only (see firestore.rules).
  Stream<List<Blockout>> watchAllBlockouts() => _db
      .collectionGroup('blockouts')
      .snapshots()
      .map((q) => q.docs.map(Blockout.fromDoc).toList());

  Future<void> addBlockout(String uid, Blockout b) => _users.doc(uid).collection('blockouts').add(b.toMap());

  Future<void> deleteBlockout(String uid, String id) => _users.doc(uid).collection('blockouts').doc(id).delete();

  // ---------------- Sundays ----------------

  /// Leaders see drafts too; members only see published Sundays.
  Stream<List<ServiceEvent>> watchServices({required bool includeDrafts, String? fromDay}) {
    Query<Map<String, dynamic>> q = _services;
    if (!includeDrafts) q = q.where('published', isEqualTo: true);
    q = q.where('date', isGreaterThanOrEqualTo: fromDay ?? todayKey()).orderBy('date');
    return q.snapshots().map((s) => s.docs.map(ServiceEvent.fromDoc).toList());
  }

  Stream<ServiceEvent?> watchService(String id) =>
      _services.doc(id).snapshots().map((s) => s.exists ? ServiceEvent.fromDoc(s) : null);

  /// Creates a Sunday (or another kind of event) as a draft. Each kind of
  /// event exists once per day (see [ServiceEvent.idFor]).
  Future<String> createService(String date, {EventType? type}) async {
    final t = type ?? catalog.eventType(EventType.sunday);
    final id = ServiceEvent.idFor(date, t.id);
    await _services.doc(id).set(
          ServiceEvent(id: id, date: date, type: t.id, title: t.name).toMap()..['createdAt'] = FieldValue.serverTimestamp(),
        );
    return id;
  }

  Future<void> setSlotCount(String serviceId, String positionId, int count) => _services.doc(serviceId).update({
        'slotCounts.$positionId': count,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  /// Publishes the Sunday: members can now see it and their requests.
  Future<void> publishService(String serviceId) async {
    final batch = _db.batch();
    batch.update(_services.doc(serviceId), {'published': true});
    final assignments = await _services.doc(serviceId).collection('assignments').get();
    for (final d in assignments.docs) {
      batch.update(d.reference, {'published': true});
    }
    await batch.commit();
  }

  // ---------------- Rosters ----------------

  Stream<List<Assignment>> watchAssignments(String serviceId) => _services
      .doc(serviceId)
      .collection('assignments')
      .snapshots()
      .map((q) => q.docs.map(Assignment.fromDoc).toList());

  /// Every assignment from [fromDay] onwards, across all Sundays. Leaders only.
  /// Used for fair rotation and the "Sudden changes" list.
  Stream<List<Assignment>> watchAssignmentsFrom(String fromDay) => _db
      .collectionGroup('assignments')
      .where('date', isGreaterThanOrEqualTo: fromDay)
      .snapshots()
      .map((q) => q.docs.map(Assignment.fromDoc).toList());

  /// The signed-in person's published assignments ("My schedule").
  Stream<List<Assignment>> watchMyAssignments(String uid) => _db
      .collectionGroup('assignments')
      .where('memberId', isEqualTo: uid)
      .where('published', isEqualTo: true)
      .orderBy('date')
      .snapshots()
      .map((q) => q.docs.map(Assignment.fromDoc).toList());

  DocumentReference<Map<String, dynamic>> _slotRef(String serviceId, String positionId, int index) =>
      _services.doc(serviceId).collection('assignments').doc(Assignment.docIdFor(positionId, index));

  /// Puts [memberId] in a slot. They get a request (pending) unless they put themselves in.
  Future<void> assign({
    required ServiceEvent service,
    required String positionId,
    required int slotIndex,
    required String memberId,
    required String byUid,
  }) {
    final found = positionById(positionId);
    final a = Assignment(
      serviceId: service.id,
      date: service.date,
      teamId: found.team.id,
      groupId: found.team.groupId,
      positionId: positionId,
      slotIndex: slotIndex,
      memberId: memberId,
      status: memberId == byUid ? AssignmentStatus.accepted : AssignmentStatus.pending,
      published: service.published,
    );
    return _slotRef(service.id, positionId, slotIndex).set({
      ...a.toMap(),
      'assignedBy': byUid,
      'assignedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> clearSlot(String serviceId, String positionId, int slotIndex) =>
      _slotRef(serviceId, positionId, slotIndex).delete();

  /// Accept or decline your own request ("Can't make it" = decline).
  Future<void> respond(Assignment a, AssignmentStatus status) =>
      _slotRef(a.serviceId, a.positionId, a.slotIndex).update({
        'status': status.name,
        'respondedAt': FieldValue.serverTimestamp(),
      });

  /// Writes an auto-schedule plan (one or many Sundays) in batches.
  Future<int> applyPlans(List<ServicePlan> plans, Map<String, ServiceEvent> servicesById, String byUid) async {
    var count = 0;
    var batch = _db.batch();
    var inBatch = 0;
    for (final plan in plans) {
      final service = servicesById[plan.serviceId]!;
      for (final pick in plan.picks) {
        final found = positionById(pick.positionId);
        final a = Assignment(
          serviceId: service.id,
          date: service.date,
          teamId: found.team.id,
          groupId: found.team.groupId,
          positionId: pick.positionId,
          slotIndex: pick.slotIndex,
          memberId: pick.memberId,
          status: pick.memberId == byUid ? AssignmentStatus.accepted : AssignmentStatus.pending,
          published: service.published,
        );
        batch.set(_slotRef(service.id, pick.positionId, pick.slotIndex), {
          ...a.toMap(),
          'assignedBy': byUid,
          'assignedAt': FieldValue.serverTimestamp(),
          'auto': true,
        });
        count++;
        if (++inBatch == 400) {
          await batch.commit();
          batch = _db.batch();
          inBatch = 0;
        }
      }
    }
    if (inBatch > 0) await batch.commit();
    return count;
  }
}
