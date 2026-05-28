#------------------------------------------------------------------
# Copyright (c) 2025-2026 by Cisco Systems, Inc.
# All rights reserved.
#------------------------------------------------------------------

load("//:config.bzl", "BUILD_TYPES", "PLATFORMS")
load("@platform_env//:env.bzl", "BUILD_ARM_VIRTUAL", "SWTARGET", "WORKSPACE")

def _protoc_compiler_impl(ctx):
    in_file = ctx.file.input
    auto_path = ctx.attr.auto_path
    plugin_path = ctx.attr.plugin_path
    if plugin_path != "":
        does_exist = "--plugin=protoc-gen-grpc=" + plugin_path
    else:
        does_exist = ""
    out = ctx.actions.declare_file("proto_script.sh")
    ctx.actions.write(
        output = out,
        content =
            "#!/bin/bash\necho \"WORKSPACE=$WORKSPACE\"\n\"{}\" --cpp_out=\"$WORKSPACE/{}\" \"$WORKSPACE/{}\" --proto_path=\"$WORKSPACE/{}\" --grpc_out=\"$WORKSPACE/{}\" {}".format(auto_path, in_file.dirname, in_file.path, in_file.dirname, in_file.dirname, does_exist),
    )
    return [DefaultInfo(files = depset([out]), executable = out)]

protoc_compiler = rule(
    implementation = _protoc_compiler_impl,
    attrs = {
        "input": attr.label(
            allow_single_file = True,
            mandatory = True,
            doc = "The proto file to transform",
        ),
        "auto_path": attr.string(doc = "auto/stbu path"),
        "does_exist": attr.string(doc = "optional argument"),
        "plugin_path": attr.string(doc = "plugin and protoc-gen-grpc path"),
    },
    executable = True,
)

