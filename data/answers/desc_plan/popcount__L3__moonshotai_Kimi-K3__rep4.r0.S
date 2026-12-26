# popcount.S
#
# void popcount(long n, const unsigned long *a, long *counts)
#
# For each a[i], store the number of set bits (0..64) into counts[i].
#
# System V AMD64: rdi = n, rsi = a, rdx = counts.
# Strategy: AVX2 nibble-LUT (VPSHUFB + VPADDB + VPSADBW) over 4 qwords per
# iteration, plus a scalar SWAR tail for the remaining 0..3 elements.
# No calls, no frame, no callee-saved registers touched.

    .text
    .p2align 4
    .globl  popcount
    .type   popcount, @function
popcount:
    # ymm0 = 0x0F in every byte (nibble mask)
    movl    $0x0f, %eax
    vmovd   %eax, %xmm0
    vpbroadcastb %xmm0, %ymm0

    # ymm1 = popcount LUT for nibbles 0..15, same 16 bytes in both lanes
    # (VPSHUFB looks up per 128-bit lane)
    vbroadcasti128 .Llut(%rip), %ymm1

    # ymm2 = 0 (VPSADBW reference operand)
    vpxor   %xmm2, %xmm2, %xmm2

    # r8 = number of elements handled by the vector loop: n rounded down
    # to a multiple of 4 (0 when n < 4, e.g. the n == 1..3 cases)
    movq    %rdi, %r8
    andq    $-4, %r8

    xorl    %ecx, %ecx              # i = 0
    cmpq    %r8, %rcx
    jae     .Ltail                  # nothing to vectorize

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm3    # x = a[i .. i+3]  (32 bytes, unaligned ok)

    vpand   %ymm0, %ymm3, %ymm4     # low  nibble of every byte
    vpsrlw  $4, %ymm3, %ymm5
    vpand   %ymm0, %ymm5, %ymm5     # high nibble of every byte

    vpshufb %ymm4, %ymm1, %ymm4     # popcount(low nibbles)
    vpshufb %ymm5, %ymm1, %ymm5     # popcount(high nibbles)

    vpaddb  %ymm5, %ymm4, %ymm4     # per-byte popcounts (max 8, no overflow)
    vpsadbw %ymm2, %ymm4, %ymm4     # per-qword popcounts (0..64, rest zeroed)

    vmovdqu %ymm4, (%rdx,%rcx,8)    # counts[i .. i+3]

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec_loop

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone                  # n was a multiple of 4

# Scalar SWAR tail, 0..3 iterations.  (If POPCNT were allowed, this whole
# loop body would reduce to: popcntq (%rsi,%rcx,8), %rax; movq %rax,(%rdx,%rcx,8).)
.Ltail_loop:
    movq    (%rsi,%rcx,8), %rax     # x = a[i]

    movabsq $0x5555555555555555, %r10
    movq    %rax, %r9
    shrq    $1, %r9
    andq    %r10, %r9
    subq    %r9, %rax               # x -= (x >> 1) & 0x5555...

    movabsq $0x3333333333333333, %r10
    movq    %rax, %r9
    shrq    $2, %r9
    andq    %r10, %rax
    andq    %r10, %r9
    addq    %r9, %rax               # x = (x & m) + ((x >> 2) & m)

    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    andq    %r10, %rax              # x = (x + (x >> 4)) & 0x0F0F...

    movabsq $0x0101010101010101, %r10
    imulq   %r10, %rax              # byte sums gather in the top byte
    shrq    $56, %rax               # count = x >> 56

    movq    %rax, (%rdx,%rcx,8)     # counts[i] = count

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .balign 16
.Llut:                              # popcount of each nibble value 0..15
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
