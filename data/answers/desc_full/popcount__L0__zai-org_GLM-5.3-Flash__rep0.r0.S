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
#   combined (vpsllq + vpaddd) into the per-64-bit popcount, and stored
#   directly as 64-bit long values (odd dword lanes are masked to zero
#   so each qword equals the count).
#   Tail loop: scalar, one element at a time (uses the POPCNT
#   instruction, which is available on every AVX2-capable CPU).
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.

        .text
        .p2align 4
        .globl  popcount
        .type   popcount, @function
popcount:
        # rdi = n, rsi = a, rdx = counts
        mov     rcx, rdi                 # rcx = n (remaining elements)

        vmovdqu  ymm4, [rip+LC0]         # per-dword 0x55555555
        vmovdqu  ymm5, [rip+LC1]         # per-dword 0x33333333
        vmovdqu  ymm6, [rip+LC2]         # per-dword 0x0f0f0f0f
        vmovdqu  ymm7, [rip+LC3]         # per-dword 0x01010101
        vmovdqu  ymm8, [rip+LC4]         # mask 0xffffffff in odd dword lanes

        cmp     rcx, 4
        jb      .Ltail

.Lloop:
        vmovdqu  ymm0, [rsi]             # 4 x uint64

        # x = x - ((x >> 1) & 0x55555555)     (per 32-bit lane)
        vpsrld   ymm1, ymm0, 1
        vpand    ymm1, ymm1, ymm4
        vpsubd   ymm0, ymm0, ymm1

        # x = (x & 0x33333333) + ((x >> 2) & 0x33333333)
        vpsrld   ymm1, ymm0, 2
        vpand    ymm2, ymm0, ymm5
        vpand    ymm1, ymm1, ymm5
        vpaddd   ymm0, ymm2, ymm1

        # x = (x + (x >> 4)) & 0x0f0f0f0f
        vpsrld   ymm1, ymm0, 4
        vpaddd   ymm0, ymm0, ymm1
        vpand    ymm0, ymm0, ymm6

        # x = (x * 0x01010101) >> 24
        vpmulld  ymm0, ymm0, ymm7
        vpsrld   ymm0, ymm0, 24

        # Combine the two per-dword popcounts of each 64-bit value:
        # qword0 = [pc(lo), pc(hi)]; shift each qword left by 32 so the
        # high-half count lands in the low dword, then add.
        vpsllq   ymm1, ymm0, 32
        vpaddd   ymm0, ymm0, ymm1

        # Zero the (now irrelevant) odd dword lanes so each qword is
        # exactly the 64-bit popcount value.
        vpand    ymm0, ymm0, ymm8

        vmovdqu  [rdx], ymm0

        add      rsi, 32
        add      rdx, 32
        sub      rcx, 4
        cmp      rcx, 4
        jae      .Lloop

.Ltail:
        test    rcx, rcx
        je      .Ldone
.Ltail_loop:
        mov     r11, [rsi]
        popcnt  r11, r11
        mov     [rdx], r11
        add     rsi, 8
        add     rdx, 8
        dec     rcx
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
LC4:    # mask: odd dword lanes keep 0xffffffff, even dword lanes zero.
        # This turns each qword [cnt, junk] into the plain 64-bit count.
        .long 0xffffffff,0,0xffffffff,0
        .long 0xffffffff,0,0xffffffff,0
