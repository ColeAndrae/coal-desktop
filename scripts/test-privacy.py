"""Exercise the release scanner with disposable repositories and no real data."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

scanner = Path(__file__).resolve().parents[1] / "scripts" / "privacy"
with TemporaryDirectory() as temp:
    repo = Path(temp)
    file = repo / "README.md"

    def git(*args):
        subprocess.run(["git", *args], cwd=repo, check=True)

    def verify(ok, *args):
        result = subprocess.run([scanner, *args], cwd=repo, capture_output=True)
        assert result.returncode == (0 if ok else 1), f"scanner missed {args} (expected pass={ok})"
        assert b"fictional-value" not in result.stderr

    git("init", "-q")
    git("config", "user.name", "Test")
    git("config", "user.email", "test" + "@example.invalid")
    file.write_text("safe")
    git("add", "README.md")
    verify(True)
    secret = "sk-" + "fictional-value" * 3
    file.write_text(secret)
    verify(False)
    git("add", "README.md")
    file.write_text("safe")
    verify(False)
    git("-c", "commit.gpgsign=false", "commit", "-qm", "fixture")
    git("add", "README.md")
    git("-c", "commit.gpgsign=false", "commit", "-qm", "clean")
    verify(True)
    verify(False, "--history")
    nested = repo / "docs"
    nested.mkdir()
    (nested / ".env.local").write_text("sample")
    git("add", "-f", "docs/.env.local")
    verify(False)
print("PASS  working tree · staged contents · deleted history · hidden environment files")
