# E-Books reproducible build image.
#
# Every external input is pinned to a checksum:
#   base image    debian:trixie-slim (digest-pinned below; glibc — the
#                 Android build-tools ship glibc-linked native binaries,
#                 which is also why this is not Alpine). Trixie (Debian 13
#                 stable) provides Python 3.13, required by the pinned
#                 numpy/onnxruntime wheels in tools/requirements.txt.
#   JDK           Eclipse Temurin 21.0.11+10 @ sha256
#   Android SDK   cmdline-tools 23.0 (build 16111833) @ sha1+size (the only
#                 hashes Google publishes for it) + platforms;android-37,
#                 build-tools;36.0.0, platform-tools
#   Flutter       3.50.1-stable @ sha256
#   Python deps   tools/requirements.txt (exact pins)
#   Dart deps     pubspec.lock (committed)
#   Gradle        9.5.0 (android/gradle wrapper, committed)
#   AGP/Kotlin    9.3.1 / 2.4.20 (android/settings.gradle.kts, committed)
#
# Build:   docker build -f docker/Dockerfile -t ebooks-build:3.50.1 .
# Extract: docker run --rm -v "$PWD/dist":/out ebooks-build:3.50.1 \
#            cp build/app/outputs/flutter-apk/app-debug.apk /out/
# (tools/docker_build.sh does both)
FROM debian:trixie-slim@sha256:ab3b3c8c5159eebfca4376430132d53c4d425f869c765ecbe47177a030da575d

ENV DEBIAN_FRONTEND=noninteractive \
    JAVA_HOME=/opt/jdk \
    FLUTTER_ROOT=/opt/flutter \
    ANDROID_HOME=/opt/android-sdk \
    PATH=/opt/flutter/bin:/opt/jdk/bin:/opt/android-sdk/cmdline-tools/latest/bin:/opt/venv/bin:$PATH

# 1. base tools (trixie ships python 3.13 — matches tools/requirements.txt)
RUN apt-get update -qq \
    && apt-get install -y -qq --no-install-recommends \
         ca-certificates curl git xz-utils unzip python3 python3-venv \
    && rm -rf /var/lib/apt/lists/*

# 2. JDK 21 (pinned build, checksum-verified)
RUN mkdir -p /opt/jdk \
    && curl -fsSL -o /tmp/jdk.tgz \
        "https://api.adoptium.net/v3/binary/version/jdk-21.0.11%2B10/linux/x64/jdk/hotspot/normal/eclipse" \
    && echo "4b2220e232a97997b436ca6ab15cbf70171ecff52958a46159dfa5a8c44ca4de /tmp/jdk.tgz" | sha256sum -c - \
    && tar xzf /tmp/jdk.tgz -C /opt/jdk --strip-components=1 \
    && rm /tmp/jdk.tgz \
    && java -version

# 3. Android SDK (pinned cmdline-tools 23.0 — the v3-repo build is too old
#    for the current v4 SDK metadata; license acceptance; only what we need)
RUN mkdir -p /opt/android-sdk/cmdline-tools \
    && curl -fsSL -o /tmp/clt.zip \
        https://dl.google.com/android/repository/commandlinetools-linux-16111833_latest.zip \
    && echo "e025545c62a8e64c7559119566a569fb1dec5f60 /tmp/clt.zip" | sha1sum -c - \
    && [ "$(stat -c%s /tmp/clt.zip)" = "181052239" ] \
    && unzip -q /tmp/clt.zip -d /opt/android-sdk/cmdline-tools \
    && mv /opt/android-sdk/cmdline-tools/cmdline-tools /opt/android-sdk/cmdline-tools/latest \
    && rm /tmp/clt.zip \
    && yes | sdkmanager --licenses >/dev/null \
    && sdkmanager "platforms;android-37" "build-tools;36.0.0" "platform-tools"

# 4. Flutter (pinned release, checksum-verified)
RUN curl -fsSL -o /tmp/flutter.tar.xz \
        https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.1-stable.tar.xz \
    && echo "4ad17fc8462fbcef2ba19ff4a78c0a16b7147fde1add8578e267ea62cdb92678 /tmp/flutter.tar.xz" | sha256sum -c - \
    && tar xJf /tmp/flutter.tar.xz -C /opt \
    && rm /tmp/flutter.tar.xz \
    && git config --global --add safe.directory /opt/flutter \
    && flutter --version

# 5. Python venv for the model pipeline (pinned requirements)
COPY tools/requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install -q -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt

# 6. app (pubspec + the path-dependency plugin first, so the dep-resolution
#    layer caches well; the build layer re-runs only when sources change)
WORKDIR /src
COPY pubspec.yaml pubspec.lock ./
COPY third_party/onnxruntime/ third_party/onnxruntime/
RUN flutter pub get
COPY . .
RUN flutter build apk --debug
