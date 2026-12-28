LDFLAGS  = -lm
CFLAGS   = -std=c99 -Wall -Wextra -g -O2 -pedantic -fwrapv -DDBCC_VERSION="\"v1.2.5\""
CXXFLAGS = -std=c++17 -Wall -Wextra -g -O2 -pedantic
RUSTC   ?= rustc
RM      := rm

OUTDIR   := .build
OBJDIR   := $(OUTDIR)/obj
DOCDIR   := $(OUTDIR)/docs
FIXTURES := tests/fixtures
TEST_C_DIR := $(OUTDIR)/test_c
TEST_ROS_DIR := $(OUTDIR)/test_ros
TEST_RUST_DIR := $(OUTDIR)/test_rust
TEST_SDODPS_DIR := $(OUTDIR)/test_sdodps

SOURCES := $(wildcard *.c)
OBJECTS := $(SOURCES:%.c=$(OBJDIR)/%.o)
CFLAGS  += -MMD -MP
TARGET  := dbcc
DBCC_BIN := $(TARGET)
ifeq ($(TARGET),dbcc)
DBCC_BIN := $(OUTDIR)/dbcc
endif
DBCC := $(abspath $(DBCC_BIN))

MDS     := $(notdir $(wildcard *.md docs/*.md))
HTMLS   := $(MDS:%.md=$(DOCDIR)/%.html)
PDFS    := $(MDS:%.md=$(DOCDIR)/%.pdf)
MANS    := $(MDS:%.md=$(DOCDIR)/%.1)
vpath %.md docs

DBCS    := $(notdir $(wildcard $(FIXTURES)/*.dbc))
# The XML backend does not support extended multiplexing.
XMLS    := $(patsubst %.dbc,$(OUTDIR)/%.xml,$(filter-out mul_val.dbc,$(DBCS)))
XHTMLS  := $(XMLS:.xml=.xhtml)
CODECS  := $(DBCS:%.dbc=$(OUTDIR)/%.c)

.PHONY: doc all run clean test test_c test_c_codegen test_c_compile test_c_run test_ros test_rust test_sdodps
.DELETE_ON_ERROR:

all: $(TARGET)

$(OUTDIR) $(OBJDIR) $(DOCDIR) $(TEST_C_DIR) $(TEST_ROS_DIR) $(TEST_RUST_DIR) $(TEST_SDODPS_DIR):
	@mkdir -p $@

$(OBJDIR)/%.o: %.c makefile | $(OBJDIR)
	$(CC) $(CFLAGS) $(INCLUDES) $< -c -o $@

$(DOCDIR)/%.1: %.md makefile | $(DOCDIR)
	pandoc --standalone --to man -o $@ $<

$(DOCDIR)/%.html: %.md makefile | $(DOCDIR)
	pandoc -o $@ $<

$(DOCDIR)/%.pdf: %.md makefile | $(DOCDIR)
	pandoc -o $@ $<

$(OUTDIR)/libdbcc.a: $(OBJECTS)
	ar rcs $@ $^
	ranlib $@

libdbcc.a: $(OUTDIR)/libdbcc.a
	ln -sf $< $@

$(DBCC_BIN): $(OBJECTS)
	$(CC) $(CFLAGS) $^ $(LDFLAGS) -o $@

ifeq ($(TARGET),dbcc)
dbcc: $(DBCC_BIN)
	ln -sf $< $@
endif

$(OUTDIR)/%.c $(OUTDIR)/%.h: $(FIXTURES)/%.dbc $(DBCC_BIN) | $(OUTDIR)
	"$(DBCC)" $(DBCCFLAGS) -o $(OUTDIR) $<

$(OUTDIR)/%.xml: $(FIXTURES)/%.dbc $(DBCC_BIN) docs/dbcc.xsd | $(OUTDIR)
	"$(DBCC)" $(DBCCFLAGS) -x -o $(OUTDIR) $<
	xmllint --noout --schema docs/dbcc.xsd $@

$(OUTDIR)/%.csv: $(FIXTURES)/%.dbc $(DBCC_BIN) | $(OUTDIR)
	"$(DBCC)" $(DBCCFLAGS) -C -o $(OUTDIR) $<

$(OUTDIR)/%.json: $(FIXTURES)/%.dbc $(DBCC_BIN) | $(OUTDIR)
	"$(DBCC)" $(DBCCFLAGS) -j -o $(OUTDIR) $<

$(OUTDIR)/%.xhtml: $(OUTDIR)/%.xml docs/dbcc.xslt
	xsltproc --output $@ docs/dbcc.xslt $<

run: $(XMLS) $(CODECS) $(CODECS:.c=.h) $(XHTMLS)

$(TEST_C_DIR)/%.c $(TEST_C_DIR)/%.h: $(FIXTURES)/%.dbc $(DBCC_BIN) | $(TEST_C_DIR)
	"$(DBCC)" $(DBCCFLAGS) -f mMso -o $(TEST_C_DIR) $<

TEST_C_FILES := $(DBCS:%.dbc=$(TEST_C_DIR)/%.c)
TEST_C_OBJECTS := $(TEST_C_FILES:.c=.o)
TEST_C_FLAGS := -Wall -Wextra -std=c99 -O0 -pedantic -fwrapv
TEST_2C_SRCS := tests/test_2c_main.c \
                tests/test_2c_bitfield_edge.c \
                tests/test_2c_codec_matrix.c \
                tests/test_2c_double_signal.c \
                tests/test_2c_enum.c \
                tests/test_2c_ex1.c \
                tests/test_2c_ex2.c \
                tests/test_2c_float_signal.c \
                tests/test_2c_mul_val.c
TEST_2C_SINGLE_ENUM_SRCS := tests/test_2c_single_enum.c tests/test_2c_single_enum_main.c
TEST_2C_BIN := $(TEST_C_DIR)/test_2c
TEST_2C_SINGLE_ENUM_BIN := $(TEST_C_DIR)/test_2c_single_enum
TEST_C_SINGLE_ENUM_OBJ := $(TEST_C_DIR)/single_enum.o

$(TEST_C_DIR)/%.o: $(TEST_C_DIR)/%.c $(TEST_C_DIR)/%.h makefile
	$(CC) $(TEST_C_FLAGS) -c $< -o $@

test_c_codegen: $(TEST_C_FILES) $(TEST_C_FILES:.c=.h)
test_c_compile: $(TEST_C_OBJECTS)

$(TEST_2C_BIN): $(filter-out $(TEST_C_SINGLE_ENUM_OBJ),$(TEST_C_OBJECTS)) $(TEST_2C_SRCS) tests/test_2c_common.h
	$(CC) $(TEST_C_FLAGS) -I$(TEST_C_DIR) $(filter-out %.h,$^) $(LDFLAGS) -o $@

$(TEST_2C_SINGLE_ENUM_BIN): $(TEST_C_SINGLE_ENUM_OBJ) $(TEST_2C_SINGLE_ENUM_SRCS) tests/test_2c_common.h
	$(CC) $(TEST_C_FLAGS) -I$(TEST_C_DIR) $(filter-out %.h,$^) $(LDFLAGS) -o $@

test_c_run: $(TEST_2C_BIN) $(TEST_2C_SINGLE_ENUM_BIN)
	./$(TEST_2C_BIN)
	./$(TEST_2C_SINGLE_ENUM_BIN)

test_c: test_c_compile test_c_run

TEST_ROS_FIXTURES := bitfield_edge double_signal enum ex1 ex2 float_signal mul_val single_enum
TEST_ROS_FILES := $(TEST_ROS_FIXTURES:%=$(TEST_ROS_DIR)/%/package.xml)

$(TEST_ROS_DIR)/COLCON_IGNORE: | $(TEST_ROS_DIR)
	@touch $@

$(TEST_ROS_DIR)/bitfield_edge/package.xml: private ROSFLAGS := -W ECU_A
$(TEST_ROS_DIR)/enum/package.xml $(TEST_ROS_DIR)/single_enum/package.xml: private ROSFLAGS := -W Destination
$(TEST_ROS_DIR)/ex2/package.xml: private ROSFLAGS := -W WS200

$(TEST_ROS_FILES): $(TEST_ROS_DIR)/%/package.xml: $(FIXTURES)/%.dbc $(DBCC_BIN) | $(TEST_ROS_DIR)
	"$(DBCC)" $(DBCCFLAGS) -r $(ROSFLAGS) -o $(TEST_ROS_DIR) $<

test_ros: $(TEST_ROS_FILES) $(TEST_ROS_DIR)/COLCON_IGNORE

test_sdodps: $(DBCC_BIN) $(FIXTURES)/sdodps.dbc | $(TEST_SDODPS_DIR)
	"$(DBCC)" $(DBCCFLAGS) -d -o $(TEST_SDODPS_DIR) $(FIXTURES)/sdodps.dbc
	$(CXX) $(CXXFLAGS) -I$(TEST_SDODPS_DIR)/sdodps tests/test_sdodps.cpp $(TEST_SDODPS_DIR)/sdodps/sdodps_master.cpp $(TEST_SDODPS_DIR)/sdodps/sdodps_slave_tcu.cpp -o $(TEST_SDODPS_DIR)/test_sdodps_cpp
	./$(TEST_SDODPS_DIR)/test_sdodps_cpp
	"$(DBCC)" $(DBCCFLAGS) -R -o $(TEST_SDODPS_DIR) $(FIXTURES)/sdodps.dbc
	$(RUSTC) --edition=2021 --test -D warnings tests/test_sdodps.rs -o $(TEST_SDODPS_DIR)/test_sdodps_rust
	./$(TEST_SDODPS_DIR)/test_sdodps_rust
	sed '/BO_ 492 /,$$ s/flash_quiet m1 : 24|1@/flash_quiet m1 : 24|2@/' $(FIXTURES)/sdodps.dbc > $(TEST_SDODPS_DIR)/invalid.dbc
	@if "$(DBCC)" -d -o $(TEST_SDODPS_DIR) $(TEST_SDODPS_DIR)/invalid.dbc; then echo 'mismatched SDO pair was accepted'; exit 1; fi
	@if "$(DBCC)" -R -o $(TEST_SDODPS_DIR) $(TEST_SDODPS_DIR)/invalid.dbc; then echo 'mismatched SDO pair was accepted'; exit 1; fi

TEST_RUST_FIXTURES := $(addprefix $(FIXTURES)/,codec_matrix.dbc bitfield_edge.dbc mul_val.dbc)

test_rust: $(DBCC_BIN) $(TEST_RUST_FIXTURES) | $(TEST_RUST_DIR)
	"$(DBCC)" $(DBCCFLAGS) -R -o $(TEST_RUST_DIR) $(TEST_RUST_FIXTURES)
	$(RUSTC) --edition=2021 --test -D warnings tests/test_2rust.rs -o $(TEST_RUST_DIR)/test_2rust
	./$(TEST_RUST_DIR)/test_2rust

test: $(DBCC_BIN)
	@set -e; \
	t0=$$(date +%s%3N); \
	t1=$$(date +%s%3N); $(MAKE) --no-print-directory test_c_codegen; t2=$$(date +%s%3N); \
	printf '[time] codegen_c: %d ms\n' "$$((t2-t1))"; \
	t1=$$(date +%s%3N); $(MAKE) --no-print-directory test_ros; t2=$$(date +%s%3N); \
	printf '[time] codegen_ros: %d ms\n' "$$((t2-t1))"; \
	t1=$$(date +%s%3N); $(MAKE) --no-print-directory test_c_compile; t2=$$(date +%s%3N); \
	printf '[time] compile_generated_c: %d ms\n' "$$((t2-t1))"; \
	t1=$$(date +%s%3N); $(MAKE) --no-print-directory test_c_run; t2=$$(date +%s%3N); \
	printf '[time] run_generated_c: %d ms\n' "$$((t2-t1))"; \
	t1=$$(date +%s%3N); $(MAKE) --no-print-directory test_sdodps; t2=$$(date +%s%3N); \
	printf '[time] test_sdodps: %d ms\n' "$$((t2-t1))"; \
	t1=$$(date +%s%3N); $(MAKE) --no-print-directory test_rust; t2=$$(date +%s%3N); \
	printf '[time] test_rust: %d ms\n' "$$((t2-t1))"; \
	tf=$$(date +%s%3N); \
	printf '[time] total_test: %d ms\n' "$$((tf-t0))"

doc: $(HTMLS) $(MANS) $(PDFS)

-include $(OBJECTS:.o=.d)

clean:
	$(RM) -f $(TARGET) libdbcc.a
	$(RM) -rf $(OUTDIR)
