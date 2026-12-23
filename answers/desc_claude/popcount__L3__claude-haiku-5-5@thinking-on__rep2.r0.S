# popcount.S
# void popcount(long n, const unsigned long *a, long *counts)
#
# SSE2 implementation: two 64-bit elements per 128-bit register.
# Per-lane popcount uses the SWAR method, then psadbw sums the
# eight byte counts of each 64-bit lane into that lane's low word.
# An odd trailing element is handled with movq, which zeroes the
# upper half, so the same sequence applies.
#
# Arguments (System V): rdi = n, rsi = a, rdx = counts

        .text

# Popcount each 64-bit lane of %xmm0 in place.
# Uses %xmm1 as scratch and expects:
#   xmm6 = 0x5555...5555 (per lane)
#   xmm7 = 0x3333...3333
#   xmm8 = 0x0f0f...0f0f
#   xmm9 = 0
# On exit, the low 64 bits of each lane hold its popcount.
        .macro POPCNT_X0
        movdqa  %xmm0, %xmm1
        psrlq   $1, %xmm1
        pand    %xmm6, %xmm1
        psubq   %xmm1, %xmm0            # 2-bit field counts
        movdqa  %xmm0, %xmm1
        psrlq   $2, %xmm1
        pand    %xmm7, %xmm1
        pand    %xmm7, %xmm0
        paddq   %xmm1, %xmm0            # 4-bit field counts
        movdqa  %xmm0, %xmm1
        psrlq   $4, %xmm1
        paddq   %xmm1, %xmm0
        pand    %xmm8, %xmm0            # per-byte counts (0..8)
        psadbw  %xmm9, %xmm0            # sum bytes of each 64-bit lane
        .endm

        .globl  popcount
        .type   popcount, @function
popcount:
        # Constants
        movabs  $0x5555555555555555, %rax
        movq    %rax, %xmm6
        punpcklqdq %xmm6, %xmm6
        movabs  $0x3333333333333333, %rax
        movq    %rax, %xmm7
        punpcklqdq %xmm7, %xmm7
        movabs  $0x0f0f0f0f0f0f0f0f, %rax
        movq    %rax, %xmm8
        punpcklqdq %xmm8, %xmm8
        pxor    %xmm9, %xmm9

        # rax = n & ~1 (number of elements handled in pairs)
        mov     %rdi, %rax
        and     $-2, %rax
        xor     %rcx, %rcx              # i = 0

.Lpair_loop:
        cmp     %rax, %rcx
        jge     .Lpair_done
        movdqu  (%rsi,%rcx,8), %xmm0
        POPCNT_X0
        movdqu  %xmm0, (%rdx,%rcx,8)
        add     $2, %rcx
        jmp     .Lpair_loop

.Lpair_done:
        # Handle the last element if n is odd
        test    $1, %dil
        jz      .Lfinish
        movq    (%rsi,%rcx,8), %xmm0    # zero-extends upper lane
        POPCNT_X0
        movq    %xmm0, (%rdx,%rcx,8)

.Lfinish:
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
