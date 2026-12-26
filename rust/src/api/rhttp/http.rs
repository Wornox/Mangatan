use flutter_rust_bridge::{frb, DartFnFuture};
use futures_util::StreamExt;
use reqwest::header::{HeaderName, HeaderValue};
use reqwest::{Method, Response, Url, Version};
use std::collections::HashMap;
use std::error::Error;
use std::io::ErrorKind;
use std::str::FromStr;
use std::time::Duration;
use tokio_util::sync::CancellationToken;

use crate::api::rhttp::client::{ClientSettings, RequestClient};
use crate::api::rhttp::error::RhttpError;
use crate::frb_generated::{RustAutoOpaque, StreamSink};

pub enum HttpMethod {
    Options,
    Get,
    Post,
    Put,
    Delete,
    Head,
    Trace,
    Connect,
    Patch,
}

impl HttpMethod {
    fn to_method(&self) -> Method {
        match self {
            HttpMethod::Options => Method::OPTIONS,
            HttpMethod::Get => Method::GET,
            HttpMethod::Post => Method::POST,
            HttpMethod::Put => Method::PUT,
            HttpMethod::Delete => Method::DELETE,
            HttpMethod::Head => Method::HEAD,
            HttpMethod::Trace => Method::TRACE,
            HttpMethod::Connect => Method::CONNECT,
            HttpMethod::Patch => Method::PATCH,
        }
    }
}

pub enum HttpHeaders {
    Map(HashMap<String, String>),
    List(Vec<(String, String)>),
}

#[derive(Clone, Copy)]
pub enum HttpExpectBody {
    Text,
    Bytes,
}

pub enum HttpVersion {
    Http09,
    Http10,
    Http11,
    Other,
}

impl HttpVersion {
    fn from_version(version: Version) -> HttpVersion {
        match version {
            Version::HTTP_09 => HttpVersion::Http09,
            Version::HTTP_10 => HttpVersion::Http10,
            Version::HTTP_11 => HttpVersion::Http11,
            _ => HttpVersion::Other,
        }
    }
}

pub struct HttpResponse {
    pub headers: Vec<(String, String)>,
    pub version: HttpVersion,
    pub status_code: u16,
    pub body: HttpResponseBody,
}

#[derive(Clone, Debug)]
pub enum HttpResponseBody {
    Text(String),
    Bytes(Vec<u8>),
    Stream,
}

// It must be async so that frb provides an async context.
pub async fn register_client(settings: ClientSettings) -> Result<RequestClient, RhttpError> {
    register_client_internal(settings)
}

#[frb(sync)]
pub fn register_client_sync(settings: ClientSettings) -> Result<RequestClient, RhttpError> {
    register_client_internal(settings)
}

fn register_client_internal(settings: ClientSettings) -> Result<RequestClient, RhttpError> {
    let client = RequestClient::new(settings)?;
    Ok(client)
}

pub fn cancel_running_requests(client: &RequestClient) {
    client.cancel_token.cancel();
}

struct RequestCancelTokens {
    request_cancel_token: CancellationToken,
    client_cancel_token: CancellationToken,
}

fn build_cancel_tokens(client: Option<RustAutoOpaque<RequestClient>>) -> RequestCancelTokens {
    let client_cancel_token = match client {
        Some(client) => Some(client.try_read().unwrap().cancel_token.clone()),
        None => None,
    }
    .unwrap_or_else(|| CancellationToken::new());

    RequestCancelTokens {
        request_cancel_token: CancellationToken::new(),
        client_cancel_token,
    }
}

pub async fn make_http_request_receive_stream(
    client: Option<RustAutoOpaque<RequestClient>>,
    settings: Option<ClientSettings>,
    method: HttpMethod,
    url: String,
    query: Option<Vec<(String, String)>>,
    headers: Option<HttpHeaders>,
    body: Option<Vec<u8>>,
    stream_sink: StreamSink<Vec<u8>>,
    on_response: impl Fn(HttpResponse) -> DartFnFuture<()>,
    on_error: impl Fn(RhttpError) -> DartFnFuture<()>,
    on_cancel_token: impl Fn(CancellationToken) -> DartFnFuture<()>,
    cancelable: bool,
) -> Result<(), RhttpError> {
    let cancel_tokens = build_cancel_tokens(client.clone());

    if cancelable {
        on_cancel_token(cancel_tokens.request_cancel_token.clone()).await;
    }

    tokio::select! {
        _ = cancel_tokens.request_cancel_token.cancelled() => Err(RhttpError::RhttpCancelError),
        _ = cancel_tokens.client_cancel_token.cancelled() => Err(RhttpError::RhttpCancelError),
        _ = make_http_request_receive_stream_inner(
            client,
            settings,
            method,
            url.to_owned(),
            query,
            headers,
            body,
            stream_sink,
            on_response,
            on_error,
        ) => Ok(()),
    }
}

