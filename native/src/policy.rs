#[derive(Debug, Clone, Copy, PartialEq, Eq)]
#[repr(i32)]
pub enum RiskLevel {
    Low = 0,
    Medium = 1,
    High = 2,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ToolCategory {
    FileRead,
    FileWrite,
    Shell,
    Git,
    DatabaseRead,
    DatabaseWrite,
    Mcp,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ToolPolicy {
    pub category: ToolCategory,
    pub risk: RiskLevel,
    pub approval_required: bool,
}

impl ToolPolicy {
    pub fn default_for(category: ToolCategory) -> Self {
        match category {
            ToolCategory::FileRead | ToolCategory::DatabaseRead => Self {
                category,
                risk: RiskLevel::Low,
                approval_required: false,
            },
            ToolCategory::FileWrite
            | ToolCategory::Shell
            | ToolCategory::Git
            | ToolCategory::Mcp => Self {
                category,
                risk: RiskLevel::Medium,
                approval_required: true,
            },
            ToolCategory::DatabaseWrite => Self {
                category,
                risk: RiskLevel::High,
                approval_required: true,
            },
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{RiskLevel, ToolCategory, ToolPolicy};

    #[test]
    fn database_write_is_high_risk_and_requires_approval() {
        let policy = ToolPolicy::default_for(ToolCategory::DatabaseWrite);

        assert_eq!(policy.risk, RiskLevel::High);
        assert!(policy.approval_required);
    }

    #[test]
    fn file_read_is_low_risk_without_approval() {
        let policy = ToolPolicy::default_for(ToolCategory::FileRead);

        assert_eq!(policy.risk, RiskLevel::Low);
        assert!(!policy.approval_required);
    }
}
