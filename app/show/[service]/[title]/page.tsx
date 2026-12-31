/** Where a show link shared from the iPhone or Mac app lands when it opens in a browser: a way back into the app. */
export default async function ShowLink({ params }: { params: Promise<{ service: string; title: string }> }) {
  const { service, title } = await params;
  const name = plain(title);
  const app = `watchtonight://show?service=${encodeURIComponent(plain(service))}&title=${encodeURIComponent(name)}`;
  return (
    <main>
      <h1>{name}</h1>
      <p>
        <a href={app} style={{ color: "#E08262" }}>Open in Watch Tonight</a>
      </p>
    </main>
  );
}

/** Next leaves page params encoded; a title with a bare "%" can't be decoded, so it stays as it is. */
function plain(segment: string) {
  try {
    return decodeURIComponent(segment);
  } catch {
    return segment;
  }
}