async fn make_http_request_receive_stream_inner(
    client: Option<RustAutoOpaque<RequestClient>>,
    settings: Option<ClientSettings>,
    method: HttpMethod,
    url: String,
    query: Option<Vec<(String, String)>>,
    headers: Option<HttpHeaders>,
    body: Option<Vec<u8>>,
    stream_sink: StreamSink<Vec<u8>>,
    on_response: impl Fn(HttpResponse) -> DartFnFuture<()>,
    on_error: impl Fn(RhttpError) -> DartFnFuture<()>,
) -> Result<(), RhttpError> {
    let response =
        make_http_request_helper(client, settings, method, url, query, headers, body, None).await;

    let response = match response {
        Ok(_) => response,
        Err(e) => {
            on_error(e.clone()).await;
            Err(e)
        }
    }?;

    let http_response = HttpResponse {
        headers: header_to_vec(response.headers()),
        version: HttpVersion::from_version(response.version()),
        status_code: response.status().as_u16(),
        body: HttpResponseBody::Stream,
    };

    on_response(http_response).await;

    let mut stream = response.bytes_stream();

    while let Some(chunk) = stream.next().await {
        let chunk = chunk.map_err(|e| {
            let _ = stream_sink.add_error(RhttpError::RhttpUnknownError(e.to_string()));
            RhttpError::RhttpUnknownError(e.to_string())
        })?;

        stream_sink.add(chunk.to_vec()).map_err(|e| {
            let _ = stream_sink.add_error(RhttpError::RhttpUnknownError(e.to_string()));
            RhttpError::RhttpUnknownError(e.to_string())
        })?;
    }

    Ok(())
}

/// Waits before each repeat of a request that the server dropped unanswered.
/// The first repeat covers a reused connection that had gone stale, so it does
/// not wait; the second gives a server that is shedding load a moment.
const DROPPED_REQUEST_RETRY_DELAYS: [Duration; 2] = [Duration::ZERO, Duration::from_millis(1000)];

/// Sends [request], repeating it on a new connection when the server closed
/// the connection without answering.
///
/// A server may close a kept-alive connection at any moment, also while the
/// next request is on its way. The request then fails although nothing is
/// wrong with the site. HTTP leaves the repeat to the client (RFC 9112, 9.3.1),
/// and only for methods that are safe to send twice.
async fn execute_with_retry(
    client: &RequestClient,
    request: reqwest::Request,
) -> Result<Response, reqwest::Error> {
    let repeatable = matches!(
        *request.method(),
        Method::GET | Method::HEAD | Method::OPTIONS
    );
    let spare = if repeatable {
        request.try_clone()
    } else {
        None
    };

    let mut result = client.client.execute(request).await;
    let Some(spare) = spare else { return result };

    for delay in DROPPED_REQUEST_RETRY_DELAYS {
        match &result {
            Err(e) if is_dropped_connection(e) => {}
            _ => return result,
        }
        tokio::time::sleep(delay).await;
        let Some(repeat) = spare.try_clone() else {
            return result;
        };
        result = client.fresh_client.execute(repeat).await;
    }
    result
}

/// Whether the connection was made but ended before a response arrived.
fn is_dropped_connection(error: &reqwest::Error) -> bool {
    if error.is_connect() || error.is_timeout() {
        return false;
    }
    let mut source = error.source();
    while let Some(cause) = source {
        if let Some(e) = cause.downcast_ref::<hyper::Error>() {
            if e.is_incomplete_message() {
                return true;
            }
        }
        if let Some(e) = cause.downcast_ref::<std::io::Error>() {
            return matches!(
                e.kind(),
                ErrorKind::UnexpectedEof
                    | ErrorKind::ConnectionReset
                    | ErrorKind::ConnectionAborted
                    | ErrorKind::BrokenPipe
            );
        }
        source = cause.source();
    }
    false
}

