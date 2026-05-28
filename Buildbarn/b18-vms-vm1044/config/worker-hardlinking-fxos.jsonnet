local common = import 'common.libsonnet';

// This config (hardlinking) is less efficient than the FUSE one,
// but FUSE requires a privileged container, that is not allowed by cisco.
{
  blobstore: common.blobstore,
  browserUrl: common.browserUrl,
  maximumMessageSizeBytes: common.maximumMessageSizeBytes,
  scheduler: { address: 'b18-vms-vm0216:8983' },
  global: common.global,
  buildDirectories: [{
    native: {
      buildDirectoryPath: '/worker/build',
      cacheDirectoryPath: '/worker/cache',
      maximumCacheFileCount: 100000,
      maximumCacheSizeBytes: 128 * 1024 * 1024 * 1024,
      cacheReplacementPolicy: 'LEAST_RECENTLY_USED',
    },
    runners: [{
      endpoint: { address: 'unix:///worker/runner' },
      concurrency: 16,
      instanceNamePrefix: 'fxos',
      platform: {
        properties: [
          { name: 'OSFamily', value: 'linux' },
        ],
      },
      workerId: {
        hostname: 'b18-vms-vm1044',
      },
    }],
  }],
  inputDownloadConcurrency: 16,
  outputUploadConcurrency: 16,
  directoryCache: {
    maximumCount: 1000,
    maximumSizeBytes: 128 * 1000 * 1024,
    cacheReplacementPolicy: 'LEAST_RECENTLY_USED',
  },
}