##############   IMAGE_SIGNING  ###############
def _generate_json_impl(ctx):
    file1 = ctx.files.input[0]
    file2 = ctx.files.input[1]
    LC_FXOS_TYPE = ctx.attr.LC_FXOS_TYPE
    FXOS_TYPE = ctx.attr.FXOS_TYPE
    FXOS_IMAGE_PREFIX = ctx.attr.FXOS_IMAGE_PREFIX
    SWTARGET = ctx.attr.SWTARGET
    BZIMAGE = ctx.attr.BZIMAGE
    out = ctx.actions.declare_file("Image_signing.sh")
    ctx.actions.write(
        output = out,
        content = """
#!/bin/bash
source $WORKSPACE/global_variable_declaration.sh
ORIG_BUILD_VERSION="$BUILD_VERSION"
###############	Generate_json	#####################
CURRENT_DIR="$WORKSPACE/image"
rm -rvf $CURRENT_DIR/{0}
mkdir -p $CURRENT_DIR/{0}
CONVERT_VERS="$WORKSPACE/tools/convertVersionTool.py"
PLATFORM_FILE_VERS=$($CONVERT_VERS -e "$BUILD_VERSION")
PLATFORM_INTERIM_VERS=$($CONVERT_VERS -a "$BUILD_VERSION")
PLATFORM_VERS=$($CONVERT_VERS -d "$BUILD_VERSION")
LC_TYPE={0}
if [[ $LC_TYPE = fp1k ]]
then
     KEY_NAME=FXOS
     if [[ $KEYSIGNTYPE = DEV ]]
     then
        KEY_TYPE=S
        KEY_VERSION=B
        KEYSIGNNAME=$KEY_NAME$KEY_VERSION
     else
        KEY_TYPE=P
        KEY_VERSION=A
        KEYSIGNNAME=FXOS
     fi
     PRODUCT_ID=FPR9K-SUP
elif [[ $LC_TYPE = fp4200 || $LC_TYPE = fp3k || $LC_TYPE = csf1200 || $LC_TYPE = csf6100 || $LC_TYPE = csf200 || $LC_TYPE = csf200r ]]
then
     KEY_NAME=Firepower
     KEYSIGNNAME=Firepower
     KEY_VERSION=A
     if [[ $KEYSIGNTYPE = DEV ]]
     then
        KEY_TYPE=S
     else
        KEY_TYPE=P
     fi
     PRODUCT_ID=FPR-4115-K9
fi

IMAGE_FILE_EXT=S$KEY_TYPE$KEY_VERSION
IMAGE_FILE_EXT_DEBUG_ROOTFS="dbg.tar.gz"

RELEASE_IMAGE_TYPE=1
if [[ $RELEASE = 1 ]]
then
RELEASE_IMAGE_TYPE=2
fi

FXOS_ROOTFS="$WORKSPACE/linux/rootfs/{2}/rootfs.img.xz"
LINUX_IMAGE_DIR="$WORKSPACE/fxos/linux/wrlinux-arm/export/images/{2}"
if [[ {2} = arm* ]]
then
      FXOS_VMLINUX="$LINUX_IMAGE_DIR/linux-kernel"
else
      FXOS_VMLINUX="$WORKSPACE/linux/vmlinux.{2}"
fi
FXOS_BZIMAGE="$WORKSPACE/{3}/{2}/linux-kernel"
FXOS_IMAGE_SWID="swid-fp2k-system"
FXOS_IMAGE_CTRLTYPE=$(cat "$WORKSPACE/image/build_templates/fpr.def" | grep "{4}_FXOS_IMAGE_CTRLTYPE" |grep -o ':= .*' | cut -d ' ' -f 2- | head -n 1)
X86_IN_IMG_FILENAME="{5}.$PLATFORM_FILE_VERS.$IMAGE_FILE_EXT"
X86_OUT_IMG_DEBUG_ROOTFS_FILENAME="{5}.$PLATFORM_FILE_VERS.$IMAGE_FILE_EXT_DEBUG_ROOTFS"
X86_OUT_IMG_FILENAME="$X86_IN_IMG_FILENAME"
PLATFORM_IMAGE_FILE="fxos-k8-{2}.$PLATFORM_FILE_VERS.tar"
SIGN_PARAMETERS="$CURRENT_DIR/{0}:$CURRENT_DIR/build_{0}.json:$X86_OUT_IMG_FILENAME"
echo "SIGN_PARAMETERS = $SIGN_PARAMETERS"
echo "BUILD_VERSION = $PLATFORM_INTERIM_VERS"
echo "PLATFORM_FILE_VERS = $PLATFORM_FILE_VERS"
echo "BUILD_WPK_SIM = $BUILD_WPK_SIM"
echo "FILE_NAME = $X86_OUT_IMG_FILENAME"
cat "$WORKSPACE/{6}" | \
sed -e "s/X86_IMAGE_FILENAME/$X86_IN_IMG_FILENAME/" | \
sed -e "s#FXOS_ROOTFS_FILENAME#$FXOS_ROOTFS#" | \
sed -e "s#FXOS_KERNEL_FILENAME#$FXOS_VMLINUX#" | \
sed -e "s#FXOS_BZKERNEL_FILENAME#$FXOS_BZIMAGE#" | \
sed -e "s/IMAGE_VERSION/$PLATFORM_VERS/" | \
sed -e "s/IMAGE_INTERIM_VERSION/$PLATFORM_INTERIM_VERS/" | \
sed -e "s/PLATFORM_VERSION/$PLATFORM_INTERIM_VERS/" | \
sed -e "s/FXOS_IMAGE_SWID/$FXOS_IMAGE_SWID/" | \
sed -e "s/FXOS_IMAGE_CTRLTYPE/$FXOS_IMAGE_CTRLTYPE/" | \
sed -e "s/RELEASE_IMAGE_TYPE/$RELEASE_IMAGE_TYPE/" | \
sed -e "s/FXOS_KDUMP_CMD/$CRASHKERNEL_PARAM/g" > $CURRENT_DIR/build_{0}.json
##########	vmlinux		#############
if [[ {2} != arm* ]]; then
	$WORKSPACE/fxos/tools/extract-vmlinux $FXOS_BZIMAGE > $FXOS_VMLINUX
fi
##########	rootfs		#############
PACKAGE_TARGET_FILEPATH="$WORKSPACE/linux/rootfs/{2}-dir/usr/bin/platform_def.sh"
PACKAGE_DEF_FILEPATH="$CURRENT_DIR/build_templates/fpr.def"
ALL_PLATFORM_FILE="$CURRENT_DIR/Makefile.allplatform"
echo "#!/bin/bash" >$PACKAGE_TARGET_FILEPATH
cat "$PACKAGE_DEF_FILEPATH" | grep ":=" | sed 's/ //g' | sed 's/://g' >> $PACKAGE_TARGET_FILEPATH
var=($(cat $ALL_PLATFORM_FILE |grep GLOBAL_VAR | head -1|cut -d' ' -f3-))
for i in ${{var[@]}};do
	echo $i=\\${{{4}_$i}}>>$PACKAGE_TARGET_FILEPATH;
done
chmod 755 $PACKAGE_TARGET_FILEPATH
############	App-dir		###############
APP_DIR="$WORKSPACE/linux//rootfs/{2}-dir"
mkdir -p $APP_DIR/opt
mkdir -p $APP_DIR/usr
mkdir -p $APP_DIR/usr/lib64
mkdir -p $APP_DIR/etc
############    debug-rootfs    ###############
ROOTFS="$WORKSPACE/linux//rootfs/{2}/rootfs.img"
DBG_ROOTFS="$WORKSPACE/linux//rootfs/{2}/rootfs-dbg.tar"
DBG_ROOTFS_TMP="$WORKSPACE/linux//rootfs/{2}/tmp"
ZCAT="$WR_TOOLROOT/usr/bin/zcat"
GZIP="$WR_TOOLROOT/usr/bin/gzip"
RPM2CPIO="$WORKSPACE/tools/rpm2cpio.sh"
APP_DIR="$WORKSPACE/linux//rootfs/{2}-dir"
DBG_SYM_EXT="dbg"
if [[ {2} = arm* ]]
then
	FXOS_WRL_DIR="$WORKSPACE/fxos/linux/wrlinux-arm"
	SWARCH=WRARM64
else
	FXOS_WRL_DIR="$WORKSPACE/fxos/linux/wrlinux"
	SWARCH=WR64
fi
LINUX_IMAGES_DIR="$FXOS_WRL_DIR/export/images/{2}"
FXOS_ROOT_PATH="$WORKSPACE/linux/rootfs/{2}"
LINUX_RPM_DIR="$FXOS_WRL_DIR/export/RPMS"

imagebasedir="$WORKSPACE/linux"
FXOS_COMPAT_LIST="2.14.0.372 \
                  2.16.0.128 \
                  2.17.0.518 \
                  2.18.0.520 \
                  82.17.26.1001"
install_dbg_rootfs(){{
if [[ $RT_ROOTFS =~ .*-compat ]];then
cd $imagebasedir
for FXOS_COMPAT_VERSION in $FXOS_COMPAT_LIST; do \
        $imagebasedir/install_compat_libs.sh \
        "$FXOS_COMPAT_VERSION" \
        "$imagebasedir" \
        "$SWARCH" \
        "{2}" \
        "$DBG_ROOTFS_TMP" \
        "$RPM2CPIO" \
	"debug" || exit 1
done
fi
}}
############	strip-app-dir	###############
DBG_SYM_EXT="dbg"
if [[ {2} != arm* ]]
then
WR_TOOLROOT=$(cat "$WORKSPACE/fxos/tools/toolroot-x86" | xargs echo -n)
TOOLCHAIN_HOST_PATH=$WR_TOOLROOT/usr/bin/x86_64-wrs-linux
TOOLCHAIN_HOST_PREFIX=x86_64-wrs-linux-
TOOLCHAIN_HOST=$TOOLCHAIN_HOST_PATH/$TOOLCHAIN_HOST_PREFIX
else
WR_TOOLROOT=$(cat "$WORKSPACE/fxos/tools/toolroot-arm" | xargs echo -n)
TOOLCHAIN_HOST_PATH=$WR_TOOLROOT/usr/bin/aarch64-wrs-linux
TOOLCHAIN_HOST_PREFIX=aarch64-wrs-linux-
TOOLCHAIN_HOST=$TOOLCHAIN_HOST_PATH/$TOOLCHAIN_HOST_PREFIX
fi
OBJCOPY=$TOOLCHAIN_HOST"objcopy"
STRIP=$TOOLCHAIN_HOST"strip"
echo Stripping application dir:$APP_DIR
for file in $(find "$APP_DIR" ! -name "*.$DBG_SYM_EXT" -type f | xargs file -i | grep 'sharedlib' | cut -d: -f1); do
    file $file | grep "not stripped" &> /dev/null
    if [ $? == 0 ]; then
      bn=$(basename $file)
      cd $(dirname $file) && chmod u+w $bn
      $OBJCOPY --only-keep-debug $bn $bn.$DBG_SYM_EXT
      $STRIP --strip-unneeded $bn
      $OBJCOPY --add-gnu-debuglink=$bn.$DBG_SYM_EXT $bn
    fi
done
wait
for file in $(find $APP_DIR ! -name "*.$DBG_SYM_EXT" -type f | xargs file -i | grep 'executable' | cut -d: -f1); do
     file $file | grep "not stripped" &> /dev/null
     if [ $? == 0 ]; then
         bn=$(basename $file)
         cd $(dirname $file) && chmod u+w $bn
         $OBJCOPY --only-keep-debug $bn $bn.$DBG_SYM_EXT
         $OBJCOPY -S --remove-section=.comment --remove-section=.note $bn
         $OBJCOPY --add-gnu-debuglink=$bn.$DBG_SYM_EXT $bn
     fi
done
wait
#############	rootfs-common	##############
$WORKSPACE/tools/gcov/build_check_gcov_env.py -j $WORKSPACE/tools/gcov/gcov_config.json -d $WORKSPACE
ROOTFS="$WORKSPACE/linux//rootfs/{2}/rootfs.img"
ZCAT="$WR_TOOLROOT/usr/bin/zcat"
EU_UNSTRIP="$WR_TOOLROOT/usr/bin/eu-unstrip"
XZ="$WR_TOOLROOT/usr/bin/xz"
GZIP="$WR_TOOLROOT/usr/bin/gzip"
ZSTD="$WR_TOOLROOT/usr/bin/zstd"
LINUX_BASE_ROOTFS="$WORKSPACE/{3}/{2}/rootfs.cpio.gz"
BUILD_VERSION=$PLATFORM_INTERIM_VERS
BUILD_TIMESTAMP=$(date +%s)
P4CHANGE_NUMBER="unknown"
if [ -d "$WORKSPACE/linux//rootfs/{2}" ]; then rm -rf $ROOTFS $ROOTFS.[gx]z $ROOTFS-compat.[gx]z --verbose;fi
mkdir -p rootfs/{2}
if [ ! -d "$WORKSPACE/linux//rootfs/{2}" ]; then mkdir -p "$WORKSPACE/linux//rootfs/{2}" --verbose;fi
$ZCAT $LINUX_BASE_ROOTFS > $ROOTFS
chmod +w $ROOTFS
echo "version: $BUILD_VERSION" > $APP_DIR/etc/version.txt
echo "date: $BUILD_TIMESTAMP" >> $APP_DIR/etc/version.txt
echo "change: $P4CHANGE_NUMBER" >> $APP_DIR/etc/version.txt
echo "" > $APP_DIR/etc/issue
echo "" > $APP_DIR/etc/issue.net
if [ -e $APP_DIR/etc/defaultPreBanner.txt ]; then cp $APP_DIR/etc/defaultPreBanner.txt $APP_DIR/etc/issue.ucsdefault --verbose; fi
if [ -e $APP_DIR/opt/bootcli/cli_env_files/model.conf ]; then \
sed -i "s/^version = [0-9\\.()]*$/version = $BUILD_VERSION/g" $APP_DIR/opt/bootcli/cli_env_files/model.conf;fi
if [ -e $APP_DIR/opt/bootcli/cli_env_files/model_fxos.conf ]; then \
sed -i "s/^version = [0-9\\.()]*$/version = $BUILD_VERSION/g" $APP_DIR/opt/bootcli/cli_env_files/model_fxos.conf; fi

mkdir -p $APP_DIR/usr/local
if [ -f $LINUX_IMAGES_DIR/kdump.bin ]; then
cp $LINUX_IMAGES_DIR/kdump.bin $APP_DIR/usr/bin/kdump.bin
fi

if [[ $RELEASE = 1 ]]
then
        rm -rf $APP_DIR/etc/.dbg_image
else
        touch $APP_DIR/etc/.dbg_image
fi
if [ -d $APP_DIR ]; then \
	cd $APP_DIR && find opt ! -name "*.$DBG_SYM_EXT" | \
	   cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
	cd $APP_DIR && find usr ! -name "*.$DBG_SYM_EXT" | \
	   cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
	cd $APP_DIR && find etc ! -name "*.$DBG_SYM_EXT" | \
	   cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
fi
if [ -d $APP_DIR/isan ]; then \
	cd $APP_DIR && find isan ! -name "*.$DBG_SYM_EXT" | \
	   cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
fi
if [ -d $APP_DIR/lib64 ]; then \
	cd $APP_DIR && find lib64 ! -name "*.$DBG_SYM_EXT" | \
	   cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
fi

if [[ {2} = arm* ]]
then
    $ZSTD -T0 --no-check -o $ROOTFS.xz -19 -k -f $ROOTFS
elif [[ $SWARCH = WR64 ]]; then
    $XZ -9 -k -f $ROOTFS
else
    $XZ -9 -k -f $ROOTFS
fi

$GZIP -f $ROOTFS
#############	  Archive the sysroot	  ################
echo "Archive the sysroot"
LINUX_ROOT="$WORKSPACE/linux//{2}/root"
SYSROOT="$WORKSPACE/linux//rootfs/{2}/rootfs-dev.tar.gz"
LINUX_TARGET_CPU="neoversen2_crypto"
LINUX_TARGET_ARCH="marvell_cn106xx"
cd $LINUX_ROOT && tar -I $GZIP --exclude='usr/bin' --exclude='usr/share' -cf $SYSROOT *
#############      ARM tar file   #################
if [[ {2} = arm* ]]
then
	echo "Package up NGFW RPM's"
	sh "$WORKSPACE/image/install_ngfw_rpms.sh" $LINUX_RPM_DIR/$LINUX_TARGET_CPU $LINUX_RPM_DIR/$LINUX_TARGET_ARCH $FXOS_ROOT_PATH
	echo "Package livecore RPM"
	sh "$WORKSPACE/image/install_lcore_rpms.sh" $LINUX_RPM_DIR/$LINUX_TARGET_CPU $LINUX_RPM_DIR/$LINUX_TARGET_ARCH $FXOS_ROOT_PATH
	tar -C $LINUX_IMAGES_DIR -cf $CURRENT_DIR/{0}/$PLATFORM_IMAGE_FILE kernel-vmlinux.rpm
	tar -C $LINUX_IMAGES_DIR -rf $CURRENT_DIR/{0}/$PLATFORM_IMAGE_FILE kernel-dev.rpm
	tar -C $LINUX_IMAGES_DIR -rf $CURRENT_DIR/{0}/$PLATFORM_IMAGE_FILE linux-kernel
	tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/{0}/$PLATFORM_IMAGE_FILE rootfs-dev.tar.gz
	tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/{0}/$PLATFORM_IMAGE_FILE rootfs.img.gz
	tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/{0}/$PLATFORM_IMAGE_FILE wr-rpms
	tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/{0}/$PLATFORM_IMAGE_FILE util
fi
######################### DEBUG_ROOTFS ####################################
if [[ $DEBUG_ROOTFS = enable ]]
then
        # Determine if run-time rootfs supports backwards compatibility libs
        RT_ROOTFS=$(if [ -f "$ROOTFS-compat.gz" ]; then echo "$ROOTFS-compat"; else echo "$ROOTFS"; fi)
        echo "Creating dbg rootfs archive ..."
        rm -f $DBG_ROOTFS*
        rm -rf $DBG_ROOTFS_TMP
        mkdir -p $DBG_ROOTFS_TMP
        cd $DBG_ROOTFS_TMP
        $ZCAT $RT_ROOTFS.gz | cpio -idu --quiet || exit 1
        echo "Extracting dbg rpm's from $LINUX_IMAGES_DIR/dbg-rpms:"
        for f in $(find $LINUX_IMAGES_DIR/dbg-rpms -type f -name "*.rpm"); do
                echo "Extracting: $(basename $f)"
                cd $DBG_ROOTFS_TMP && $RPM2CPIO $f | cpio -idu --quiet || exit 1
                rm -f $f
        done

        # Add in kernel files, including the kernel-dev.rpm so we get the kconfig
        cd $DBG_ROOTFS_TMP	
        $RPM2CPIO $LINUX_IMAGES_DIR/kernel-vmlinux.rpm | \
	cpio -idu --quiet && \
	$RPM2CPIO $LINUX_IMAGES_DIR/kernel-dev.rpm | \
	cpio -idu --quiet || exit 1 && \
	if [ -f $DBG_ROOTFS_TMP/boot/vmlinux-*-yocto-standard ] && \
	[ -f $DBG_ROOTFS_TMP/boot/.debug/vmlinux-*-yocto-standard ]; then \
		$EU_UNSTRIP -f \
		$DBG_ROOTFS_TMP/boot/vmlinux-*-yocto-standard \
		$DBG_ROOTFS_TMP/boot/.debug/vmlinux-*-yocto-standard \
		-o $DBG_ROOTFS_TMP/boot/vmlinux-unstripped || exit 1; \
	else \
		echo "ERROR: Unable to unstip vmlinux as required files are missing"; \
		exit 1; \
	fi;

        # Add in OS compatibility libs if target supports it
        install_dbg_rootfs
        cd $DBG_ROOTFS_TMP && \
        find ! -perm -u=r -exec chmod u+r {{}} \\; && \
        tar -cf $DBG_ROOTFS * && \
        cd $imagebasedir && \
        rm -rf $DBG_ROOTFS_TMP
        if [ -d $APP_DIR ]; then
                echo "Archiving dbg symbols from: $APP_DIR"
                cd $APP_DIR && find -name *.$DBG_SYM_EXT | xargs tar -rf $DBG_ROOTFS
        fi

        if [ -f $LINUX_IMAGES_DIR/kdump.bin ]; then
              echo "Archiving kdump support files"
              tar -rf $DBG_ROOTFS $LINUX_IMAGES_DIR/kdump.bin;
        fi

        $GZIP $DBG_ROOTFS
        echo "The debug rootfs was enabled and the artifact is generated: $DBG_ROOTFS"
fi

if [[ $DEBUG_ROOTFS = enable ]]
then
      echo "DEBUG_ROOTFS IMAGE is $CURRENT_DIR/$X86_OUT_IMG_DEBUG_ROOTFS_FILENAME"
      ln -sf $DBG_ROOTFS.gz $CURRENT_DIR/$X86_OUT_IMG_DEBUG_ROOTFS_FILENAME
fi

############	Sign Image	############
echo "--> $SIGN_PARAMETERS"
echo "--> $CURRENT_DIR"
if [[ $PRE_COMMIT = "yes" ]]
then
        SWIMS_TICKET_DIRPATH="$HOME/.swims-tickets-precommit"
else
        SWIMS_TICKET_DIRPATH="$HOME/.swims-tickets"
fi
REPLACE_TOOL="$WORKSPACE/tools/replace_tag_in_file.py"
MY_DIR=$(echo "$SIGN_PARAMETERS" | cut -d':' -f1)
JSONFILE=$(echo "$SIGN_PARAMETERS" | cut -d':' -f2)
OUTFILE=$(echo "$SIGN_PARAMETERS" | cut -d':' -f3)
JSONTEMP="$WORKSPACE/Json_temp"

if [[ $BUILD_SESSION_TOKEN != "" ]];then
SWIMS_TICKET_CLI="True"
TREAT_AS_TOKEN="True"
export SWIMS_TOKEN_ENV_VAR="env SWIMS_OVERRIDE_TICKET_CLI_PARAM_WITH_ENV=$SWIMS_TICKET_CLI SWIMS_TREAT_TICKET_AS_TOKEN=$TREAT_AS_TOKEN SWIMS_SESSION_TOKEN=$BUILD_SESSION_TOKEN"
fi

LFBFF_DIR="$WORKSPACE/fxos/tools/lfbff_build/src"
LFBFF_MAKE="$LFBFF_DIR/lfbff_make"
LFBFF_MAKE_FLAGS="-S SWIMS_SERVER"

if [[ $KEYSIGNTYPE = REL ]];then
LFBFF_MAKE_FLAGS+=" -k release"
fi

if [[ $SWIMS_TICKET_FILEPATH != "" ]];then
LFBFF_MAKE_FLAGS+=" -O $SWIMS_TICKET_FILEPATH"
fi

LFBFF_MAKE_TOOL="$LFBFF_MAKE $LFBFF_MAKE_FLAGS"
cat $JSONFILE | sed -e "s/TIMESTAMP/$BUILD_TIMESTAMP/" | sed -e "s/OUTFILE/$OUTFILE/" | sed -e "s/KEY_SIGN_NAME/$KEYSIGNNAME/" | sed -e "s/KEY_NAME/$KEY_NAME/" | sed -e "s/KEY_VERSION/$KEY_VERSION/" | sed -e "s/PRODUCT_ID/$PRODUCT_ID/" | sed -e "s/OPTIONAL_PARAM//" > $JSONTEMP
mv -v $JSONTEMP $JSONFILE
$REPLACE_TOOL -f $JSONFILE -t SWIMS_TICKET_DIRPATH -p $SWIMS_TICKET_DIRPATH
pushd $MY_DIR
$SWIMS_TOKEN_ENV_VAR $LFBFF_MAKE_TOOL $JSONFILE
popd
############    Sign Packagegroups    ############
PKGGROUP_OUTPUT_DIR="$WORKSPACE/linux/pkggroups"
PKGGROUP_TEMPLATE="$WORKSPACE/image/build_templates/build_yocto_pkggroup.json"
IMAGE_OUTPUT_DIR="$CURRENT_DIR/{0}"

if [ -d "$PKGGROUP_OUTPUT_DIR" ] && [ -n "$(ls $PKGGROUP_OUTPUT_DIR/*.squashfs 2>/dev/null)" ]; then
    echo ""
    echo "=========================================="
    echo "Signing Packagegroups (Squashfs)"
    echo "=========================================="
    echo "Signing Type: $KEYSIGNTYPE"
    echo "Key Version: $KEY_VERSION (Extension: $IMAGE_FILE_EXT)"
    echo "Build Version: $ORIG_BUILD_VERSION"
    echo "Platform: {0}"
    echo "Note: Squashfs images will be signed for direct losetup mounting"
    echo ""
    for sqfsfile in $PKGGROUP_OUTPUT_DIR/*.squashfs; do
        [ -f "$sqfsfile" ] || continue
        pkgname=$(basename $sqfsfile .squashfs)
        pkgversion=$ORIG_BUILD_VERSION
        jsonfile=$PKGGROUP_OUTPUT_DIR/$pkgname.$ORIG_BUILD_VERSION.build.json
        outfile=fxos-$pkgname.$ORIG_BUILD_VERSION.$IMAGE_FILE_EXT
        echo "Signing $pkgname (version: $pkgversion)..."
        cp $PKGGROUP_TEMPLATE $jsonfile
        sed -i \
            -e "s/OUTFILE/$outfile/" \
            -e "s/TIMESTAMP/$BUILD_TIMESTAMP/" \
            -e "s/KEY_SIGN_NAME/$KEYSIGNNAME/" \
            -e "s/KEY_NAME/$KEY_NAME/" \
            -e "s/KEY_VERSION/$KEY_VERSION/" \
            -e "s/PRODUCT_ID/$PRODUCT_ID/" \
            -e "s/RELEASE_IMAGE_TYPE/$RELEASE_IMAGE_TYPE/" \
            -e "s|PKGGROUP_SWID|swid-$pkgname|" \
            -e "s|PKGGROUP_DESCRIPTION|Packagegroup $pkgname squashfs|" \
            -e "s/PKGGROUP_NAME/$outfile/" \
            -e "s/PKGGROUP_VERSION/$pkgversion/" \
            $jsonfile
        $REPLACE_TOOL \
            -f $jsonfile \
            -t PKGGROUP_PAYLOAD \
            -s PKGGROUP_SIZE \
            -n PKGGROUP_FILENAME \
            -c PKGGROUP_CHECKSUM \
            -p $sqfsfile
        sed -i "s|SWIMS_TICKET_DIRPATH|$SWIMS_TICKET_DIRPATH|g" $jsonfile
        pushd $PKGGROUP_OUTPUT_DIR > /dev/null
        $SWIMS_TOKEN_ENV_VAR $LFBFF_MAKE_TOOL $jsonfile
        popd > /dev/null || exit 1
        if [ -f "$PKGGROUP_OUTPUT_DIR/$outfile" ]; then
            mkdir -p $IMAGE_OUTPUT_DIR
            cp -f $PKGGROUP_OUTPUT_DIR/$outfile $IMAGE_OUTPUT_DIR/
            echo "  -> $IMAGE_OUTPUT_DIR/$outfile"
        else
            echo "ERROR: Signing failed for $pkgname"
            exit 1
        fi
        echo ""
    done
    echo "All packagegroups signed successfully"
fi    
echo "IMAGE is $CURRENT_DIR/{0}/$X86_OUT_IMG_FILENAME"
		""".format(LC_FXOS_TYPE, file1.path, SWTARGET, BZIMAGE, FXOS_TYPE, FXOS_IMAGE_PREFIX, file2.path),
    )
    return [DefaultInfo(files = depset([out]), executable = out)]

