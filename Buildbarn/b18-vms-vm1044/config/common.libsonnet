{
  blobstore: {
    contentAddressableStorage: {
      grpc: { address: 'b18-vms-vm0216:8981' },  // Use scheduler storage for reliability
    },
    actionCache: {
      completenessChecking: {
        backend: {
          grpc: {
            address: 'storage-0:8981',  // Use local cache for performance
          },
        },
        maximumTotalTreeSizeBytes: 64 * 1024 * 1024,
      },
    },
  },
  browserUrl: 'http://b18-vms-vm1044:7984',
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
