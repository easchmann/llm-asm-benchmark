# void popcount(long n, const unsigned long *a, long *counts)
#
# Computes the number of set bits of each 64-bit element of a and
# stores the result in the corresponding element of counts.
#
# Strategy:
#   Main loop: process 4 elements (32 bytes) per iteration using AVX2.
#   Each 64-bit value is split into its two 32-bit halves (which is how
#   the data naturally appears in dword lanes of the ymm register), and
#   the classic SWAR bit-count is applied per 32-bit lane with vpsrld /
#   vpand / vpsubd / vpaddd / vpmulld. The two per-half counts are then
#   combined (vpsrlq + vpaddd) into the per-64-bit popcount, and the
#   odd dword lanes are masked to zero so each stored qword equals the
#   count.
#   Tail loop (remaining n % 4 elements): scalar SWAR bit count using
#   the same v &= v - 1 trick as the reference code.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        # rdi = n, rsi = a, rdx = counts
        movq    %rdi, %rcx               # rcx = remaining elements

        vmovdqu LC0(%rip), %ymm4         # per-dword 0x55555555
        vmovdqu LC1(%rip), %ymm5         # per-dword 0x33333333
        vmovdqu LC2(%rip), %ymm6         # per-dword 0x0f0f0f0f
        vmovdqu LC3(%rip), %ymm7         # per-dword 0x01010101
        vmovdqu LC4(%rip), %ymm8         # keep even dwords, zero odd dwords

        cmpq    $4, %rcx
        jb      .Ltail

.Lloop:
        vmovdqu (%rsi), %ymm0            # 4 x uint64

        # x = x - ((x >> 1) & 0x55555555)     (per 32-bit lane)
        vpsrld  $1, %ymm0, %ymm1
        vpand   %ymm4, %ymm1, %ymm1
        vpsubd  %ymm1, %ymm0, %ymm0

        # x = (x & 0x33333333) + ((x >> 2) & 0x33333333)
        vpsrld  $2, %ymm0, %ymm1
        vpand   %ymm5, %ymm0, %ymm2
        vpand   %ymm5, %ymm1, %ymm1
        vpaddd  %ymm2, %ymm1, %ymm0

        # x = (x + (x >> 4)) & 0x0f0f0f0f
        vpsrld  $4, %ymm0, %ymm1
        vpaddd  %ymm1, %ymm0, %ymm0
        vpand   %ymm6, %ymm0, %ymm0

        # x = (x * 0x01010101) >> 24
        vpmulld %ymm7, %ymm0, %ymm0
        vpsrld  $24, %ymm0, %ymm0

        # Combine the two per-dword popcounts of each 64-bit value:
        # qword0 currently holds [pc(lo), pc(hi)].  Shift each qword
        # right by 32 so the high-half count lands in the low dword,
        # then add: low dword = pc(lo) + pc(hi) = total popcount.
        vpsrlq  $32, %ymm0, %ymm1
        vpaddd  %ymm1, %ymm0, %ymm0

        # Zero the odd dword lanes so each qword is exactly the 64-bit
        # popcount value stored as a long.
        vpand   %ymm8, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx)

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lloop

.Ltail:
        testq   %rcx, %rcx
        je      .Ldone
.Ltail_loop:
        movq    (%rsi), %r8              # v = a[i]
        xorl    %r9d, %r9d               # c = 0
        testq   %r8, %r8
        je      .Lstore
.Lbit:
        leaq    -1(%r8), %r10
        andq    %r10, %r8                # v &= v - 1; ZF = (v == 0)
        leaq    1(%r9), %r9              # c++ (lea preserves flags)
        jne     .Lbit
.Lstore:
        movq    %r9, (%rdx)              # counts[i] = c
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rcx
        jne     .Ltail_loop
.Ldone:
        ret
        .size   popcount, .-popcount

        .section .rodata
        .p2align 5
LC0:    .long 0x55555555,0x55555555,0x55555555,0x55555555
        .long 0x55555555,0x55555555,0x55555555,0x55555555
LC1:    .long 0x33333333,0x33333333,0x33333333,0x33333333
        .long 0x33333333,0x33333333,0x33333333,0x33333333
LC2:    .long 0x0f0f0f0f,0x0f0f0f0f,0x0f0f0f0f,0x0f0f0f0f
        .long 0x0f0f0f0f,0x0f0f0f0f,0x0f0f0f0f,0x0f0f0f0f
LC3:    .long 0x01010101,0x01010101,0x01010101,0x01010101
        .long 0x01010101,0x01010101,0x01010101,0x01010101
LC4:    # mask even dword lanes keep 0xffffffff, odd dword lanes zero.
        # This turns each qword [total, pc(hi)] into the plain 64-bit count.
        .long 0xffffffff,0,0xffffffff,0
        .long 0xffffffff,0,0xffffffff,0