generate_json = rule(
    implementation = _generate_json_impl,
    attrs = {
        "input": attr.label_list(
            doc = "Rule to generate json",
        ),
        "LC_FXOS_TYPE": attr.string(doc = "Variable to hold LC_FXOS_TYPE"),
        "FXOS_TYPE": attr.string(doc = "Variable to hold FP3K_FXOS_TYPE"),
        "FXOS_IMAGE_PREFIX": attr.string(doc = "Variable to hold FP3K_FXOS_IMAGE_PREFIX"),
        "SWTARGET": attr.string(doc = "Variable to hold swtarget"),
        "BZIMAGE": attr.string(doc = "Variable to hold Bzimage"),
    },
    executable = True,
)

def _sign_ssp_smp_arm_virtual_image_impl(ctx):
    SWTARGET = ctx.attr.SWTARGET
    out = ctx.actions.declare_file("ssp_smp_image_signing.sh")
    ctx.actions.write(
        output = out,
        content =
            """
#!/bin/bash
source $WORKSPACE/global_variable_declaration.sh
PACKAGE_NAME="fpr9300"
CURRENT_DIR="$WORKSPACE/image"
PACKAGE_DEF_FILEPATH="$WORKSPACE/image/build_templates/$PACKAGE_NAME.def"
PACKAGE_TARGET_FILEPATH="$WORKSPACE/linux/rootfs/{0}-dir/usr/bin/platform_def.sh"
SSPOS_TEMPLATE_FILEPATH="$WORKSPACE/image/build_templates/build_ssp.json"
APP_DIR="$WORKSPACE/linux/rootfs/{0}-dir"
DBG_SYM_EXT="dbg"

if [[ $BUILD_ARM_VIRTUAL = 1 ]]
then
WR_TOOLROOT=$(cat "$WORKSPACE/fxos/tools/toolroot-arm" | xargs echo -n)
TOOLCHAIN_HOST_PATH=$WR_TOOLROOT/usr/bin/aarch64-wrs-linux
TOOLCHAIN_HOST_PREFIX=aarch64-wrs-linux-
TOOLCHAIN_HOST=$TOOLCHAIN_HOST_PATH/$TOOLCHAIN_HOST_PREFIX
FXOS_WRL_DIR="$WORKSPACE/fxos/linux/wrlinux-arm"
SWARCH=WRARM64
else
WR_TOOLROOT=$(cat "$WORKSPACE/fxos/tools/toolroot-x86" | xargs echo -n)
TOOLCHAIN_HOST_PATH=$WR_TOOLROOT/usr/bin/x86_64-wrs-linux
TOOLCHAIN_HOST_PREFIX=x86_64-wrs-linux-
TOOLCHAIN_HOST=$TOOLCHAIN_HOST_PATH/$TOOLCHAIN_HOST_PREFIX
FXOS_WRL_DIR="$WORKSPACE/fxos/linux/wrlinux"
SWARCH=WR64
fi

OBJCOPY=$TOOLCHAIN_HOST"objcopy"
STRIP=$TOOLCHAIN_HOST"strip"
ROOTFS="$WORKSPACE/linux//rootfs/{0}/rootfs.img"
ZCAT="$WR_TOOLROOT/usr/bin/zcat"
XZ="$WR_TOOLROOT/usr/bin/xz"
XZ_X86_OPTS="-T1 --x86 --lzma2=preset=9e,dict=256MiB"
ZSTD="$WR_TOOLROOT/usr/bin/zstd"
GZIP="$WR_TOOLROOT/usr/bin/gzip"
BUILD_TIMESTAMP=$(date +%s)
P4CHANGE_NUMBER="unknown"
LINUX_ROOT="$WORKSPACE/linux//{0}/root"
SYSROOT="$WORKSPACE/linux//rootfs/{0}/rootfs-dev.tar.gz"
FXOS_ROOT_PATH="$WORKSPACE/linux/rootfs/{0}"
compat_lib_file="$WORKSPACE/linux/install_compat_libs.sh"
RPM2CPIO="$WORKSPACE/tools/rpm2cpio.sh"
export SWARCH=$SWARCH
LINUX_DIR="$WORKSPACE/linux"
LINUX_RPM_DIR="$FXOS_WRL_DIR/export/RPMS"
LINUX_IMAGES_DIR="$FXOS_WRL_DIR/export/images/{0}"
CONVERT_VERS="$WORKSPACE/tools/convertVersionTool.py"
GRUB_IMAGES_DIR="$FXOS_WRL_DIR/export/images"

SSPOS_INTERIM_VERSION=$($CONVERT_VERS -a "$BUILD_VERSION")
PLATFORM_VERS=$($CONVERT_VERS -d "$BUILD_VERSION")
SSPOS_FILE_VERS=$($CONVERT_VERS -e "$BUILD_VERSION")
SSPOS_SYSROOT_FILENAME="fxos-k8-{0}.$SSPOS_FILE_VERS.tar"
BUILD_VERSION=$SSPOS_INTERIM_VERSION
KEY_NAME=FXOS
if [[ $KEYSIGNTYPE = DEV ]]
then
KEY_TYPE=S
KEY_VERSION=B
KEYSIGNNAME=$KEY_NAME$KEY_VERSION
else
KEY_TYPE=P
KEY_VERSION=A
KEYSIGNNAME=FXOS
fi
PRODUCT_ID=FPR9K-SUP
IMAGE_FILE_EXT=S$KEY_TYPE$KEY_VERSION
IMAGE_FILE_EXT_DEBUG_ROOTFS="dbg.tar.gz"
SSPOS_JSON_FILEPATH="$WORKSPACE/image/build_ssp.json"
SSPOS_OUT_IMAGE_PREFIX=$(cat $PACKAGE_DEF_FILEPATH | grep "SSPOS_OUT_IMAGE_PREFIX"| cut -d'=' -f2 | sed 's/ //g')
SSPOS_IN_IMAGE_PREFIX=$(cat $PACKAGE_DEF_FILEPATH | grep "SSPOS_IN_IMAGE_PREFIX" ||cut -d'=' -f2 | sed 's/ //g') 
SSPOS_OUT_IMG_FILENAME="$SSPOS_OUT_IMAGE_PREFIX.$SSPOS_FILE_VERS.$IMAGE_FILE_EXT"
SSPOS_OUT_IMG_DEBUG_ROOTFS_FILENAME="fxos-k8-{0}.$SSPOS_FILE_VERS.$IMAGE_FILE_EXT_DEBUG_ROOTFS"
SSPOS_IN_IMG_FILENAME="$SSPOS_IN_IMAGE_PREFIX.$SSPOS_FILE_VERS.$IMAGE_FILE_EXT"
SIGN_PARAMETERS="$CURRENT_DIR:$SSPOS_JSON_FILEPATH:$SSPOS_OUT_IMG_FILENAME"
FXOS_ROOTFS="$FXOS_ROOT_PATH/rootfs.img-compat.xz"
FXOS_BZIMAGE="$LINUX_IMAGES_DIR/linux-kernel"
SSPOS_IMAGE_SWID=$(cat $PACKAGE_DEF_FILEPATH | grep "SSPOS_IMAGE_SWID" | cut -d'=' -f2 | sed 's/ //g')
SSPOS_IMAGE_CTRLTYPE=$(cat $PACKAGE_DEF_FILEPATH |  grep "SSPOS_IMAGE_CTRLTYPE" |cut -d'=' -f2 | sed 's/ //g')
RELEASE_IMAGE_TYPE=1
if [[ $RELEASE = 1 ]]
then
RELEASE_IMAGE_TYPE=2
fi
REPLACE_TOOL="$WORKSPACE/tools/replace_tag_in_file.py"
if [[ $PRE_COMMIT = "yes" ]]
then
        SWIMS_TICKET_DIRPATH="$HOME/.swims-tickets-precommit"
else
        SWIMS_TICKET_DIRPATH="$HOME/.swims-tickets"
fi

if [[ $BUILD_SESSION_TOKEN != "" ]];then
SWIMS_TICKET_CLI="True"
TREAT_AS_TOKEN="True"
export SWIMS_TOKEN_ENV_VAR="env SWIMS_OVERRIDE_TICKET_CLI_PARAM_WITH_ENV=$SWIMS_TICKET_CLI SWIMS_TREAT_TICKET_AS_TOKEN=$TREAT_AS_TOKEN SWIMS_SESSION_TOKEN=$BUILD_SESSION_TOKEN"
fi

LFBFF_DIR="$WORKSPACE/fxos/tools/lfbff_build/src"
LFBFF_MAKE="$LFBFF_DIR/lfbff_make"
LFBFF_MAKE_FLAGS="-S SWIMS_SERVER"

if [[ $KEYSIGNTYPE = REL ]];then
LFBFF_MAKE_FLAGS+=" -k release"
fi

if [[ $SWIMS_TICKET_FILEPATH != "" ]];then
LFBFF_MAKE_FLAGS+=" -O $SWIMS_TICKET_FILEPATH"
fi

LFBFF_MAKE_TOOL="$LFBFF_MAKE $LFBFF_MAKE_FLAGS"
LINUX_BASE_ROOTFS="$LINUX_IMAGES_DIR/rootfs.cpio.gz"
imagebasedir="$WORKSPACE/linux"
FXOS_COMPAT_LIST="2.14.0.372 \
		  2.16.0.128 \
		  2.17.0.518 \
		  2.18.0.520 \
		  82.17.26.1001"
app_dir(){{
	mkdir -p $APP_DIR/opt
	mkdir -p $APP_DIR/usr
	mkdir -p $APP_DIR/usr/lib64
	mkdir -p $APP_DIR/etc
}}

strip_app_dir(){{
echo Stripping application dir:$APP_DIR
for file in $(find "$APP_DIR" ! -name "*.$DBG_SYM_EXT" -type f | xargs file -i | grep 'sharedlib' | cut -d: -f1); do
    file $file | grep "not stripped" &> /dev/null
    if [ $? == 0 ]; then
      bn=$(basename $file)
      cd $(dirname $file) && chmod u+w $bn
      $OBJCOPY --only-keep-debug $bn $bn.$DBG_SYM_EXT
      $STRIP --strip-unneeded $bn
      $OBJCOPY --add-gnu-debuglink=$bn.$DBG_SYM_EXT $bn
    fi
done
wait
for file in $(find $APP_DIR ! -name "*.$DBG_SYM_EXT" -type f | xargs file -i | grep 'executable' | cut -d: -f1); do
     file $file | grep "not stripped" &> /dev/null
     if [ $? == 0 ]; then
         bn=$(basename $file)
         cd $(dirname $file) && chmod u+w $bn
         $OBJCOPY --only-keep-debug $bn $bn.$DBG_SYM_EXT
         $OBJCOPY -S --remove-section=.comment --remove-section=.note $bn
         $OBJCOPY --add-gnu-debuglink=$bn.$DBG_SYM_EXT $bn
     fi
done
wait
}}

rootfs-common(){{
$WORKSPACE/tools/gcov/build_check_gcov_env.py -j $WORKSPACE/tools/gcov/gcov_config.json -d $WORKSPACE
if [ -d "$WORKSPACE/linux//rootfs/{0}" ]; then rm -rf $ROOTFS $ROOTFS.[gx]z $ROOTFS-compat.[gx]z --verbose;fi
mkdir -p $WORKSPACE/linux//rootfs/{0}
if [ ! -d "$WORKSPACE/linux//rootfs/{0}" ]; then mkdir -p "$WORKSPACE/linux//rootfs/{0}" --verbose;fi
$ZCAT $LINUX_BASE_ROOTFS > $ROOTFS
chmod +w $ROOTFS
echo "version: $SSPOS_INTERIM_VERSION" > $APP_DIR/etc/version.txt
echo "date: $BUILD_TIMESTAMP" >> $APP_DIR/etc/version.txt
echo "change: $P4CHANGE_NUMBER" >> $APP_DIR/etc/version.txt
echo "" > $APP_DIR/etc/issue
echo "" > $APP_DIR/etc/issue.net
if [ -e $APP_DIR/etc/defaultPreBanner.txt ]; then cp $APP_DIR/etc/defaultPreBanner.txt $APP_DIR/etc/issue.ucsdefault --verbose; fi
if [ -e $APP_DIR/opt/bootcli/cli_env_files/model.conf ]; then \
sed -i "s/^version = [0-9\\.()]*$/version = $BUILD_VERSION/g" $APP_DIR/opt/bootcli/cli_env_files/model.conf;fi
if [ -e $APP_DIR/opt/bootcli/cli_env_files/model_fxos.conf ]; then \
sed -i "s/^version = [0-9\\.()]*$/version = $BUILD_VERSION/g" $APP_DIR/opt/bootcli/cli_env_files/model_fxos.conf; fi

mkdir -p $APP_DIR/usr/local
if [ -f $LINUX_IMAGES_DIR/kdump.bin ]; then
cp $LINUX_IMAGES_DIR/kdump.bin $APP_DIR/usr/bin/kdump.bin
fi

if [[ $RELEASE = 1 ]]
then
        rm -rf $APP_DIR/etc/.dbg_image
else
        touch $APP_DIR/etc/.dbg_image
fi
if [ -d $APP_DIR ]; then \
        cd $APP_DIR && find opt ! -name "*.$DBG_SYM_EXT" | \
           cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
        cd $APP_DIR && find usr ! -name "*.$DBG_SYM_EXT" | \
           cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
        cd $APP_DIR && find etc ! -name "*.$DBG_SYM_EXT" | \
           cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
fi
if [ -d $APP_DIR/isan ]; then \
        cd $APP_DIR && find isan ! -name "*.$DBG_SYM_EXT" | \
           cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
fi
if [ -d $APP_DIR/lib64 ]; then \
        cd $APP_DIR && find lib64 ! -name "*.$DBG_SYM_EXT" | \
           cpio --quiet -Ao -H newc --owner root:root -F $ROOTFS || exit 1; \
fi

if [[ $SWARCH = WRARM64 ]]; then
    if [[ $BUILD_ARM_VIRTUAL = 1 ]]; then
        $XZ -9 -k -f $ROOTFS
    else
        $ZSTD -T0 --no-check -o $ROOTFS.xz -19 -k -f $ROOTFS
    fi
elif [[ $SWARCH = WR64 ]]; then
    if [[ {0} = ssp* ]]; then
        $XZ $XZ_X86_OPTS -k -f $ROOTFS
    else
        $XZ -9 -k -f $ROOTFS
    fi
else
    $XZ -9 -k -f $ROOTFS
fi
$GZIP -f $ROOTFS
}}

install_fxos_compat(){{
echo "Install FXOS backwards compatibility libs"
cd $imagebasedir
for FXOS_COMPAT_VERSION in $FXOS_COMPAT_LIST; do \
	$compat_lib_file \
	"$FXOS_COMPAT_VERSION" \
	"$imagebasedir" \
	"$SWARCH" \
	"{0}" \
	"$APP_DIR" \
	"$RPM2CPIO" || exit 1
done
}}

strip_compat_dpdk_pmds(){{
# Strip DPDK PMD drivers for hardware not present in FPR-4100/9300
# from compat-libs.  The compat RPMs (e.g. dpdk-21.11.0 from FXOS
# 2.14.0) ship all 123 PMDs; only a handful are needed at runtime.
if [ -d $APP_DIR/usr/lib64/dpdk ]; then
  echo "Stripping unused compat DPDK PMDs"
  for drv in \
    librte_event_cnxk librte_event_octeontx librte_event_octeontx2 \
    librte_event_dpaa librte_event_dpaa2 librte_event_opdl \
    librte_net_cnxk librte_net_octeontx librte_net_octeontx2 \
    librte_net_octeontx_ep librte_net_thunderx \
    librte_net_bnxt librte_net_bnx2x \
    librte_net_qede librte_net_liquidio \
    librte_net_hns3 librte_net_hinic \
    librte_net_sfc librte_net_cxgbe \
    librte_net_dpaa librte_net_dpaa2 \
    librte_crypto_cnxk librte_crypto_octeontx librte_crypto_octeontx2 \
    librte_crypto_dpaa_sec librte_crypto_dpaa2_sec \
    librte_crypto_caam_jr librte_crypto_ccp librte_crypto_bcmfs \
    librte_common_cnxk librte_common_octeontx librte_common_octeontx2 \
    librte_common_dpaax librte_common_cpt librte_common_sfc_efx \
    librte_raw_cnxk_bphy librte_raw_cnxk_gpio librte_raw_dpaa2_cmdif librte_raw_dpaa2_qdma \
    librte_mempool_cnxk librte_mempool_octeontx librte_mempool_octeontx2 \
    librte_mempool_dpaa librte_mempool_dpaa2 \
    librte_baseband_acc100 librte_baseband_fpga_5gnr_fec \
    librte_baseband_fpga_lte_fec librte_baseband_la12xx \
    librte_dma_cnxk librte_dma_dpaa librte_dma_dpaa2 librte_dma_hisilicon \
    librte_compress_octeontx librte_regex_mlx5 librte_regex_octeontx2 \
    librte_vdpa_sfc; do
    rm -f $APP_DIR/usr/lib64/dpdk/pmds-*/$drv.so*
  done
fi
}}

rootfs-compat(){{
strip_compat_dpdk_pmds
rootfs-common
mv $ROOTFS.xz $ROOTFS-compat.xz
mv $ROOTFS.gz $ROOTFS-compat.gz
}}

sysroot_archive(){{
echo "Archive the sysroot"
cd $LINUX_ROOT && tar -I $GZIP --exclude='usr/bin' --exclude='usr/share' -cf $SYSROOT *
}}

ssp_rootfs(){{
echo "Restore the backed up rootfs without compat libs"
mv -f $FXOS_ROOT_PATH/rootfs.img.gz.bck $FXOS_ROOT_PATH/rootfs.img.gz
mv -f $FXOS_ROOT_PATH/rootfs.img.xz.bck $FXOS_ROOT_PATH/rootfs.img.xz
echo "Package up NGFW RPM's"
sh "$WORKSPACE/image/install_ngfw_rpms.sh" $LINUX_RPM_DIR/corei7_64 $LINUX_RPM_DIR/intel_x86_64 $FXOS_ROOT_PATH
echo "Package livecore RPM"
sh "$WORKSPACE/image/install_lcore_rpms.sh" $LINUX_RPM_DIR/corei7_64 $LINUX_RPM_DIR/intel_x86_64 $FXOS_ROOT_PATH
tar -C $LINUX_IMAGES_DIR -cf $CURRENT_DIR/$SSPOS_SYSROOT_FILENAME kernel-vmlinux.rpm
tar -C $LINUX_IMAGES_DIR -rf $CURRENT_DIR/$SSPOS_SYSROOT_FILENAME kernel-dev.rpm
tar -C $LINUX_IMAGES_DIR -rf $CURRENT_DIR/$SSPOS_SYSROOT_FILENAME linux-kernel
tar -C $LINUX_DIR/rootfs/{0} -rf $CURRENT_DIR/$SSPOS_SYSROOT_FILENAME rootfs-dev.tar.gz
tar -C $LINUX_DIR/rootfs/{0} -rf $CURRENT_DIR/$SSPOS_SYSROOT_FILENAME rootfs.img.gz
tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/$SSPOS_SYSROOT_FILENAME wr-rpms
tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/$SSPOS_SYSROOT_FILENAME util
tar -C $GRUB_IMAGES_DIR -rf $CURRENT_DIR/$SSPOS_SYSROOT_FILENAME grub-efi-bootx64.efi
}}

arm_virtual_rootfs(){{
CURRENT_DIR="$WORKSPACE/image"
LINUX_TARGET_CPU="armv8a"
LINUX_TARGET_ARCH="genericarm64"
PLATFORM_IMAGE_DIR=$CURRENT_DIR/arm_virtual
mkdir -p $PLATFORM_IMAGE_DIR

CONVERT_VERS=$WORKSPACE/tools/convertVersionTool.py
PLATFORM_FILE_VERS=$($CONVERT_VERS -e "$BUILD_VERSION")
PLATFORM_INTERIM_VERS=$($CONVERT_VERS -a "$BUILD_VERSION")
PLATFORM_VERS=$($CONVERT_VERS -d "$BUILD_VERSION")
PLATFORM_IMAGE_FILE="$PLATFORM_IMAGE_DIR/fxos-k8-{0}.$SSPOS_FILE_VERS.tar"
GRUB_IMAGES_DIR="$WORKSPACE/fxos/linux/wrlinux-arm/export/images"
echo "Package up NGFW RPM's"
sh "$WORKSPACE/image/install_ngfw_rpms.sh" $LINUX_RPM_DIR/$LINUX_TARGET_CPU $LINUX_RPM_DIR/$LINUX_TARGET_ARCH $FXOS_ROOT_PATH
echo "Package livecore RPM"
sh "$WORKSPACE/image/install_lcore_rpms.sh" $LINUX_RPM_DIR/$LINUX_TARGET_CPU $LINUX_RPM_DIR/$LINUX_TARGET_ARCH $FXOS_ROOT_PATH

tar -C $LINUX_IMAGES_DIR -cf $PLATFORM_IMAGE_FILE kernel-vmlinux.rpm
tar -C $LINUX_IMAGES_DIR -rf $PLATFORM_IMAGE_FILE kernel-dev.rpm
tar -C $LINUX_IMAGES_DIR -rf $PLATFORM_IMAGE_FILE linux-kernel
tar -C $FXOS_ROOT_PATH -rf $PLATFORM_IMAGE_FILE rootfs-dev.tar.gz
tar -C $FXOS_ROOT_PATH -rf $PLATFORM_IMAGE_FILE rootfs.img.gz
tar -C $FXOS_ROOT_PATH -rf $PLATFORM_IMAGE_FILE wr-rpms
tar -C $FXOS_ROOT_PATH -rf $PLATFORM_IMAGE_FILE util
tar -C $GRUB_IMAGES_DIR -rf $PLATFORM_IMAGE_FILE grub-efi-bootaa64.efi
}}

arm_virtual_debug(){{
# Determine if run-time rootfs supports backwards compatibility libs
ROOTFS="$WORKSPACE/linux//rootfs/$SWTARGET/rootfs.img"
DBG_ROOTFS="$WORKSPACE/linux//rootfs/$SWTARGET/rootfs-dbg.tar"
DBG_ROOTFS_TMP="$WORKSPACE/linux//rootfs/$SWTARGET/tmp"
WR_TOOLROOT=$(cat "$WORKSPACE/fxos/tools/toolroot-x86" | xargs echo -n)
EU_UNSTRIP="$WR_TOOLROOT/usr/bin/eu-unstrip"
ZCAT="$WR_TOOLROOT/usr/bin/zcat"
GZIP="$WR_TOOLROOT/usr/bin/gzip"
RPM2CPIO="$WORKSPACE/tools/rpm2cpio.sh"
APP_DIR="$WORKSPACE/linux//rootfs/$SWTARGET-dir"
DBG_SYM_EXT="dbg"
LINUX_IMAGES_DIR="$FXOS_WRL_DIR/export/images/$SWTARGET"
FXOS_ROOT_PATH="$WORKSPACE/linux/rootfs/$SWTARGET"
LINUX_RPM_DIR="$FXOS_WRL_DIR/export/RPMS"
PLATFORM_DBG_FILE=fxos-k8-$SWTARGET.$SSPOS_FILE_VERS.dbg.tar.gz
imagebasedir="$WORKSPACE/linux"
install_dbg_rootfs(){{
if [[ $RT_ROOTFS =~ .*-compat ]];then
cd $imagebasedir
for FXOS_COMPAT_VERSION in $FXOS_COMPAT_LIST; do \
        $imagebasedir/install_compat_libs.sh \
        "$FXOS_COMPAT_VERSION" \
        "$imagebasedir" \
        "$SWARCH" \
        "$SWTARGET" \
        "$DBG_ROOTFS_TMP" \
        "$RPM2CPIO" \
        "debug" || exit 1
done
fi
}}
if [[ $DEBUG_ROOTFS = enable ]]
then
        # Determine if run-time rootfs supports backwards compatibility libs
        RT_ROOTFS=$(if [ -f "$ROOTFS-compat.gz" ]; then echo "$ROOTFS-compat"; else echo "$ROOTFS"; fi)
        echo "Creating dbg rootfs archive ..."
        rm -f $DBG_ROOTFS*
        rm -rf $DBG_ROOTFS_TMP
        mkdir -p $DBG_ROOTFS_TMP
        cd $DBG_ROOTFS_TMP
        $ZCAT $RT_ROOTFS.gz | cpio -idu --quiet || exit 1
        echo "Extracting dbg rpm's from $LINUX_IMAGES_DIR/dbg-rpms:"
        for f in $(find $LINUX_IMAGES_DIR/dbg-rpms -type f -name "*.rpm"); do
                echo "Extracting: $(basename $f)"
                cd $DBG_ROOTFS_TMP && $RPM2CPIO $f | cpio -idu --quiet || exit 1
                rm -f $f
        done

        # Add in kernel files
        cd $DBG_ROOTFS_TMP
        $RPM2CPIO $LINUX_IMAGES_DIR/kernel-vmlinux.rpm | cpio -idu --quiet || exit 1 && \
        if [ -f $DBG_ROOTFS_TMP/boot/vmlinux-*-yocto-standard ] && \
        [ -f $DBG_ROOTFS_TMP/boot/.debug/vmlinux-*-yocto-standard ]; then \
                $EU_UNSTRIP -f \
                $DBG_ROOTFS_TMP/boot/vmlinux-*-yocto-standard \
                $DBG_ROOTFS_TMP/boot/.debug/vmlinux-*-yocto-standard \
                -o $DBG_ROOTFS_TMP/boot/vmlinux-unstripped || exit 1; \
        else \
                echo "ERROR: Unable to unstip vmlinux as required files are missing"; \
                exit 1; \
        fi;

        # Add in OS compatibility libs if target supports it
        install_dbg_rootfs
        cd $DBG_ROOTFS_TMP && \
        find ! -perm -u=r -exec chmod u+r {{}} \\; && \
        tar -cf $DBG_ROOTFS * && \
        cd $imagebasedir && \
        rm -rf $DBG_ROOTFS_TMP
        if [ -d $APP_DIR ]; then
                echo "Archiving dbg symbols from: $APP_DIR"
                cd $APP_DIR && find -name *.$DBG_SYM_EXT | xargs tar -rf $DBG_ROOTFS
	fi
        if [ -f $LINUX_IMAGES_DIR/kdump.bin ]; then
              echo "Archiving kdump support files"
              tar -rf $DBG_ROOTFS $LINUX_IMAGES_DIR/kdump.bin;
        fi

        $GZIP $DBG_ROOTFS
        echo "The debug rootfs was enabled and the artifact is generated: $DBG_ROOTFS"
	rm -f $PLATFORM_DBG_FILE
	ln -s $FXOS_ROOT_PATH/rootfs-dbg.tar.gz $PLATFORM_DBG_FILE
fi
}}

generate_json_ssp(){{
echo "SIGN_PARAMETERS=$SIGN_PARAMETERS"
echo "BUILD_VERSION=$BUILD_VERSION"
echo "SSPOS_FILE_VERS=$SSPOS_FILE_VERS"
echo "FILE_NAME=$SSPOS_OUT_IMG_FILENAME"
cat $SSPOS_TEMPLATE_FILEPATH | \
sed -e "s/IMAGE_FILENAME/$SSPOS_IN_IMG_FILENAME/" | \
sed -e "s#FXOS_ROOTFS_FILENAME#$FXOS_ROOTFS#" | \
sed -e "s#FXOS_BZKERNEL_FILENAME#$FXOS_BZIMAGE#" | \
sed -e "s/IMAGE_VERSION/$PLATFORM_VERS/" |  \
sed -e "s/IMAGE_INTERIM_VERSION/$SSPOS_INTERIM_VERSION/" | \
sed -e "s/PLATFORM_VERSION/$SSPOS_INTERIM_VERSION/" | \
sed -e "s/SSPOS_IMAGE_SWID/$SSPOS_IMAGE_SWID/" | \
sed -e "s/SSPOS_IMAGE_CTRLTYPE/$SSPOS_IMAGE_CTRLTYPE/" | \
sed -e "s/RELEASE_IMAGE_TYPE/$RELEASE_IMAGE_TYPE/" | \
sed -e "s/FXOS_KDUMP_CMD/$CRASHKERNEL_PARAM/g" > $SSPOS_JSON_FILEPATH
}}

sign_ssp_image(){{
echo "--> $SIGN_PARAMETERS"
pwd
MY_DIR=$(echo "$SIGN_PARAMETERS" | cut -d':' -f1)
JSONFILE=$(echo "$SIGN_PARAMETERS" | cut -d':' -f2)
OUTFILE=$(echo "$SIGN_PARAMETERS" | cut -d':' -f3)
JSONTEMP="$WORKSPACE/Json_temp"
 cat $JSONFILE | sed -e "s/TIMESTAMP/$BUILD_TIMESTAMP/" | sed -e "s/OUTFILE/$OUTFILE/" | sed -e "s/KEY_SIGN_NAME/$KEYSIGNNAME/" | sed -e "s/KEY_NAME/$KEY_NAME/" | sed -e "s/KEY_VERSION/$KEY_VERSION/" | sed -e "s/PRODUCT_ID/$PRODUCT_ID/" | sed -e "s/OPTIONAL_PARAM//" > $JSONTEMP
mv -v $JSONTEMP $JSONFILE
$REPLACE_TOOL -f $JSONFILE -t SWIMS_TICKET_DIRPATH -p $SWIMS_TICKET_DIRPATH
pushd $MY_DIR
$SWIMS_TOKEN_ENV_VAR $LFBFF_MAKE_TOOL $JSONFILE
popd
if [[ $DEBUG_ROOTFS = enable ]]
then
      echo "DEBUG_ROOTFS IMAGE is $CURRENT_DIR/$SSPOS_OUT_IMG_DEBUG_ROOTFS_FILENAME"
      ln -sf $DBG_ROOTFS.gz $CURRENT_DIR/$SSPOS_OUT_IMG_DEBUG_ROOTFS_FILENAME
else
      rm -f $CURRENT_DIR/$SSPOS_OUT_IMG_DEBUG_ROOTFS_FILENAME
fi
echo "IMAGE is $SSPOS_OUT_IMG_FILENAME"
}}

smp_rootfs(){{
PLATFORM_INTERIM_VERS=$($CONVERT_VERS -a "$BUILD_VERSION")
PLATFORM_VERS=$($CONVERT_VERS -d "$BUILD_VERSION")
PLATFORM_FILE_VERS=$($CONVERT_VERS -e "$BUILD_VERSION")
PLATFORM_IMAGE_FILE="fxos-k8-{0}.$SSPOS_FILE_VERS.tar"
BUILD_VERSION=$PLATFORM_INTERIM_VERS
app_dir
strip_app_dir
rootfs-common
sysroot_archive
echo "Package up ASAv RPM's"
sh "$WORKSPACE/image/install_asav_rpms.sh" $LINUX_RPM_DIR/corei7_64 $LINUX_RPM_DIR/intel_x86_64 $FXOS_ROOT_PATH
echo "Package livecore RPM"
sh "$WORKSPACE/image/install_lcore_rpms.sh" $LINUX_RPM_DIR/corei7_64 $LINUX_RPM_DIR/intel_x86_64 $FXOS_ROOT_PATH
tar -C $LINUX_IMAGES_DIR -cf $CURRENT_DIR/$PLATFORM_IMAGE_FILE kernel-vmlinux.rpm
tar -C $LINUX_IMAGES_DIR -rf $CURRENT_DIR/$PLATFORM_IMAGE_FILE kernel-dev.rpm
tar -C $LINUX_IMAGES_DIR -rf $CURRENT_DIR/$PLATFORM_IMAGE_FILE linux-kernel
tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/$PLATFORM_IMAGE_FILE rootfs-dev.tar.gz
tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/$PLATFORM_IMAGE_FILE rootfs.img.gz
tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/$PLATFORM_IMAGE_FILE wr-rpms
tar -C $FXOS_ROOT_PATH -rf $CURRENT_DIR/$PLATFORM_IMAGE_FILE util
tar -C $GRUB_IMAGES_DIR -rf $CURRENT_DIR/$PLATFORM_IMAGE_FILE grub-efi-bootx64.efi
}}

if [[ {0} = ssp* ]]
then
  echo "#!/bin/bash" > $PACKAGE_TARGET_FILEPATH
  cat $PACKAGE_DEF_FILEPATH | grep ":=" | sed 's/ //g' | sed 's/://g' >> $PACKAGE_TARGET_FILEPATH
  chmod 755 $PACKAGE_TARGET_FILEPATH
  app_dir
  strip_app_dir
  rootfs-common
  sysroot_archive
  echo "Backup the OS image without compat libs for later packaging into $SSPOS_SYSROOT_FILENAME"
  mv -f $FXOS_ROOT_PATH/rootfs.img.gz $FXOS_ROOT_PATH/rootfs.img.gz.bck
  mv -f $FXOS_ROOT_PATH/rootfs.img.xz $FXOS_ROOT_PATH/rootfs.img.xz.bck
  app_dir
  install_fxos_compat
  strip_app_dir
  rootfs-compat
  ssp_rootfs
  generate_json_ssp
  ############    debug-rootfs    ###############
  ROOTFS="$WORKSPACE/linux//rootfs/{0}/rootfs.img"
  DBG_ROOTFS="$WORKSPACE/linux//rootfs/{0}/rootfs-dbg.tar"
  DBG_ROOTFS_TMP="$WORKSPACE/linux//rootfs/{0}/tmp"
  ZCAT="$WR_TOOLROOT/usr/bin/zcat"
  EU_UNSTRIP="$WR_TOOLROOT/usr/bin/eu-unstrip"
  GZIP="$WR_TOOLROOT/usr/bin/gzip"
  RPM2CPIO="$WORKSPACE/tools/rpm2cpio.sh"
  APP_DIR="$WORKSPACE/linux//rootfs/{0}-dir"
  DBG_SYM_EXT="dbg"
  FXOS_WRL_DIR="$WORKSPACE/fxos/linux/wrlinux"
  SWARCH=WR64
  LINUX_IMAGES_DIR="$FXOS_WRL_DIR/export/images/{0}"
  imagebasedir="$WORKSPACE/linux"
  install_dbg_rootfs(){{
  cd $imagebasedir
  for FXOS_COMPAT_VERSION in $FXOS_COMPAT_LIST; do \
        $imagebasedir/install_compat_libs.sh \
        "$FXOS_COMPAT_VERSION" \
        "$imagebasedir" \
        "$SWARCH" \
        "{0}" \
        "$DBG_ROOTFS_TMP" \
        "$RPM2CPIO" \
	"debug" || exit 1
  done
  }}
  if [[ $DEBUG_ROOTFS = enable ]]
  then
	  # Determine if run-time rootfs supports backwards compatibility libs
	  RT_ROOTFS=$(if [ -f "$ROOTFS-compat.gz" ]; then echo "$ROOTFS-compat"; else echo "$ROOTFS"; fi)
          echo "Creating dbg rootfs archive ..."
	  rm -f $DBG_ROOTFS*
	  rm -rf $DBG_ROOTFS_TMP
	  mkdir -p $DBG_ROOTFS_TMP
	  cd $DBG_ROOTFS_TMP
	  $ZCAT $RT_ROOTFS.gz | cpio -idu --quiet || exit 1
	  echo "Extracting dbg rpm's from $LINUX_IMAGES_DIR:"
	  for f in $(find $LINUX_IMAGES_DIR -type f -name "*-dbg-*"); do
    		  echo "Extracting: $(basename $f)"
    		  cd $DBG_ROOTFS_TMP && $RPM2CPIO $f | cpio -idu --quiet || exit 1
    		  rm -f $f
	  done

	  # Add in kernel files
          cd $DBG_ROOTFS_TMP
          $RPM2CPIO $LINUX_IMAGES_DIR/kernel-vmlinux.rpm | cpio -idu --quiet || exit 1 && \
	if [ -f $DBG_ROOTFS_TMP/boot/vmlinux-*-yocto-standard ] && \
	[ -f $DBG_ROOTFS_TMP/boot/.debug/vmlinux-*-yocto-standard ]; then \
		$EU_UNSTRIP -f \
		$DBG_ROOTFS_TMP/boot/vmlinux-*-yocto-standard \
		$DBG_ROOTFS_TMP/boot/.debug/vmlinux-*-yocto-standard \
		-o $DBG_ROOTFS_TMP/boot/vmlinux-unstripped || exit 1; \
	else \
		echo "ERROR: Unable to unstip vmlinux as required files are missing"; \
		exit 1; \
	fi;

	  # Add in OS compatibility libs if target supports it
          install_dbg_rootfs
	  cd $DBG_ROOTFS_TMP && \
	  find ! -perm -u=r -exec chmod u+r {{}} \\; && \
	  tar -cf $DBG_ROOTFS * && \
	  cd $imagebasedir && \
	  rm -rf $DBG_ROOTFS_TMP
	  if [ -d $APP_DIR ]; then
    		  echo "Archiving dbg symbols from: $APP_DIR"
    		  cd $APP_DIR && find -name *.$DBG_SYM_EXT | xargs tar -rf $DBG_ROOTFS
	  fi

          if [ -f $LINUX_IMAGES_DIR/kdump.bin ]; then
	      echo "Archiving kdump support files"
	      tar -rf $DBG_ROOTFS $LINUX_IMAGES_DIR/kdump.bin;
          fi

	  $GZIP $DBG_ROOTFS
	  echo "The debug rootfs was enabled and the artifact is generated: $DBG_ROOTFS"
  fi
  ############	end_debug_rootfs  ###############
  sign_ssp_image
fi

if [[ {0} = smp* ]]
then
app_dir
strip_app_dir
rootfs-common
sysroot_archive
smp_rootfs
############    debug-rootfs    ###############
IMAGE_FILE_EXT_DEBUG_ROOTFS="dbg.tar.gz"
SMPOS_DEBUG_ROOTFS_IMAGE_FILE="fxos-k8-{0}.$SSPOS_FILE_VERS.$IMAGE_FILE_EXT_DEBUG_ROOTFS"
ROOTFS="$WORKSPACE/linux//rootfs/{0}/rootfs.img"
DBG_ROOTFS="$WORKSPACE/linux//rootfs/{0}/rootfs-dbg.tar"
DBG_ROOTFS_TMP="$WORKSPACE/linux//rootfs/{0}/tmp"
ZCAT="$WR_TOOLROOT/usr/bin/zcat"
EU_UNSTRIP="$WR_TOOLROOT/usr/bin/eu-unstrip"
GZIP="$WR_TOOLROOT/usr/bin/gzip"
RPM2CPIO="$WORKSPACE/tools/rpm2cpio.sh"
APP_DIR="$WORKSPACE/linux//rootfs/{0}-dir"
DBG_SYM_EXT="dbg"
FXOS_WRL_DIR="$WORKSPACE/fxos/linux/wrlinux"
SWARCH=WR64
IMAGE_DIR="$WORKSPACE/image"
LINUX_IMAGES_DIR="$FXOS_WRL_DIR/export/images/{0}"
imagebasedir="$WORKSPACE/linux"
install_dbg_rootfs(){{
if [[ $RT_ROOTFS =~ .*-compat ]];then
cd $imagebasedir
for FXOS_COMPAT_VERSION in $FXOS_COMPAT_LIST; do \
        $imagebasedir/install_compat_libs.sh \
        "$FXOS_COMPAT_VERSION" \
        "$imagebasedir" \
        "$SWARCH" \
        "{0}" \
        "$DBG_ROOTFS_TMP" \
        "$RPM2CPIO" \
	"debug" || exit 1
done
fi
}}
if [[ $DEBUG_ROOTFS = enable ]]
then
	#Determine if run-time rootfs supports backwards compatibility libs
	RT_ROOTFS=$(if [ -f "$ROOTFS-compat.gz" ]; then echo "$ROOTFS-compat"; else echo "$ROOTFS"; fi)
        echo "Creating dbg rootfs archive ..."
	rm -f $DBG_ROOTFS*
	rm -rf $DBG_ROOTFS_TMP
	mkdir -p $DBG_ROOTFS_TMP
	cd $DBG_ROOTFS_TMP
	$ZCAT $RT_ROOTFS.gz | cpio -idu --quiet || exit 1
	echo "Extracting dbg rpm's from $LINUX_IMAGES_DIR:"
	for f in $(find $LINUX_IMAGES_DIR -type f -name "*-dbg-*"); do
    		echo "Extracting: $(basename $f)"
    		cd $DBG_ROOTFS_TMP && $RPM2CPIO $f | cpio -idu --quiet || exit 1
    		rm -f $f
	done

        # Add in kernel files
        cd $DBG_ROOTFS_TMP
        $RPM2CPIO $LINUX_IMAGES_DIR/kernel-vmlinux.rpm | cpio -idu --quiet || exit 1 && \
	if [ -f $DBG_ROOTFS_TMP/boot/vmlinux-*-yocto-standard ] && \
	[ -f $DBG_ROOTFS_TMP/boot/.debug/vmlinux-*-yocto-standard ]; then \
		$EU_UNSTRIP -f \
		$DBG_ROOTFS_TMP/boot/vmlinux-*-yocto-standard \
		$DBG_ROOTFS_TMP/boot/.debug/vmlinux-*-yocto-standard \
		-o $DBG_ROOTFS_TMP/boot/vmlinux-unstripped || exit 1; \
	else \
		echo "ERROR: Unable to unstip vmlinux as required files are missing"; \
		exit 1; \
	fi;
	# Add in OS compatibility libs if target supports it
        install_dbg_rootfs
	cd $DBG_ROOTFS_TMP && \
	find ! -perm -u=r -exec chmod u+r {{}} \\; && \
	tar -cf $DBG_ROOTFS * && \
	cd $imagebasedir && \
	rm -rf $DBG_ROOTFS_TMP
	if [ -d $APP_DIR ]; then
    		echo "Archiving dbg symbols from: $APP_DIR"
    		cd $APP_DIR && find -name *.$DBG_SYM_EXT | xargs tar -rf $DBG_ROOTFS
	fi

        if [ -f $LINUX_IMAGES_DIR/kdump.bin ]; then
              echo "Archiving kdump support files"
              tar -rf $DBG_ROOTFS $LINUX_IMAGES_DIR/kdump.bin;
        fi

	$GZIP $DBG_ROOTFS
	ln -sf $DBG_ROOTFS.gz $IMAGE_DIR/$SMPOS_DEBUG_ROOTFS_IMAGE_FILE
	echo "The debug rootfs was enabled and the artifact is generated: $DBG_ROOTFS"
	echo "The debug rootfs image is generated: $IMAGE_DIR/$SMPOS_DEBUG_ROOTFS_IMAGE_FILE"
fi
############	strip-app-dir	###############
fi

if [[ $BUILD_ARM_VIRTUAL = 1 ]]
then
app_dir
strip_app_dir
rootfs-common
sysroot_archive
arm_virtual_rootfs
arm_virtual_debug
fi

    """.format(SWTARGET),
    )
    return [DefaultInfo(files = depset([out]), executable = out)]

