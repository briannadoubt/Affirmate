# Affirmate

A place for things ❤️‍🔥

## What is it

An encrypted chat app, inspired by Signal's implementation of encryption, but much less securely implemented. Don't use this for anything serious unless you have experience with encryption and have a thorough system for vetting your stuff.

But the system is all built purely in Swift. There's a Vapor server that stands up a mongo database, and a good start on a universal Swift chat app that syncs encrypted chats to other devices through CloudKit.

Real-time chat features (including typing indicators and incoming messages when the app is open) are managed through a custom websocket connection.

All in all, it was a big lift, and a fun project to work on!

## Set Up Server Development Environment

In order to build and run the server locally you will need to pass in a variety of Arguments and Environment Variables. The Environment Variables are also reccomended on a production server as well, but this repo isn't there yet.

### You will need

#### Arguments Passed on Launch

* `serve --hostname 0.0.0.0 --port 8080`

#### Environment Variables (Optional)

* `APNS_TEAM_ID`: `<Your Team ID>`
* `APNS_KEY`: `<Your .pem Private Key (downloaded from developer.apple.com, and configured with APNS permissions)`
* `APNS_KEY_ID`: `<Your .pem Key ID (found on the page you downloaded your private key from)>`

When running the Vapor server in production (`ENVIRONMENT=production`), the APNs configuration expects to use Apple's production
push environment. Ensure that the credentials above correspond to an APNs key that has been enabled for production pushes. If
you store the private key in an environment variable, keep the PEM formatting intact by replacing literal newlines with
`\n`—the server restores the required line breaks at runtime.

See the following screenshot for an example of all the required keys and arguments:

<img width="440" alt="Required Server Arguments and Environment Variables" src="https://user-images.githubusercontent.com/5713359/186994861-bea4c1af-7d36-435f-be0f-1bdc808a0a88.png">

## Start the database

Navigate to the `Developer` directory and build the docker containers with `docker-compose`:

```shell
cd Affirmate/AffirmateServer
docker-compose build db
docker-compose up db
```

Before the database can work the server needs to run a migration, which creates all the tables in the database. Run the following command from `Affirmate/AffirmateServer` to start the migration:

```shell
vapor run migrate
```

## Start the server in Xcode

Before the app will connect to the database, the server needs to be running.

Select the target `Run` and click the play button to build and run the server on your Mac.

It will be running at `http://0.0.0.0:8080`.

You should see `[ NOTICE ] Server starting on http://0.0.0.0:8080 (Vapor/HTTPServer.swift:296)` towards the bottom of the Xcode console.

## Run one of the clients

Now that the database and the server are up and running you can build and run the iOS, watchOS, or macOS apps and they should connect to the same database/server instance running on your Mac.

## Launch the server inside an Apple Container

macOS 15 (Darwin 26) adds Apple’s Containerization APIs for running lightweight Linux virtual machines on Apple silicon. The `Run` target can now bootstrap the Vapor server inside one of these containers when the correct environment is provided. This is helpful for local testing of the Linux build without maintaining a separate Docker setup.

1. Install the Containerization Swift package prerequisites (Xcode 16 beta, macOS 15 beta) and fetch a compatible Linux kernel image such as the Kata Containers `vmlinux.container`. Place the kernel somewhere accessible on disk, for example `~/Kernels/vmlinux.container`.
2. From the repository root, export the container environment and run the existing `Run` executable:

    ```shell
    export AFFIRMATE_CONTAINERIZE=1
    export AFFIRMATE_CONTAINER_KERNEL=~/Kernels/vmlinux.container
    export AFFIRMATE_CONTAINER_PROJECT_ROOT="$(pwd)"
    # Optional overrides:
    # export AFFIRMATE_CONTAINER_IMAGE=docker.io/library/swift:6.0-jammy
    # export AFFIRMATE_CONTAINER_COMMAND="swift run --configuration release Run serve --hostname 0.0.0.0 --port 8080"
    swift run Run
    ```

3. While `AFFIRMATE_CONTAINERIZE=1` the launcher builds a `ContainerizedServerService`, downloads the configured OCI image, mounts the project at `/workspace`, and executes the command inside the virtual machine. When the container exits the temporary state under `~/Library/Application Support/Affirmate/ContainerRuntime` is removed automatically.

Additional knobs are available through environment variables:

- `AFFIRMATE_CONTAINER_ROOTFS_MB` (default `4096`) — size of the writable root filesystem in MiB.
- `AFFIRMATE_CONTAINER_CPUS` / `AFFIRMATE_CONTAINER_MEMORY_MB` — CPU and memory limits for the virtual machine.
- `AFFIRMATE_CONTAINER_MOUNTS` — semicolon separated `hostPath:containerPath[:options]` entries to share extra directories; options can include `ro` for read-only.
- `AFFIRMATE_CONTAINER_NAMESERVERS`, `AFFIRMATE_CONTAINER_IP` (CIDR, e.g. `192.168.64.3/24`), and `AFFIRMATE_CONTAINER_GATEWAY` (IPv4 address) — optional networking overrides. `AFFIRMATE_CONTAINER_VMNET_SUBNET` needs macOS 26.
- `AFFIRMATE_CONTAINER_STATE_ROOT` — custom path for container state and cached image layers.

Unset `AFFIRMATE_CONTAINERIZE` to return to the standard macOS-hosted Vapor server.

## Account deletion

Authenticated users can remove their account by sending an HTTP `DELETE` request to `/me`. The server responds with `204 No Content` once the account has been deleted, and all of the user's session tokens, chat participation, invitations, and public keys are removed. The clients now treat this empty success response as a completed deletion.

## Authentication Architecture Flow

<img width="250" alt="Authentication Architecture Flow" src="https://user-images.githubusercontent.com/5713359/187051690-515e22ae-0728-4b4f-81cb-4771d5100b5d.png">
