use crate::{ApiError, App, Timestamp};
use pulsys_store::{ExportCounts, ExportInput, StoreError};
use std::{
    fs,
    io::{BufWriter, Write},
    path::{Path, PathBuf},
};
use tempfile::Builder;

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct ExportReceipt {
    pub path: String,
    pub generated_at_ms: i64,
    pub bytes: i64,
    pub records: i64,
    pub events: i64,
    pub evaluations: i64,
    pub telemetry: i64,
}

pub fn export_json(app: &App, include_telemetry: bool) -> Result<ExportReceipt, ApiError> {
    let now = app.now()?;
    let exports = export_directory(&app.private_dir)?;
    let file_name = export_name(app, now)?;
    let target = exports.join(file_name);
    let path = target
        .to_str()
        .ok_or_else(|| file_error("The export path could not be represented"))?
        .to_owned();
    let (bytes, counts) = write_export(app, include_telemetry, now, &exports, &target)?;
    Ok(ExportReceipt {
        path,
        generated_at_ms: now.millis(),
        bytes,
        records: i64::from(counts.records),
        events: i64::from(counts.events),
        evaluations: i64::from(counts.evaluations),
        telemetry: i64::from(counts.telemetry_readings),
    })
}

fn export_directory(private_dir: &Path) -> Result<PathBuf, ApiError> {
    let exports = private_dir.join("exports");
    let directory_error = || file_error("The private exports directory could not be opened");
    let private_root = private_dir.canonicalize().map_err(|_| directory_error())?;
    fs::create_dir_all(&exports).map_err(|_| directory_error())?;
    let resolved = exports.canonicalize().map_err(|_| directory_error())?;
    if resolved.parent() != Some(private_root.as_path()) {
        return Err(directory_error());
    }
    Ok(exports)
}

fn export_name(app: &App, now: Timestamp) -> Result<String, ApiError> {
    let iso = now.to_rfc3339();
    let compact: String = iso
        .chars()
        .take_while(|c| *c != '.')
        .filter(|c| c.is_ascii_digit() || *c == 'T')
        .collect();
    let id = app.store.new_id(now)?;
    Ok(format!("pulsys-export-{compact}Z-{id}.json"))
}

fn write_export(
    app: &App,
    include_telemetry: bool,
    now: Timestamp,
    directory: &Path,
    target: &Path,
) -> Result<(i64, ExportCounts), ApiError> {
    let mut temporary = Builder::new()
        .prefix(".pulsys-export-")
        .suffix(".tmp")
        .tempfile_in(directory)
        .map_err(|_| file_error("The temporary export file could not be opened"))?;
    let input = ExportInput {
        include_telemetry: Some(include_telemetry),
        astronaut_key: None,
    };
    let counts = {
        let mut writer = BufWriter::new(temporary.as_file_mut());
        let counts = app
            .store
            .write_export_json(&input, now, &app.app_version, &mut writer)
            .map_err(export_error)?;
        writer
            .flush()
            .map_err(|_| file_error("The export file could not be written"))?;
        counts
    };
    temporary
        .as_file()
        .sync_all()
        .map_err(|_| file_error("The export file could not be synced to disk"))?;
    let metadata = temporary
        .as_file()
        .metadata()
        .map_err(|_| file_error("The export file size could not be read"))?;
    let bytes = i64::try_from(metadata.len())
        .map_err(|_| file_error("The export file size is outside the supported range"))?;
    temporary
        .into_temp_path()
        .persist_noclobber(target)
        .map_err(|_| file_error("The export file could not be published"))?;
    Ok((bytes, counts))
}

fn file_error(message: &str) -> ApiError {
    ApiError::new("storage_error", Some("path"), message)
}

fn export_error(error: StoreError) -> ApiError {
    if error.code == "invalid_value" && error.field.as_deref() == Some("include_telemetry") {
        return ApiError::new(
            "invalid_value",
            Some("include_telemetry"),
            "Telemetry exceeds the export limit. Export again without telemetry.",
        );
    }
    error.into()
}
