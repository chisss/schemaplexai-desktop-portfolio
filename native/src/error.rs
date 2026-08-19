use std::fmt::{self, Display, Formatter};

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum DesktopError {
    NotReady(&'static str),
    InvalidInput(String),
    FileTooLarge(String),
    IoError(String),
    UnsupportedContent(String),
}

impl Display for DesktopError {
    fn fmt(&self, f: &mut Formatter<'_>) -> fmt::Result {
        match self {
            Self::NotReady(message) => write!(f, "not ready: {message}"),
            Self::InvalidInput(message) => write!(f, "invalid input: {message}"),
            Self::FileTooLarge(message) => write!(f, "file too large: {message}"),
            Self::IoError(message) => write!(f, "io error: {message}"),
            Self::UnsupportedContent(message) => write!(f, "unsupported content: {message}"),
        }
    }
}

impl std::error::Error for DesktopError {}

pub type DesktopResult<T> = Result<T, DesktopError>;

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DesktopOperationError {
    pub code: String,
    pub message: String,
}

impl From<DesktopError> for DesktopOperationError {
    fn from(error: DesktopError) -> Self {
        let code = match error {
            DesktopError::NotReady(_) => "not_ready",
            DesktopError::InvalidInput(_) => "invalid_input",
            DesktopError::FileTooLarge(_) => "file_too_large",
            DesktopError::IoError(_) => "io_error",
            DesktopError::UnsupportedContent(_) => "unsupported_content",
        };

        Self {
            code: code.to_string(),
            message: error.to_string(),
        }
    }
}