/// This function is used to make an HTTP request without any response handling.
async fn make_http_request_helper(
    client: Option<RustAutoOpaque<RequestClient>>,
    settings: Option<ClientSettings>,
    method: HttpMethod,
    url: String,
    query: Option<Vec<(String, String)>>,
    headers: Option<HttpHeaders>,
    body: Option<Vec<u8>>,
    expect_body: Option<HttpExpectBody>,
) -> Result<Response, RhttpError> {
    let client: RequestClient = match client {
        Some(client) => client.try_read().unwrap().clone(),
        None => match settings {
            Some(settings) => RequestClient::new(settings)
                .map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?,
            None => RequestClient::new_default(),
        },
    };

    let request = {
        let mut url = Url::parse(&url).map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?;

        // Add query parameters to URL
        if let Some(query) = query {
            let mut pairs = url.query_pairs_mut();
            for (k, v) in query {
                pairs.append_pair(&k, &v);
            }
            drop(pairs);
        }

        let mut request = client.client.request(method.to_method(), url);

        match headers {
            Some(HttpHeaders::Map(map)) => {
                for (k, v) in map {
                    let header_name = HeaderName::from_str(&k)
                        .map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?;
                    let header_value = HeaderValue::from_str(&v)
                        .map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?;
                    request = request.header(header_name, header_value);
                }
            }
            Some(HttpHeaders::List(list)) => {
                for (k, v) in list {
                    let header_name = HeaderName::from_str(&k)
                        .map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?;
                    let header_value = HeaderValue::from_str(&v)
                        .map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?;
                    request = request.header(header_name, header_value);
                }
            }
            None => (),
        };
        request = match body {
            Some(body) => request.body(body),
            None => request,
        };

        request
            .build()
            .map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?
    };

    let response = execute_with_retry(&client, request).await.map_err(|e| {
        if e.is_redirect() {
            RhttpError::RhttpRedirectError
        } else if e.is_timeout() {
            RhttpError::RhttpTimeoutError
        } else {
            // We use the debug string because it contains more information
            let inner = e.source();
            let is_cert_error = match inner {
                // TODO: This is a hacky way to check if the error is a certificate error
                Some(inner) => format!("{:?}", inner).contains("InvalidCertificate"),
                None => false,
            };

            if is_cert_error {
                RhttpError::RhttpInvalidCertificateError(format!("{:?}", inner.unwrap()))
            } else if e.is_connect() {
                RhttpError::RhttpConnectionError(format!("{:?}", inner.unwrap()))
            } else if is_dropped_connection(&e) {
                RhttpError::RhttpUnknownError(format!(
                    "The site closed the connection without answering. {:?}",
                    inner.unwrap()
                ))
            } else {
                RhttpError::RhttpUnknownError(match inner {
                    Some(inner) => format!("{inner:?}"),
                    None => format!("{e:?}"),
                })
            }
        }
    })?;

    if client.throw_on_status_code {
        let status = response.status();
        if status.is_client_error() || status.is_server_error() {
            return Err(RhttpError::RhttpStatusCodeError(
                response.status().as_u16(),
                header_to_vec(response.headers()),
                match expect_body {
                    Some(HttpExpectBody::Text) => HttpResponseBody::Text(
                        response
                            .text()
                            .await
                            .map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?,
                    ),
                    Some(HttpExpectBody::Bytes) => HttpResponseBody::Bytes(
                        response
                            .bytes()
                            .await
                            .map_err(|e| RhttpError::RhttpUnknownError(e.to_string()))?
                            .to_vec(),
                    ),
                    _ => HttpResponseBody::Stream,
                },
            ));
        }
    }

    Ok(response)
}

fn header_to_vec(headers: &reqwest::header::HeaderMap) -> Vec<(String, String)> {
    headers
        .iter()
        .filter_map(|(k, v)| match v.to_str() {
            Ok(v_str) => Some((k.as_str().to_string(), v_str.to_string())),
            Err(_) => None,
        })
        .collect()
}

pub fn cancel_request(token: &CancellationToken) {
    token.cancel();
}

#[cfg(test)]
mod dropped_connection_tests {
    use super::*;
    use crate::api::rhttp::client::TlsSettings;
    use std::sync::atomic::{AtomicUsize, Ordering};
    use std::sync::Arc;
    use tokio::io::{AsyncRead, AsyncReadExt, AsyncWrite, AsyncWriteExt};
    use tokio::net::TcpListener;
    use tokio_rustls::TlsAcceptor;

    /// Answers `answers(connection number)` requests on each connection, then
    /// reads one more and closes without a word.
    async fn serve(
        mut stream: impl AsyncRead + AsyncWrite + Unpin,
        answers: usize,
        seen: Arc<AtomicUsize>,
    ) {
        let mut buffer = [0u8; 4096];
        for _ in 0..answers {
            if stream.read(&mut buffer).await.unwrap_or(0) == 0 {
                return;
            }
            seen.fetch_add(1, Ordering::SeqCst);
            let _ = stream
                .write_all(b"HTTP/1.1 200 OK\r\ncontent-length: 2\r\n\r\nok")
                .await;
            let _ = stream.flush().await;
        }
        if stream.read(&mut buffer).await.unwrap_or(0) > 0 {
            seen.fetch_add(1, Ordering::SeqCst);
        }
    }

