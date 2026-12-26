# popcount(long n, const unsigned long *a, long *counts)
# counts[i] = number of set bits in a[i], for 0 <= i < n
#
# Strategy: process 4 uint64 lanes at a time with AVX2, using the classic
# SWAR (SIMD-within-a-register) bit counting algorithm on 64-bit lanes:
#   x = x - ((x >> 1) & 0x5555...)
#   x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
#   x = (x + (x >> 4)) & 0x0f0f...
#   per-byte nibble counts are then summed per 64-bit lane with vpsadbw
# Yourself a tail of up to 3 elements is handled with scalar 64-bit SWAR.

    .text
    .globl popcount
    .type   popcount, @function
popcount:
    # rdi = n, rsi = a, rdx = counts

    # Number of bytes handled by the vector part = (n & ~3) * 8
    mov     r8, rdi
    and     r8, -4
    shl     r8, 5                  # number of bytes in vector portion (groups of 4 elems = 32 bytes)

    # Scalar SWAR constants for the tail loop
    movabs  r9,  0x5555555555555555
    movabs  r10, 0x3333333333333333
    movabs  r13, 0x0f0f0f0f0f0f0f0f
    movabs  r14, 0x0101010101010101

    # Vector constants
    vmovdqa ymm3, .LH55(%rip)
    vmovdqa ymm4, .LH33(%rip)
    vmovdqa ymm5, .LH0f(%rip)
    vpxor   ymm2, ymm2, ymm2        # zero for vpsadbw

    xor     eax, eax                # byte offset, starts at 0
main_loop:
    vmovdqu ymm0, [rsi + rax]

    # x = x - ((x >> 1) & 0x5555...)
    vpsrlq  ymm1, ymm0, 1
    vpand   ymm1, ymm1, ymm3
    vpsubq  ymm0, ymm0, ymm1

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq  ymm1, ymm0, 2
    vpand   ymm1, ymm1, ymm4
    vpand   ymm0, ymm0, ymm4
    vpaddq  ymm0, ymm0, ymm1

    # x = (x + (x >> 4)) & 0x0f0f...
    vpsrlq  ymm1, ymm0, 4
    vpaddq  ymm0, ymm0, ymm1
    vpand   ymm0, ymm0, ymm5

    # Each byte now holds the popcount of the corresponding input byte.
    # vpsadbw sums the 8 bytes of each 64-bit lane into that lane.
    vpsadbw ymm0, ymm0, ymm2

    vmovdqu [rdx + rax], ymm0
    add     rax, 32
    cmp     rax, r8
    jb      main_loop

    # ---- scalar tail: element index rax = vector elements handled ----
    mov     rax, r8
    shr     rax, 3                  # (bytes / 8) = number of fully processed elements
tail_loop:
    cmp     rax, rdi
    jae     done

    mov     rcx, [rsi + rax*8]

    # x = x - ((x >> 1) & 0x5555...)
    mov     r11, rcx
    shr     r11, 1
    and     r11, r9
    sub     rcx, r11

    # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    mov     r11, rcx
    shr     r11, 2
    and     r11, r10
    and     rcx, r10
    add     rcx, r11

    # x = (x + (x >> 4)) & 0x0f0f...
    mov     r11, rcx
    shr     r11, 4
    add     rcx, r11
    and     rcx, r13

    # total = (x * 0x0101...) >> 56, then adapt to 64-bit: (x * 0x0101...) >> 56
    imul    rcx, r14
    shr     rcx, 56

    mov     [rdx + rax*8], rcx
    inc     rax
    jmp     tail_loop
done:
    vzeroupper
    ret
    .size   popcount, . - popcount

    .section .rodata
    .balign 32
.LH55:
    .quad   0x5555555555555555, 0x5555555555555555
    .quad   0x5555555555555555, 0x5555555555555555
.LH33:
    .quad   0x3333333333333333, 0x3333333333333333
    .quad   0x3333333333333333, 0x3333333333333333
.LH0f:
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
