#!/bin/bash

wdir=${PWD}
build_logs=/workspace/local_build_logs
mkdir -p $build_logs

function build_plat()
{
	plat=$1
	iter=$2
	
	cd $wdir;

	PLATFORM="PLATFORM=fxplatform $plat=1"
	
	if [[ "$plat" == "ssp" ]]
	then
		PLATFORM="PLATFORM=ssp"
	fi

	if [[ "$plat" == "smp" ]]
	then
		PLATFORM="PLATFORM=smp"
	fi
	
	echo "Building $plat... "

	EXPORT="export BRANCH_NAME=temple/FXOS_2_18_MAIN ; export ARTIFACTORY_USER=<YOUR_USERNAME> ; export ARTIFACTORY_TOKEN=<YOUR_ARTIFACTORY_TOKEN>"
	BUILD_CMD="make all CACHE_TYPE=no BAZEL=1 $PLATFORM"
	
	echo "Build started...$iter"
	
	./fxos.sh "$EXPORT ; $BUILD_CMD" >& $build_logs/bazel.$plat.fresh.$iter
	
	./fxos.sh "make clean && make BAZEL=1 clean" >& /dev/null
}

NUM_ITERATIONS=1

for i in $(seq 1 $NUM_ITERATIONS); do
    build_plat BUILD_FP3K $i
    build_plat BUILD_CSF1200 $i
    #build_plat BUILD_FP1K $i
    #build_plat BUILD_FP4200 $i
    #build_plat BUILD_CSF200 $i
    #build_plat BUILD_CSF6100 $i
    #build_plat smp $i
    #build_plat ssp $i 
done

