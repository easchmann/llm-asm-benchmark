.globl popcount
.type popcount, @function

# Constants in read-only data section
.section .rodata.cst32, "a", @progbits
.align 32
.Lmask_0F:
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F
    .byte 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F, 0x0F

.Llut_nibble:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.text
.align 16
popcount:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %rbx        # %rbx = n
    movq %rsi, %r12        # %r12 = a
    movq %rdx, %r13        # %r13 = counts

    # Load constants
    vmovdqa .Lmask_0F(%rip), %ymm14
    vmovdqa .Llut_nibble(%rip), %ymm15

    # Main vector loop: process 16 elements per iteration (4 YMM registers)
    movq %rbx, %r14
    shrq $4, %r14          # r14 = n / 16
    je .Ltail_scalar

.Lvec_loop:
    # Load 16 elements (4 YMM registers, 32 bytes each = 128 bytes = 16 x 8 bytes)
    vmovdqu (%r12), %ymm0
    vmovdqu 32(%r12), %ymm1
    vmovdqu 64(%r12), %ymm2
    vmovdqu 96(%r12), %ymm3

    # --- Popcount for ymm0 -> ymm0 (result: 4 x u64 in 64-bit lanes) ---
    vmovdqa %ymm0, %ymm4
    vpsrlq $4, %ymm4, %ymm4
    vpand %ymm14, %ymm0, %ymm0
    vpand %ymm14, %ymm4, %ymm4
    vpshufb %ymm15, %ymm0, %ymm0
    vpshufb %ymm15, %ymm4, %ymm4
    vpaddb %ymm4, %ymm0, %ymm0
    vpxor %ymm4, %ymm4, %ymm4
    vpsadbw %ymm4, %ymm0, %ymm0

    # --- Popcount for ymm1 -> ymm1 ---
    vmovdqa %ymm1, %ymm4
    vpsrlq $4, %ymm4, %ymm4
    vpand %ymm14, %ymm1, %ymm1
    vpand %ymm14, %ymm4, %ymm4
    vpshufb %ymm15, %ymm1, %ymm1
    vpshufb %ymm15, %ymm4, %ymm4
    vpaddb %ymm4, %ymm1, %ymm1
    vpsadbw %ymm4, %ymm1, %ymm1

    # --- Popcount for ymm2 -> ymm2 ---
    vmovdqa %ymm2, %ymm4
    vpsrlq $4, %ymm4, %ymm4
    vpand %ymm14, %ymm2, %ymm2
    vpand %ymm14, %ymm4, %ymm4
    vpshufb %ymm15, %ymm2, %ymm2
    vpshufb %ymm15, %ymm4, %ymm4
    vpaddb %ymm4, %ymm2, %ymm2
    vpsadbw %ymm4, %ymm2, %ymm2

    # --- Popcount for ymm3 -> ymm3 ---
    vmovdqa %ymm3, %ymm4
    vpsrlq $4, %ymm4, %ymm4
    vpand %ymm14, %ymm3, %ymm3
    vpand %ymm14, %ymm4, %ymm4
    vpshufb %ymm15, %ymm3, %ymm3
    vpshufb %ymm15, %ymm4, %ymm4
    vpaddb %ymm4, %ymm3, %ymm3
    vpsadbw %ymm4, %ymm3, %ymm3

    # Store 16 counts (4 YMM registers) to memory
    vmovdqu %ymm0, (%r13)
    vmovdqu %ymm1, 32(%r13)
    vmovdqu %ymm2, 64(%r13)
    vmovdqu %ymm3, 96(%r13)

    addq $128, %r12        # a += 16 * 8
    addq $128, %r13        # counts += 16 * 8
    decq %r14
    jne .Lvec_loop

.Ltail_scalar:
    # Process remaining 0-15 elements
    movq %rbx, %r14
    andq $15, %r14         # r14 = n % 16
    je .Ldone

    movq %r12, %rsi        # rsi = a + offset
    movq %r13, %rdi        # rdi = counts + offset

.Lscalar_loop:
    movq (%rsi), %rax
    popcnt %rax, %rax
    movq %rax, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %r14
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size popcount, .-popcount
