use super::io_error;
use crate::StoreError;
use rusqlite::{Connection, Params, Row};
use serde::Serialize;
use serde_json::{Map, Value};
use std::io::Write;

pub(super) enum Object<'a> {
    Collected(&'a mut Map<String, Value>),
    Streaming(Sequence<'a>),
}

impl Object<'_> {
    pub(super) fn field(&mut self, key: &str, value: Value) -> Result<(), StoreError> {
        match self {
            Self::Collected(fields) => {
                fields.insert(key.to_owned(), value);
                Ok(())
            }
            Self::Streaming(fields) => {
                fields.key(key)?;
                fields.json(&value)
            }
        }
    }

    pub(super) fn object<T>(
        &mut self,
        key: &str,
        fill: impl FnOnce(&mut Object<'_>) -> Result<T, StoreError>,
    ) -> Result<T, StoreError> {
        match self {
            Self::Collected(fields) => {
                let (value, result) = collect(fill)?;
                fields.insert(key.to_owned(), value);
                Ok(result)
            }
            Self::Streaming(fields) => {
                fields.key(key)?;
                stream(fields.writer, fill)
            }
        }
    }

    pub(super) fn rows(
        &mut self,
        key: &str,
        conn: &Connection,
        sql: &str,
        params: impl Params,
        mut map: impl FnMut(&Row<'_>) -> Result<Value, StoreError>,
    ) -> Result<u32, StoreError> {
        let mut statement = conn.prepare(sql)?;
        let mut rows = statement.query(params)?;
        let mut count: u32 = 0;
        self.array(key, |items| {
            while let Some(row) = rows.next()? {
                items.push(map(row)?)?;
                count = count.saturating_add(1);
            }
            Ok(())
        })?;
        Ok(count)
    }

    fn array(
        &mut self,
        key: &str,
        fill: impl FnOnce(&mut Array<'_>) -> Result<(), StoreError>,
    ) -> Result<(), StoreError> {
        match self {
            Self::Collected(fields) => {
                let mut items = Vec::new();
                fill(&mut Array::Collected(&mut items))?;
                fields.insert(key.to_owned(), Value::Array(items));
                Ok(())
            }
            Self::Streaming(fields) => {
                fields.key(key)?;
                fields.bytes(b"[")?;
                fill(&mut Array::Streaming(Sequence::new(fields.writer)))?;
                fields.bytes(b"]")
            }
        }
    }
}

enum Array<'a> {
    Collected(&'a mut Vec<Value>),
    Streaming(Sequence<'a>),
}

impl Array<'_> {
    fn push(&mut self, value: Value) -> Result<(), StoreError> {
        match self {
            Self::Collected(items) => {
                items.push(value);
                Ok(())
            }
            Self::Streaming(items) => {
                items.next()?;
                items.json(&value)
            }
        }
    }
}

pub(super) struct Sequence<'a> {
    writer: &'a mut dyn Write,
    first: bool,
}

impl<'a> Sequence<'a> {
    fn new(writer: &'a mut dyn Write) -> Self {
        Self {
            writer,
            first: true,
        }
    }

    fn next(&mut self) -> Result<(), StoreError> {
        if !self.first {
            self.bytes(b",")?;
        }
        self.first = false;
        Ok(())
    }

    fn key(&mut self, key: &str) -> Result<(), StoreError> {
        self.next()?;
        self.json(key)?;
        self.bytes(b":")
    }

    fn json(&mut self, value: &(impl Serialize + ?Sized)) -> Result<(), StoreError> {
        serde_json::to_writer(&mut self.writer, value).map_err(|_| io_error())
    }

    fn bytes(&mut self, bytes: &[u8]) -> Result<(), StoreError> {
        self.writer.write_all(bytes).map_err(|_| io_error())
    }
}

pub(super) fn collect<T>(
    fill: impl FnOnce(&mut Object<'_>) -> Result<T, StoreError>,
) -> Result<(Value, T), StoreError> {
    let mut fields = Map::new();
    let result = fill(&mut Object::Collected(&mut fields))?;
    Ok((Value::Object(fields), result))
}

pub(super) fn stream<T>(
    writer: &mut dyn Write,
    fill: impl FnOnce(&mut Object<'_>) -> Result<T, StoreError>,
) -> Result<T, StoreError> {
    writer.write_all(b"{").map_err(|_| io_error())?;
    let result = fill(&mut Object::Streaming(Sequence::new(writer)))?;
    writer.write_all(b"}").map_err(|_| io_error())?;
    Ok(result)
}