    struct TestServer {
        url: String,
        seen: Arc<AtomicUsize>,
    }

    async fn server(tls: bool, answers: fn(usize) -> usize) -> TestServer {
        let listener = TcpListener::bind("127.0.0.1:0").await.unwrap();
        let scheme = if tls { "https" } else { "http" };
        let url = format!("{scheme}://{}/", listener.local_addr().unwrap());
        let seen = Arc::new(AtomicUsize::new(0));
        let acceptor = tls.then(|| {
            let cert = rcgen::generate_simple_self_signed(["127.0.0.1".to_owned()]).unwrap();
            let key =
                rustls::pki_types::PrivateKeyDer::Pkcs8(cert.signing_key.serialize_der().into());
            let config = rustls::ServerConfig::builder_with_provider(Arc::new(
                rustls::crypto::aws_lc_rs::default_provider(),
            ))
            .with_safe_default_protocol_versions()
            .unwrap()
            .with_no_client_auth()
            .with_single_cert(vec![cert.cert.der().clone()], key)
            .unwrap();
            TlsAcceptor::from(Arc::new(config))
        });
        let counter = seen.clone();
        tokio::spawn(async move {
            for number in 0.. {
                let (stream, _) = listener.accept().await.unwrap();
                let (acceptor, seen) = (acceptor.clone(), counter.clone());
                tokio::spawn(async move {
                    match acceptor {
                        // Dropping the stream sends no TLS close_notify.
                        Some(tls) => {
                            if let Ok(stream) = tls.accept(stream).await {
                                serve(stream, answers(number), seen).await
                            }
                        }
                        None => serve(stream, answers(number), seen).await,
                    }
                });
            }
        });
        TestServer { url, seen }
    }

    /// As the app makes it for extensions, which accept any certificate.
    fn client() -> RequestClient {
        RequestClient::new(ClientSettings {
            throw_on_status_code: false,
            tls_settings: Some(TlsSettings {
                trust_root_certificates: true,
                trusted_root_certificates: vec![],
                verify_certificates: false,
                client_certificate: None,
                min_tls_version: None,
                max_tls_version: None,
            }),
            ..Default::default()
        })
        .unwrap()
    }

    async fn send(client: &RequestClient, method: Method, url: &str) -> Result<String, String> {
        let request = client.client.request(method, url).build().unwrap();
        match execute_with_retry(client, request).await {
            Ok(response) => Ok(response.text().await.unwrap()),
            Err(e) => Err(format!("{:?}", e.source().unwrap())),
        }
    }

    #[tokio::test]
    async fn without_a_repeat_a_dropped_connection_fails_the_request() {
        for (tls, expected) in [(false, "IncompleteMessage"), (true, "close_notify")] {
            let server = server(tls, |_| 1).await;
            let client = client().client;
            client
                .get(&server.url)
                .send()
                .await
                .unwrap()
                .text()
                .await
                .unwrap();
            let error = client.get(&server.url).send().await.unwrap_err();
            let shown = format!("{:?}", error.source().unwrap());
            assert!(shown.contains(expected), "{shown}");
        }
    }

    #[tokio::test]
    async fn a_page_loads_when_the_reused_connection_was_dropped() {
        for tls in [false, true] {
            let server = server(tls, |_| 1).await;
            let client = client();
            for _ in 0..4 {
                assert_eq!(send(&client, Method::GET, &server.url).await.unwrap(), "ok");
            }
        }
    }

    #[tokio::test]
    async fn a_site_that_refuses_twice_gets_a_third_try() {
        let server = server(false, |number| if number < 2 { 0 } else { 1 }).await;
        assert_eq!(
            send(&client(), Method::GET, &server.url).await.unwrap(),
            "ok"
        );
        assert_eq!(server.seen.load(Ordering::SeqCst), 3);
    }

    #[tokio::test]
    async fn a_site_that_never_answers_still_fails() {
        let server = server(false, |_| 0).await;
        let error = send(&client(), Method::GET, &server.url).await.unwrap_err();
        assert!(error.contains("IncompleteMessage"), "{error}");
        assert_eq!(server.seen.load(Ordering::SeqCst), 3);
    }

    #[tokio::test]
    async fn a_post_is_never_sent_twice() {
        let server = server(false, |_| 0).await;
        assert!(send(&client(), Method::POST, &server.url).await.is_err());
        assert_eq!(server.seen.load(Ordering::SeqCst), 1);
    }
}
