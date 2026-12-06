use std::collections::HashMap;
use zbus::message::Header;
use zbus::zvariant::Value;
use zbus::{Connection, Proxy, fdo};

#[derive(Clone, Copy)]
pub enum Action {
    Simulate,
    // Only the isolated test requests this action until the write route is wired.
    #[cfg(test)]
    Write,
}

impl Action {
    fn id(self) -> &'static str {
        match self {
            Self::Simulate => "org.prataos.installer.simulate",
            #[cfg(test)]
            Self::Write => "org.prataos.installer.write",
        }
    }

    fn denial_message(self) -> &'static str {
        match self {
            Self::Simulate => "Polkit denied the simulation",
            #[cfg(test)]
            Self::Write => "Polkit denied writing to the destination disk",
        }
    }
}

pub enum Authorization {
    Approved,
    Dismissed,
}

pub fn caller(header: &Header<'_>) -> fdo::Result<String> {
    header
        .sender()
        .map(ToString::to_string)
        .ok_or_else(|| fdo::Error::AccessDenied("No caller identity from the message bus".into()))
}

pub async fn authorize(
    connection: &Connection,
    caller: &str,
    action: Action,
    allow_interaction: bool,
) -> fdo::Result<Authorization> {
    let authority = Proxy::new(
        connection,
        "org.freedesktop.PolicyKit1",
        "/org/freedesktop/PolicyKit1/Authority",
        "org.freedesktop.PolicyKit1.Authority",
    )
    .await
    .map_err(|_| authorization_unavailable())?;
    let subject = (
        "system-bus-name",
        HashMap::from([("name", Value::from(caller))]),
    );
    let details = HashMap::<&str, &str>::new();
    let flags = u32::from(allow_interaction);
    let ((authorized, challenge, result),): ((bool, bool, HashMap<String, String>),) = authority
        .call(
            "CheckAuthorization",
            &(subject, action.id(), details, flags, ""),
        )
        .await
        .map_err(|_| authorization_unavailable())?;
    if result
        .get("polkit.dismissed")
        .is_some_and(|value| !value.is_empty())
    {
        Ok(Authorization::Dismissed)
    } else if authorized {
        Ok(Authorization::Approved)
    } else {
        let message = if challenge {
            "Polkit authentication required"
        } else {
            action.denial_message()
        };
        Err(fdo::Error::AccessDenied(message.into()))
    }
}

fn authorization_unavailable() -> fdo::Error {
    fdo::Error::Failed("Could not verify authorization with Polkit".into())
}
