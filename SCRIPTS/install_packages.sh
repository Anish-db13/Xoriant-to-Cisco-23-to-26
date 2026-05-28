#!/bin/sh

for pkg in gcc gcc-c++ zlib-devel zlib-static openssl-devel libcurl-devel bison git diffstat texinfo qemu-img zlib expat-devel openldap-devel libxml2 libxml2-devel  glibc.i686 glibc-devel.i686 libgcc.i686 zlib.i686 zlib-devel.i686 libstdc++.i686 tcl tcl-devel glibc-static screen chrpath help2man SDL-devel texi2html mtools genisoimage perl-Env subversion libXext.i686 libXtst.i686 byacc flex flex-devel.x86_64 pam-devel subversion glibc-devel.i686 libXext.i686 libXtst.i686 zlib.i686 byacc flex python2 rpcgen pygtk2 ncurses-libs.i686 libnsl.i686 curl-devel zlib-devel openssl-devel compat-openssl10.x86_64 glibc-devel.x86_64 subversion texi2html netpbm-progs texlive.x86_64 texlive-dvips.x86_64 texlive-latex.x86_64 texlive-texmf.noarch texlive-texmf-dvips.noarch texlive-texmf-errata.noarch texlive-texmf-errata-dvips.noarch texlive-texmf-errata-fonts.noarch texlive-texmf-errata-latex.noarch texlive-texmf-fonts.noarch texlive-texmf-latex.noarch texlive-utils.x86_64 zlib.i686 tftp-server cscope zlib-static flex g++ automake autoconf make groupinstall 'Development Tools' glibc-devel.i686 glibc-devel java7 genisoimage perl-Env python3 subversion libXext.i686 libXtst.i686 telnet ncurses-compat-libs; do
	    sudo yum -y install $pkg
done

exit 0
