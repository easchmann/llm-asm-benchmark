# void popcount(long n, const unsigned long *a, long *counts)
#
# For every 64-bit element a[i], stores the number of set bits in counts[i].
#
# Strategy:
#  - Runtime-detect AVX2 (CPUID leaf 1 / leaf 7 + XGETBV). If available, process
#    16 elements at a time with four YMM registers using a vectorized SWAR
#    (parallel bit count) trick:
#        x  = x - ((x >> 1) & 0x5555...)
#        x  = (x & 0x3333...) + ((x >> 2) & 0x3333...)
#        x  = (x + (x >> 4)) & 0x0f0f...
#    After this, each byte of a 64-bit lane holds the bit count of the
#    corresponding input byte; VPSADBW (byte-diff vs. zero) sums the 8 bytes
#    of each 64-bit lane into the final popcount.
#  - Remainder and non-AVX2 machines use the same 64-bit SWAR algorithm in
#    scalar code (no POPCNT instruction, no calls).
#
    .text
    .globl popcount
    .type popcount, @function

popcount:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov %rdi, %r12                 # r12 = n
    mov %rsi, %r13                 # r13 = a
    mov %rdx, %r14                 # r14 = counts

    # SWAR masks for the scalar path
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10
    movabs $0x0101010101010101, %r11

    # ---- detect AVX2 ----
    # OSXSAVE (bit 27) and AVX (bit 28) in ECX of leaf 1
    mov $1, %eax
    cpuid
    and $0x18000000, %ecx
    cmp $0x18000000, %ecx
    jne .Lscalar_setup
    # CPU must report leaf 7 exists
    cmp $7, %eax
    jb .Lscalar_setup
    # OS must save/restore XMM and YMM state (XCR0 bits 1 and 2)
    xor %ecx, %ecx
    xgetbv
    and $0x6, %eax
    cmp $0x6, %eax
    jne .Lscalar_setup
    # AVX2 (bit 5 of EBX in leaf 7)
    mov $7, %eax
    xor %ecx, %ecx
    cpuid
    test $0x20, %ebx
    jz .Lscalar_setup

    # ---- AVX2 main loop: 16 elements (4 ymm) per iteration ----
    vmovdqa .LC_M55(%rip), %ymm4
    vmovdqa .LC_M33(%rip), %ymm5
    vmovdqa .LC_M0F(%rip), %ymm6
    vpxor %ymm7, %ymm7, %ymm7      # zero for VPSADBW

    mov %r12, %rbx
    and $15, %r12                  # r12 = n % 16 (remainder for scalar tail)
    shr $4, %rbx                   # rbx = number of 16-element groups
    test %rbx, %rbx
    jz .Lvzeroupper

.Lloop:
    vmovdqu (%r13), %ymm0
    vpsrlq $1, %ymm0, %ymm8
    vpand %ymm4, %ymm8, %ymm8
    vpsubq %ymm8, %ymm0, %ymm0
    vpsrlq $2, %ymm0, %ymm8
    vpand %ymm5, %ymm8, %ymm8
    vpand %ymm5, %ymm0, %ymm0
    vpaddq %ymm8, %ymm0, %ymm0
    vpsrlq $4, %ymm0, %ymm8
    vpaddq %ymm8, %ymm0, %ymm0
    vpand %ymm6, %ymm0, %ymm0
    vpsadbw %ymm7, %ymm0, %ymm0    # per-64-bit-lane popcount
    vmovdqu %ymm0, (%r14)

    vmovdqu 32(%r13), %ymm1
    vpsrlq $1, %ymm1, %ymm8
    vpand %ymm4, %ymm8, %ymm8
    vpsubq %ymm8, %ymm1, %ymm1
    vpsrlq $2, %ymm1, %ymm8
    vpand %ymm5, %ymm8, %ymm8
    vpand %ymm5, %ymm1, %ymm1
    vpaddq %ymm8, %ymm1, %ymm1
    vpsrlq $4, %ymm1, %ymm8
    vpaddq %ymm8, %ymm1, %ymm1
    vpand %ymm6, %ymm1, %ymm1
    vpsadbw %ymm7, %ymm1, %ymm1
    vmovdqu %ymm1, 32(%r14)

    vmovdqu 64(%r13), %ymm2
    vpsrlq $1, %ymm2, %ymm8
    vpand %ymm4, %ymm8, %ymm8
    vpsubq %ymm8, %ymm2, %ymm2
    vpsrlq $2, %ymm2, %ymm8
    vpand %ymm5, %ymm8, %ymm8
    vpand %ymm5, %ymm2, %ymm2
    vpaddq %ymm8, %ymm2, %ymm2
    vpsrlq $4, %ymm2, %ymm8
    vpaddq %ymm8, %ymm2, %ymm2
    vpand %ymm6, %ymm2, %ymm2
    vpsadbw %ymm7, %ymm2, %ymm2
    vmovdqu %ymm2, 64(%r14)

    vmovdqu 96(%r13), %ymm3
    vpsrlq $1, %ymm3, %ymm8
    vpand %ymm4, %ymm8, %ymm8
    vpsubq %ymm8, %ymm3, %ymm3
    vpsrlq $2, %ymm3, %ymm8
    vpand %ymm5, %ymm8, %ymm8
    vpand %ymm5, %ymm3, %ymm3
    vpaddq %ymm8, %ymm3, %ymm3
    vpsrlq $4, %ymm3, %ymm8
    vpaddq %ymm8, %ymm3, %ymm3
    vpand %ymm6, %ymm3, %ymm3
    vpsadbw %ymm7, %ymm3, %ymm3
    vmovdqu %ymm3, 96(%r14)

    add $128, %r13                 # 16 elements * 8 bytes
    add $128, %r14
    dec %rbx
    jnz .Lloop

.Lvzeroupper:
    vzeroupper

    # ---- scalar loop: handles remainder and non-AVX2 machines ----
.Lscalar_setup:
    mov %r12, %rdi                 # rdi = remaining element count
    test %rdi, %rdi
    jz .Lepilogue
.Lsc_loop:
    mov (%r13), %rax
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx                  # (x >> 1) & 0x5555...
    sub %rcx, %rax                 # x - that
    mov %rax, %rcx
    and %r9, %rcx                  # low pairs
    shr $2, %rax
    and %r9, %rax                  # high pairs
    add %rcx, %rax                 # nibble-pair counts
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax                 # byte counts (each 0..8)
    imul %r11, %rax                # multiply by 0x0101...01 to sum bytes
    shr $56, %rax                  # top byte = total popcount (0..64)
    mov %rax, (%r14)
    add $8, %r13
    add $8, %r14
    dec %rdi
    jnz .Lsc_loop

.Lepilogue:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size popcount, .-popcount

    .section .rodata
    .align 32
.LC_M55:
    .quad 0x5555555555555555, 0x5555555555555555
    .quad 0x5555555555555555, 0x5555555555555555
    .align 32
.LC_M33:
    .quad 0x3333333333333333, 0x3333333333333333
    .quad 0x3333333333333333, 0x3333333333333333
    .align 32
.LC_M0F:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .section .note.GNU-stack,"",@progbits
