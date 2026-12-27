# Builds Blood Lambda functions inside the Lambda base image, so `bootstrap` links against the
# same glibc (2.34 on provided.al2023) it will run with.
#
#   docker build -t blood-lambda-build build/
#   docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/src" -v blood-lambda-cache:/cache \
#     blood-lambda-build hello.main dist/hello
FROM public.ecr.aws/lambda/provided:al2023

ARG BLOOD_VERSION=0.0.24
ARG LLVM=20

RUN microdnf install -y "clang${LLVM}" "lld${LLVM}" tar gzip zip findutils && microdnf clean all

# Install the pinned compiler and its precompiled std into /opt/blood (SHA-256 verified by the
# installer).
RUN curl -fsSL -o /tmp/install.sh "https://raw.githubusercontent.com/anomalyco/blood/v${BLOOD_VERSION}/tools/install/install.sh" \
 && sh /tmp/install.sh --version "${BLOOD_VERSION}" --root /opt/blood \
 && rm /tmp/install.sh \
 && chmod -R a+rX /opt/blood

ENV PATH="/opt/blood/bin:/usr/lib64/llvm${LLVM}/bin:${PATH}" \
    BLOOD_CC="/usr/lib64/llvm${LLVM}/bin/clang" \
    BLOOD_TOOLCHAIN=local \
    BLOOD_TOOLCHAIN_AUTO=0 \
    HOME=/cache \
    XDG_CACHE_HOME=/cache

COPY build-function.sh /usr/local/bin/build-function
RUN chmod 755 /usr/local/bin/build-function && mkdir -p /cache && chmod 1777 /cache

WORKDIR /src
ENTRYPOINT ["/usr/local/bin/build-function"]
