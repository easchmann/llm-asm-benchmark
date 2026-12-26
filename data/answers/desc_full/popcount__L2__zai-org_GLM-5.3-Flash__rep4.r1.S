# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: n = %rdi, a = %rsi, counts = %rdx
#
# Vector path (AVX2): 4 qwords per iteration.
#  - Per-byte popcount computed with two nibble lookups (vpshufb LUT),
#  - per-64-bit-lane sums built with vpsadbw against a zero vector.
# Scalar path: classic SWAR popcount (plain x86-64 integer ops).

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    # --- load constant vectors used by the vector loop ---
    vmovdqu m0f(%rip), %ymm4          # per-byte mask 0x0F (in both 128-bit lanes)
    vmovdqu lut(%rip), %ymm5          # nibble popcount table (duplicated per lane)

.Lvec:
    cmpq $4, %rdi                     # while (n >= 4)
    jl .Lscalar

    vmovdqu (%rsi), %ymm0             # load a[i..i+3]

    # split into low and high nibbles per byte
    # (no vpsrlb exists; shift the whole data by 4 bits with vpsrlq,
    #  then mask with 0x0F -- bits leaking in from the next byte are masked off)
    vpand  %ymm4, %ymm0, %ymm1        # low nibbles
    vpsrlq $4, %ymm0, %ymm2           # data shifted right by 4
    vpand  %ymm4, %ymm2, %ymm2        # high nibbles

    vpxor  %ymm3, %ymm3, %ymm3        # zero vector

    vpshufb %ymm1, %ymm5, %ymm1       # popcount of low nibble per byte
    vpshufb %ymm2, %ymm5, %ymm2       # popcount of high nibble per byte
    vpaddb %ymm2, %ymm1, %ymm1        # per-byte popcount (<= 8)

    vpsadbw %ymm3, %ymm1, %ymm0       # horizontal byte sums -> one count per qword
    vmovdqu %ymm0, (%rdx)             # store counts[i..i+3]

    addq $32, %rsi
    addq $32, %rdx
    subq $4, %rdi
    jmp .Lvec

.Lscalar:
    testq %rdi, %rdi                  # remaining 0..3 elements
    je .Ldone

    # SWAR popcount of one 64-bit value
    movq (%rsi), %rax

    movabsq $0x5555555555555555, %r9
    movq   %rax, %r8
    shrq   $1, %r8
    andq   %r9, %r8
    subq   %r8, %rax                  # pairwise bit counts

    movabsq $0x3333333333333333, %r9
    movq   %rax, %r8
    shrq   $2, %r8
    andq   %r9, %r8
    andq   %r9, %rax
    addq   %r8, %rax                  # nibble counts

    movabsq $0x0F0F0F0F0F0F0F0F, %r9
    movq   %rax, %r8
    shrq   $4, %r8
    addq   %r8, %rax
    andq   %r9, %rax                  # byte counts

    movq   %rax, %r8
    shrq   $8, %r8
    addq   %r8, %rax
    movq   %rax, %r8
    shrq   $16, %r8
    addq   %r8, %rax
    movq   %rax, %r8
    shrq   $32, %r8
    addq   %r8, %rax                  # total count in low byte
    andl   $0x7F, %eax

    movq   %rax, (%rdx)

    addq $8, %rsi
    addq $8, %rdx
    subq $1, %rdi
    jmp .Lscalar

.Ldone:
    ret
    .size popcount, . - popcount

    .section .rodata
    .align 32
lut:
    .byte 0,1,1,2,1,2,2,3            # popcount of nibbles 0..15
    .byte 1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3            # duplicate for high 128-bit lane
    .byte 1,2,2,3,2,3,3,4
m0f:
    .long 0x0F0F0F0F,0x0F0F0F0F,0x0F0F0F0F,0x0F0F0F0F
    .long 0x0F0F0F0F,0x0F0F0F0F,0x0F0F0F0F,0x0F0F0F0F
