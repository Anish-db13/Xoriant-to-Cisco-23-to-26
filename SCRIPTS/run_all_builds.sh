#!/bin/bash

# Create logs folder
mkdir -p Platform_Logs

run_build() {
    local log_name=$1
    shift

    echo "----------------------------------------"
    echo "Starting build: $log_name"
    
    # Set required environment variables before each build
    export BRANCH_NAME="temple/FXOS_2_18_MAIN"
    export F1_NOISY_MAKE=1

    # Run the build and store logs
    make "$@" all >& "Platform_Logs/${log_name}.logs"
    make "$@" clean

    echo "Finished build: $log_name"
    echo "----------------------------------------"
}

# Debug builds
run_build fp1k_dbg PLATFORM=fxplatform BUILD_FP1K=1
run_build fp3k_dbg PLATFORM=fxplatform BUILD_FP3K=1
run_build fp4200_dbg PLATFORM=fxplatform BUILD_FP4200=1
run_build csf6100_dbg PLATFORM=fxplatform BUILD_CSF6100=1
run_build ssp_dbg PLATFORM=ssp
run_build smp_dbg PLATFORM=smp
run_build csf200_dbg PLATFORM=fxplatform BUILD_CSF200=1
run_build csf1200_dbg PLATFORM=fxplatform BUILD_CSF1200=1
run_build arm_virtual_dbg PLATFORM=fxplatform BUILD_ARM_VIRTUAL=1

# Release builds
run_build fp1k_rel PLATFORM=fxplatform BUILD_FP1K=1 RELEASE=1 BUILD_FXMGR_TYPE=.release
run_build fp3k_rel PLATFORM=fxplatform BUILD_FP3K=1 RELEASE=1 BUILD_FXMGR_TYPE=.release
run_build fp4200_rel PLATFORM=fxplatform BUILD_FP4200=1 RELEASE=1 BUILD_FXMGR_TYPE=.release
run_build csf6100_rel PLATFORM=fxplatform BUILD_CSF6100=1 RELEASE=1 BUILD_FXMGR_TYPE=.release
run_build ssp_rel PLATFORM=ssp RELEASE=1
run_build smp_rel PLATFORM=smp RELEASE=1
run_build csf200_rel PLATFORM=fxplatform BUILD_CSF200=1 RELEASE=1 BUILD_FXMGR_TYPE=.release-arm
run_build csf1200_rel PLATFORM=fxplatform BUILD_CSF1200=1 RELEASE=1 BUILD_FXMGR_TYPE=.release-arm
run_build arm_virtual_rel PLATFORM=fxplatform BUILD_ARM_VIRTUAL=1 RELEASE=1 BUILD_FXMGR_TYPE=.release-arm

# Debug Dev builds
run_build fp1k_dev PLATFORM=fxplatform BUILD_FP1K=1 LINUX_VARIANT=dev
run_build fp3k_dev PLATFORM=fxplatform BUILD_FP3K=1 LINUX_VARIANT=dev
run_build fp4200_dev PLATFORM=fxplatform BUILD_FP4200=1 LINUX_VARIANT=dev
run_build csf6100_dev PLATFORM=fxplatform BUILD_CSF6100=1 LINUX_VARIANT=dev
run_build ssp_dev PLATFORM=ssp LINUX_VARIANT=dev
run_build smp_dev PLATFORM=smp LINUX_VARIANT=dev
run_build csf200_dev PLATFORM=fxplatform BUILD_CSF200=1 LINUX_VARIANT=dev
run_build csf1200_dev PLATFORM=fxplatform BUILD_CSF1200=1 LINUX_VARIANT=dev
run_build arm_virtual_dev PLATFORM=fxplatform BUILD_ARM_VIRTUAL=1 LINUX_VARIANT=dev

echo "✅ All builds completed. Logs saved in Platform_Logs/"
