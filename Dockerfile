FROM alpine:3.24.1

WORKDIR /opt

COPY * ./

RUN apk add \
  --no-cache \
  # General
  bash \
  # Supports better datetime rendering
  coreutils \
  # Scheduler for cups & printer tools
  cups \
  # Stops the job from printing 92 pages of encoded garbage (rip 92 sheets of paper)
  cups-filters \
  # Used to convert bitmap images to expected format
  imagemagick \
  libwebp-tools \
  # Allows "date" to utilize the TZ env var
  tzdata

CMD ["bash", "./printer-maintenance.sh"]
