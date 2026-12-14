use std::io::{self, BufRead, Write};
use std::time::Instant;

use serde::de::{DeserializeOwned, Error as _};
use serde::{Deserialize, Deserializer, Serialize};
use serde_json::Value;

const MAX_LINE_BYTES: usize = 128 * 1024;
const MAX_ID_BYTES: usize = 128;

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct TextRequest {
    #[serde(deserialize_with = "deserialize_id")]
    pub id: String,
    pub text: String,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub struct ExtractRequest {
    #[serde(deserialize_with = "deserialize_id")]
    pub id: String,
    pub prompt: String,
}

#[derive(Deserialize)]
struct ObjectId {
    id: String,
}

pub struct Rejection {
    pub id: Option<String>,
    pub code: &'static str,
}

enum Line {
    Bytes,
    Oversized,
    Eof,
}

pub fn write_json(writer: &mut impl Write, response: &impl Serialize) -> io::Result<()> {
    serde_json::to_writer(&mut *writer, response)?;
    writer.write_all(b"\n")?;
    writer.flush()
}

pub fn inputs<T: DeserializeOwned, R: Serialize>(
    mut reader: impl BufRead,
    writer: &mut impl Write,
    mut respond: impl FnMut(Result<T, Rejection>, Instant) -> R,
) -> io::Result<()> {
    let mut line = Vec::new();
    loop {
        let request = match bounded_line(&mut reader, &mut line)? {
            Line::Bytes => parse_request(&line),
            Line::Oversized => Err(Rejection {
                id: None,
                code: "line_too_large",
            }),
            Line::Eof => return Ok(()),
        };
        write_json(writer, &respond(request, Instant::now()))?;
    }
}

fn bounded_line(reader: &mut impl BufRead, line: &mut Vec<u8>) -> io::Result<Line> {
    line.clear();
    let mut oversized = false;
    loop {
        let chunk = reader.fill_buf()?;
        if chunk.is_empty() {
            return Ok(if oversized {
                Line::Oversized
            } else if line.is_empty() {
                Line::Eof
            } else {
                Line::Bytes
            });
        }
        let newline = chunk.iter().position(|&byte| byte == b'\n');
        let payload = newline.unwrap_or(chunk.len());
        if !oversized {
            if line.len() + payload > MAX_LINE_BYTES {
                oversized = true;
            } else if let Some(bytes) = chunk.get(..payload) {
                line.extend_from_slice(bytes);
            }
        }
        reader.consume(payload + usize::from(newline.is_some()));
        if newline.is_some() {
            return Ok(if oversized {
                Line::Oversized
            } else {
                Line::Bytes
            });
        }
    }
}

fn parse_request<T: DeserializeOwned>(line: &[u8]) -> Result<T, Rejection> {
    // Serde's struct decoder also accepts positional fields from a JSON array.
    let is_object = line.iter().find(|byte| !byte.is_ascii_whitespace()) == Some(&b'{');
    if is_object && let Ok(request) = serde_json::from_slice(line) {
        return Ok(request);
    }
    serde_json::from_slice::<Value>(line).map_err(|_| Rejection {
        id: None,
        code: "invalid_json",
    })?;
    let id = if is_object {
        serde_json::from_slice::<ObjectId>(line)
            .ok()
            .map(|object| object.id)
            .filter(|id| valid_id(id))
    } else {
        None
    };
    Err(Rejection {
        id,
        code: "invalid_request",
    })
}

fn valid_id(id: &str) -> bool {
    !id.is_empty() && id.len() <= MAX_ID_BYTES
}

fn deserialize_id<'de, D: Deserializer<'de>>(deserializer: D) -> Result<String, D::Error> {
    let id = String::deserialize(deserializer)?;
    if valid_id(&id) {
        return Ok(id);
    }
    Err(D::Error::custom("invalid id"))
}

#[cfg(test)]
mod tests {
    use std::io::{self, BufReader, Write};

    use serde_json::{Value, json};

    use super::{MAX_LINE_BYTES, Rejection, TextRequest, inputs};

    #[derive(Default)]
    struct RecordingWriter {
        bytes: Vec<u8>,
        flushes: usize,
    }

    impl Write for RecordingWriter {
        fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
            self.bytes.write(bytes)
        }

        fn flush(&mut self) -> io::Result<()> {
            self.flushes += 1;
            Ok(())
        }
    }

    #[test]
    fn rejects_bad_lines_flushes_each_response_and_recovers()
    -> Result<(), Box<dyn std::error::Error>> {
        let mut incoming = b"{\xff}\n{\"id\":\"one\",\"text\":0}\r\n".to_vec();
        incoming.extend_from_slice(
            br#"["arr-2","hola"]
{"id":"A","id":"B","text":"hola"}
{"id":"extra","text":"hola","unknown":true}
"#,
        );
        incoming.extend(std::iter::repeat_n(b'x', MAX_LINE_BYTES + 1));
        incoming.extend_from_slice(b"\n{\"id\":\"two\",\"text\":\"hello\"}");
        let mut writer = RecordingWriter::default();
        inputs(
            BufReader::with_capacity(32, incoming.as_slice()),
            &mut writer,
            |request: Result<TextRequest, Rejection>, _| match request {
                Ok(request) => json!({"id": request.id, "text": request.text}),
                Err(failure) => json!({"id": failure.id, "error": failure.code}),
            },
        )?;
        let lines: Vec<Value> = String::from_utf8(writer.bytes)?
            .lines()
            .map(serde_json::from_str)
            .collect::<Result<_, _>>()?;
        assert_eq!(writer.flushes, 7);
        assert_eq!(
            lines,
            vec![
                json!({"id": null, "error": "invalid_json"}),
                json!({"id": "one", "error": "invalid_request"}),
                json!({"id": null, "error": "invalid_request"}),
                json!({"id": null, "error": "invalid_request"}),
                json!({"id": "extra", "error": "invalid_request"}),
                json!({"id": null, "error": "line_too_large"}),
                json!({"id": "two", "text": "hello"}),
            ]
        );
        Ok(())
    }
}
