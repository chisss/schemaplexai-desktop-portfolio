use crate::model::ExecutionLedgerEvent;

pub struct ExecutionLedger {
    events: Vec<ExecutionLedgerEvent>,
}

impl ExecutionLedger {
    pub fn new() -> Self {
        Self { events: Vec::new() }
    }

    pub fn record(&mut self, event: ExecutionLedgerEvent) {
        self.events.push(event);
    }

    pub fn len(&self) -> usize {
        self.events.len()
    }

    pub fn is_empty(&self) -> bool {
        self.events.is_empty()
    }

    pub fn events(&self) -> &[ExecutionLedgerEvent] {
        &self.events
    }
}

#[cfg(test)]
mod tests {
    use super::ExecutionLedger;
    use crate::model::{ExecutionEventKind, ExecutionLedgerEvent};

    #[test]
    fn new_ledger_starts_empty() {
        let ledger = ExecutionLedger::new();

        assert_eq!(ledger.len(), 0);
    }

    #[test]
    fn record_appends_event() {
        let mut ledger = ExecutionLedger::new();

        ledger.record(ExecutionLedgerEvent {
            id: "evt_1".to_string(),
            project_id: "project_1".to_string(),
            conversation_id: "conv_1".to_string(),
            kind: ExecutionEventKind::ToolPlan,
            summary: "Plan file patch".to_string(),
            created_at: "2026-05-20T10:00:00+08:00".to_string(),
        });

        assert_eq!(ledger.len(), 1);
        assert_eq!(ledger.events()[0].summary, "Plan file patch");
    }
}
