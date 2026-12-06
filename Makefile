# max number of supported w1 bus masters
CONFIG_W1_MAST_MAX ?= 5

# target kernel release; DKMS passes it as KVER=$kernelver (see dkms.conf)
KVER ?= $(shell uname -r)
KVER := ${KVER}

KERN_BLD_DIR := $(if ${KERNEL_SRC},${KERNEL_SRC},/lib/modules/${KVER}/build)
KERN_SRC_DIR := $(if ${KERNEL_SRC},${KERNEL_SRC},/lib/modules/${KVER}/source)

# w1 headers of the target kernel: <linux/w1.h> if provided by the kernel,
# otherwise the w1 driver's internal headers (older kernels), whose directory
# is then added to the include path
W1_HDR := $(firstword $(wildcard \
	${KERN_SRC_DIR}/include/linux/w1.h \
	${KERN_SRC_DIR}/drivers/w1/w1_int.h \
	${KERN_BLD_DIR}/include/linux/w1.h \
	${KERN_BLD_DIR}/drivers/w1/w1_int.h))
W1_H := $(dir ${W1_HDR})w1.h
W1_INC_DIR := $(if $(filter %/w1_int.h,${W1_HDR}),$(patsubst %/,%,$(dir ${W1_HDR})))

.PHONY: all clean distclean gen-mast w1-headers install uninstall tags

obj-m = w1-gpio-cl.o
ccflags-y = -DCONFIG_W1_MAST_MAX=${CONFIG_W1_MAST_MAX}
ifneq (${W1_INC_DIR},)
ccflags-y += -I${W1_INC_DIR}
endif

all: gen-mast
	$(MAKE) -C ${KERN_BLD_DIR} M=$(PWD) W1_INC_DIR=${W1_INC_DIR} modules

clean:
	-$(MAKE) -C ${KERN_BLD_DIR} M=$(PWD) clean
	rm -f gen-mast.h

# w1 is a headers symlink left by older versions of this Makefile
distclean: clean
	rm -f w1 kernel-source kernel-build tags

gen-mast: w1-headers
	@if [ ${CONFIG_W1_MAST_MAX} -lt 1 -o ${CONFIG_W1_MAST_MAX} -gt 100 ]; then \
	  echo "ERROR: Invalid CONFIG_W1_MAST_MAX"; \
	  exit 1; \
	fi
	@for i in `seq 1 ${CONFIG_W1_MAST_MAX}`; \
	do \
	  case $$i in \
	  1) \
	    echo "/*" >$@.h; \
	    echo " * This file was auto-generated." >>$@.h; \
	    echo " * Don't edit it or changes will be lost." >>$@.h; \
	    echo " */" >>$@.h; \
	    if [ -n "${W1_INC_DIR}" ]; then \
	      echo "#include \"w1_int.h\"" >>$@.h; \
	    else \
	      echo "#include <linux/w1.h>" >>$@.h; \
	    fi; \
	    echo >>$@.h; \
	    if grep -q bitbang_pullup ${W1_H}; then \
	      echo "NOTE: bitbang_pullup() supported as a pullup callback"; \
	      echo "#ifndef CONFIG_W1_BITBANG_PULLUP" >>$@.h; \
	      echo "# define CONFIG_W1_BITBANG_PULLUP 1" >>$@.h; \
	      echo "#endif" >>$@.h; \
	      echo >>$@.h; \
	    fi; \
	    pf="st";; \
	  21|31|41|51|61|71|81|91) \
	    pf="st";; \
	  2|22|32|42|52|62|72|82|92) \
	    pf="nd";; \
	  3|23|33|43|53|63|73|83|93) \
	    pf="rd";; \
	  *) \
	    pf="th";; \
	  esac; \
	  echo "static char *m$$i=NULL;" >>$@.h; \
	  echo "module_param(m$$i, charp, 0444);" >>$@.h; \
	  echo "MODULE_PARM_DESC(m$$i, \"$$i$$pf w1 bus master specification\");" >>$@.h; \
	  echo >>$@.h; \
	done; \
	echo "static const char *get_mast_arg(int i)" >>$@.h; \
	echo "{" >>$@.h; \
	echo "	switch (i+1)" >>$@.h; \
	echo "	{" >>$@.h; \
	for i in `seq 1 ${CONFIG_W1_MAST_MAX}`; \
	do \
	  echo "	case $$i: return m$$i;" >>$@.h; \
	done; \
	echo "	}" >>$@.h; \
	echo "	return NULL;" >>$@.h; \
	echo "}" >>$@.h; \
	echo "NOTE: $@.h was generated";

w1-headers:
	@if [ -z "${W1_HDR}" ]; then \
	  echo "ERROR: w1 headers not found in ${KERN_SRC_DIR} nor ${KERN_BLD_DIR}"; \
	  exit 1; \
	fi; \
	echo "NOTE: w1 headers: ${W1_HDR}"

install:
	install -m644 $(obj-m:.o=.ko) /lib/modules/${KVER}/kernel/drivers/w1/masters
	depmod ${KVER}

uninstall:
	rm -f /lib/modules/${KVER}/kernel/drivers/w1/masters/$(obj-m:.o=.ko)
	depmod ${KVER}

tags:
	@if [ ! -L kernel-source ]; then \
	  ln -s ${KERN_SRC_DIR} kernel-source; \
	fi; \
	if [ ! -L kernel-build -a "${KERNEL_SRC}x" = "x" ]; then \
	  ln -s ${KERN_BLD_DIR} kernel-build; \
	fi; \
	echo "Generating tags..."; \
	ctags -R --c-kinds=+px --c++-kinds=+px .;
