{
  blobstore: {
    contentAddressableStorage: {
            grpc: { address: 'storage-0:8981' },
    },
    actionCache: {
      completenessChecking: {
        backend: {
          grpc: {
            address: 'storage-0:8981',
          },
        },
        maximumTotalTreeSizeBytes: 64 * 1024 * 1024,
      },
    },
  },
  browserUrl: 'http://b18-vms-vm0169:7984',
  maximumMessageSizeBytes: 2 * 1024 * 1024,
  global: {
    diagnosticsHttpServer: {
      httpServers: [{
        listenAddresses: [':80'],
        authenticationPolicy: { allow: {} },
      }],
      enablePrometheus: true,
      enablePprof: true,
      enableActiveSpans: true,
    },
  },
}
