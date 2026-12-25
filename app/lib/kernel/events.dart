import 'day.dart';
import 'entry.dart';

/// Wird nach dem Speichern an die Plugins verteilt, auch beim Rückgängigmachen.
sealed class KernelEvent {
  const KernelEvent(this.entry);
  final Entry entry;
}

class EntryCreated extends KernelEvent {
  const EntryCreated(super.entry);
}

/// Kann für denselben Tag mehrmals kommen, dann gelten die neuen Werte.
class EntryCompleted extends KernelEvent {
  const EntryCompleted(super.entry, this.day, this.value);
  final Day day;
  final Map<String, Object?> value;
}

class EntryUncompleted extends KernelEvent {
  const EntryUncompleted(super.entry, this.day);
  final Day day;
}
