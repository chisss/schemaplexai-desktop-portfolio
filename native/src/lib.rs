pub mod api;
pub mod commands;
pub mod error;
mod frb_generated; /* AUTO INJECTED BY flutter_rust_bridge. This line may not be accurate, and you can change it according to your needs. */
pub mod ledger;
pub mod model;
pub mod policy;

pub fn version() -> &'static str {
    "0.1.0"
}

#[cfg(test)]
mod tests {
    use super::version;

    #[test]
    fn exposes_version() {
        assert_eq!(version(), "0.1.0");
    }
}
