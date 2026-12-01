CROSS ?= aarch64-linux-gnu-
BOARD ?= virt
BUILD := build/$(BOARD)
BOARD_DIR := kernel/board/$(BOARD)

KERNEL := $(BUILD)/sparkos.elf
IMAGE := $(BUILD)/sparkos.bin

SRCS := kernel/arch/arm64/boot.S \
        kernel/spark/spark.S \
        kernel/spark/judge.S \
        kernel/spark/whole.S \
        kernel/spark/sensor.S \
        kernel/spark/unified.S
OBJS := $(patsubst kernel/%.S,$(BUILD)/%.o,$(SRCS))

ifeq ($(BOARD),rpi3)
QEMU := qemu-system-aarch64 -M raspi3b -m 1024
FW_IMAGE := $(BUILD)/kernel8.img
else
QEMU := qemu-system-aarch64 -M virt -cpu cortex-a57 -m 256
endif

all: $(KERNEL) $(IMAGE) $(FW_IMAGE)

$(BUILD)/%.o: kernel/%.S $(BOARD_DIR)/board.inc
	@mkdir -p $(dir $@)
	$(CROSS)as -I $(BOARD_DIR) -o $@ $<

$(KERNEL): $(OBJS) $(BOARD_DIR)/linker.ld
	$(CROSS)ld -T $(BOARD_DIR)/linker.ld -o $@ $(OBJS)

$(IMAGE): $(KERNEL)
	$(CROSS)objcopy -O binary $< $@

$(BUILD)/kernel8.img: $(KERNEL)
	$(CROSS)objcopy -O binary $< $@

run: all
	timeout 8 $(QEMU) -nographic -nic none -kernel $(KERNEL) || true

test:
	bash tests/run_qemu.sh

sdcard:
	bash tools/prepare_sdcard.sh

clean:
	rm -rf build
.PHONY: all run test sdcard clean