sign_ssp_smp_arm_virtual_image = rule(
    implementation = _sign_ssp_smp_arm_virtual_image_impl,
    attrs = {
        "SWTARGET": attr.string(doc = "Variable to hold swtarget"),
    },
    executable = True,
)

def _linux_rootfs_impl(ctx):
    out = ctx.actions.declare_file("update_sysroot.sh")
    TARGET = ctx.attr.SWTARGET
    if TARGET.find("dev") != -1:
        T = TARGET.split("-", 2)
        SWTARGET = T[0]
    else:
        SWTARGET = TARGET

    ctx.actions.write(
        output = out,
        content = """
#!/bin/bash
source $WORKSPACE/global_variable_declaration.sh
FINESE_TARGET="fxos"

if [[ {0} = arm* || {0} = ssp* || {0} = smp* ]]
then
FINESE_TARGET={0}
fi

APP_DIR="$WORKSPACE/fxos/target/$FINESE_TARGET"
SYSROOT_DIR="$WORKSPACE/linux/{1}/root"
TARGET_DIR="$WORKSPACE/fxos/target/$FINESE_TARGET"
TARGET_INSTALL_DIR="$TARGET_DIR/asa"
TARGET_LIB_DIR="$TARGET_INSTALL_DIR/lib"
TARGET_INC_DIR="$TARGET_INSTALL_DIR/inc"
ROOTFS_DIR="$WORKSPACE/linux/rootfs/{1}-dir"
BOOTCLI_CISCO_CLI_BIN_EXCLUDE_SCRIPTS="download_server.py encrypt_passwd.sh"
BOOTCLI_CISCO_SITEPACKAGE_EXCLUDE_SCRIPTS="crypt.py"
OBJ_TARGET="obj-$SWTARGET"

boot_cli_files(){{
echo "boot_cli_files"
rm -rf $ROOTFS_DIR/opt/bootcli
install -m755 -d -v $ROOTFS_DIR/opt/bootcli
cp -vrf $WORKSPACE/fxos/management/boot-cli/* $ROOTFS_DIR/opt/bootcli/
chmod -R u+w $ROOTFS_DIR/opt/bootcli
chmod -R a+x $ROOTFS_DIR/opt/bootcli/cisco/bin
chmod -R a+x $ROOTFS_DIR/opt/bootcli/cisco/cli/bin
pushd $ROOTFS_DIR/opt/bootcli/cisco/cli/bin && rm -f $BOOTCLI_CISCO_CLI_BIN_EXCLUDE_SCRIPTS && popd
pushd $ROOTFS_DIR/opt/bootcli/cisco/site-packages/cli/common/packaging && rm -f $BOOTCLI_CISCO_SITEPACKAGE_EXCLUDE_SCRIPTS && popd
}}

ssp_cs_files(){{
echo "ssp_cs_files"
rm -rf $ROOTFS_DIR/opt/ssp-cs
install -m755 -v -d $ROOTFS_DIR/opt/ssp-cs
install -m755 -v $WORKSPACE/fxos/infrastructure/ssp-cs/$OBJ_TARGET/ssp_cs_utils $ROOTFS_DIR/opt/ssp-cs
install -m755 -v $WORKSPACE/fxos/infrastructure/ssp-cs/$OBJ_TARGET/image_extract $ROOTFS_DIR/opt/ssp-cs
install -m755 -v $WORKSPACE/fxos/infrastructure/ssp-cs/$OBJ_TARGET/security_unlock $ROOTFS_DIR/opt/ssp-cs
install -m755 -v $WORKSPACE/fxos/infrastructure/ssp-cs/getRunningImage.sh $ROOTFS_DIR/opt/ssp-cs
install -m755 $WORKSPACE/fxos/infrastructure/ssp-cs/sspUpgradeOs.sh $ROOTFS_DIR/opt/ssp-cs
install -m755 $WORKSPACE/fxos/infrastructure/ssp-cs/sspUpgradeLic.sh $ROOTFS_DIR/opt/ssp-cs
install -m755 $WORKSPACE/fxos/infrastructure/ssp-cs/getCachedImage.sh $ROOTFS_DIR/opt/ssp-cs
}}

ccs_files(){{
echo "ccs_files"
if [[ $FINESE_TARGET = ssp ]]
then
rm -rf $ROOTFS_DIR/opt/ccs
install -m755 -d $ROOTFS_DIR/opt/ccs
mkdir -p $ROOTFS_DIR/usr/bin
install -m755 -v $WORKSPACE/fxos/infrastructure/ccs/chw_lib/$OBJ_TARGET/libchw.so $ROOTFS_DIR/opt/ccs
install -m755 -v $WORKSPACE/fxos/infrastructure/ccs/ccm_lib/$OBJ_TARGET/libccm.so $ROOTFS_DIR/opt/ccs
install -m755 -v $WORKSPACE/fxos/infrastructure/ccs/ccs_lib/$OBJ_TARGET/libccs.so $ROOTFS_DIR/opt/ccs
install -m755 -v $WORKSPACE/fxos/infrastructure/ccs/chm/$OBJ_TARGET/chm $ROOTFS_DIR/usr/bin
fi
}}

csp_files(){{
echo "csp_files"
rm -rf $ROOTFS_DIR/opt/csp
install -m755 -d -v $ROOTFS_DIR/opt/csp
install -m755 -v $WORKSPACE/fxos/infrastructure/csp/csp-sign/$OBJ_TARGET/ssp_csp_decryption $ROOTFS_DIR/opt/csp/
install -m755 -v $WORKSPACE/fxos/infrastructure/csp/csp-sign/$OBJ_TARGET/ssp_verify_signature_directory $ROOTFS_DIR/opt/csp/
install -m755 -v $WORKSPACE/fxos/infrastructure/csp/csp-sign/$OBJ_TARGET/ssp_verify_signature_generic_file $ROOTFS_DIR/opt/csp/
}}

ssp_sma_files(){{
echo "ssp_sma_files"
if [ ! -d $ROOTFS_DIR/etc/ ] ; then install -m755 -d -v $ROOTFS_DIR/etc/ ; fi
install -m755 $WORKSPACE/fxos/management/cli/common/scripts/etc/cisco.env $ROOTFS_DIR/etc/
}}

update_rootfs(){{
echo "update_rootfs"
if [ -d $APP_DIR/opt ]; then \
	install -m755 -d $ROOTFS_DIR/opt; \
	cp -vfr $APP_DIR/opt/* $ROOTFS_DIR/opt/; \
fi

if [ -d $APP_DIR/etc ]; then \
	install -m755 -d $ROOTFS_DIR/etc; \
	cp -vfr $APP_DIR/etc/* $ROOTFS_DIR/etc/; \
fi

if [ -d $APP_DIR/usr/lib64 ]; then \
	cp -vfr $APP_DIR/usr/lib64/* $ROOTFS_DIR/usr/lib64/; \
fi

if [ -d $APP_DIR/usr/bin ]; then \
	install -m755 -d -v $ROOTFS_DIR/usr/bin; \
	cp -vfr $APP_DIR/usr/bin/* $ROOTFS_DIR/usr/bin/; \
fi

if [ -d $TARGET_LIB_DIR ]; then \
	install -m755 -d -v $ROOTFS_DIR/usr/lib64; \
	cp -vfr $TARGET_LIB_DIR/* $ROOTFS_DIR/usr/lib64/; \
fi

rm -f $ROOTFS_DIR/etc/init.d/tpk/wpk_sim.sh
rm -f $ROOTFS_DIR/etc/init.d/wa/wpk_sim.sh

if [[ $CONFIG == wpk* && $KEYSIGNTYPE == DEV ]]; then
    install -m755 -d $ROOTFS_DIR/etc/init.d/tpk
    cp -f $WORKSPACE/fxos/wpk_sim.sh $ROOTFS_DIR/etc/init.d/tpk
    install -m755 -d $ROOTFS_DIR/etc/init.d/wa
    cp -f $WORKSPACE/fxos/wpk_sim.sh $ROOTFS_DIR/etc/init.d/wa
    echo "Target CSF6100 with DEV signed, copied wpk_sim.sh to /etc/init.d dirs"
    echo "KEYSIGNTYPE: $KEYSIGNTYPE, RELEASE_BUILD: $RELEASE_BUILD"
fi

if [[ $CONFIG != wpk* || $KEYSIGNTYPE == REL ]]; then
    rm -f $ROOTFS_DIR/etc/init.d/tpk/wpk_sim.sh
    rm -f $ROOTFS_DIR/etc/init.d/wa/wpk_sim.sh
fi

if [[ $CONFIG = wa* && $KEYSIGNTYPE == DEV ]]
then
	install -m755 -d -v $ROOTFS_DIR/etc/init.d/wm; \
	cp -vf $WORKSPACE/fxos/wa_sim.sh $ROOTFS_DIR/etc/init.d/wm; \
	install -m755 -d -v $ROOTFS_DIR/etc/init.d/wa; \
	cp -vf $WORKSPACE/fxos/wpk_sim.sh $ROOTFS_DIR/etc/init.d/wa; \
else
	rm -vf $ROOTFS_DIR/etc/init.d/wm/wa_sim.sh
fi

if [[ $CONFIG = tpk* && $KEYSIGNTYPE == DEV ]] 
then
	install -m755 -v -d $ROOTFS_DIR/etc/init.d/wa; \
	cp -vf $WORKSPACE/fxos/tpk_sim.sh $ROOTFS_DIR/etc/init.d/wa; \
	install -m755 -v -d $ROOTFS_DIR/etc/init.d/tpk; \
	cp -vf $WORKSPACE/fxos/wpk_sim.sh $ROOTFS_DIR/etc/init.d/tpk; \
else
	rm -vf $ROOTFS_DIR/etc/init.d/wa/tpk_sim.sh; \
fi

}}

update_sysroot(){{
echo "update_sysroot"
if [ -d $APP_DIR/usr/lib64 ]; then \
	install -m755 -d $SYSROOT_DIR/usr/lib64; \
	cp -vfr $APP_DIR/usr/lib64/* $SYSROOT_DIR/usr/lib64/;\
fi

if [ -d $TARGET_LIB_DIR ]; then \
	install -m755 -d $SYSROOT_DIR/usr/lib64; \
	cp -vfr $TARGET_LIB_DIR/* $SYSROOT_DIR/usr/lib64/; \
fi

if [ -d $TARGET_INC_DIR ]; then \
	install -m755 -d $SYSROOT_DIR/usr/include; \
	cp -vfr $TARGET_INC_DIR/* $SYSROOT_DIR/usr/include/; \
fi
}}
if [[ {0} = smp* ]]; then
ccs_files
else
boot_cli_files
ssp_cs_files
ccs_files
csp_files
ssp_sma_files
update_rootfs
update_sysroot
fi
    """.format(SWTARGET, TARGET),
    )
    return [DefaultInfo(files = depset([out]), executable = out)]

linux_rootfs = rule(
    implementation = _linux_rootfs_impl,
    attrs = {
        "SWTARGET": attr.string(doc = "Variable to hold swtarget"),
    },
    executable = True,
)