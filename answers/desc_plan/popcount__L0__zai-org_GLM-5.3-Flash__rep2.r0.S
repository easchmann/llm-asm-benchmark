# void popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Arguments:  RDI = n, RSI = a, RDX = counts (all caller-saved, freely used)
#
# Algorithm: process 4 elements at a time with AVX2 SWAR popcount:
#   v = v - ((v >> 1) & 0x5555...)
#   v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
#   v = (v + (v >> 4)) & 0x0f0f...
#   per-64-bit-lane popcount = vpsadbw against zero
# Remainder (n & 3) elements handled scalarly with v &= v-1 counting loop.

    .text
    .globl popcount
    .p2align 4
popcount:
    # rcx = number of full 4-element groups = n >> 2
    mov     rcx, rdi
    shr     rcx, 2
    je      .Ltail                  # n < 4: skip vector path entirely

    # constant setup
    vpxor   ymm7, ymm7, ymm7       # hard zero for vpsadbw
    vmovdqa ymm4, .Lc55(%rip)      # 0x5555555555555555 x 4
    vmovdqa ymm5, .Lc33(%rip)      # 0x3333333333333333 x 4
    vmovdqa ymm6, .Lc0f(%rip)      # 0x0f0f0f0f0f0f0f0f x 4

    .p2align 4
.Lvloop:
    vmovdqu ymm0, (%rsi)           # 4 elements of a

    # v = v - ((v >> 1) & 0x5555...)
    vpsrlq  ymm1, ymm0, 1
    vpand   ymm1, ymm1, ymm4
    vpsubq  ymm0, ymm0, ymm1

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    vpsrlq  ymm1, ymm0, 2
    vpand   ymm2, ymm0, ymm5
    vpand   ymm1, ymm1, ymm5
    vpaddq  ymm0, ymm2, ymm1

    # v = (v + (v >> 4)) & 0x0f0f...
    vpsrlq  ymm1, ymm0, 4
    vpaddq  ymm0, ymm0, ymm1
    vpand   ymm0, ymm0, ymm6

    # each lane: sum its 8 low nibble bytes -> full popcount (0..64)
    vpsadbw ymm0, ymm0, ymm7

    vmovdqu (%rdx), ymm0           # 4 counts
    add     rsi, 32
    add     rdx, 32
    dec     rcx
    jnz     .Lvloop

.Ltail:
    # remaining = n & 3
    mov     ecx, edi
    and     ecx, 3
    je      .Ldone

    .p2align 4
.Lsloop:                           # one element per iteration
    mov     rax, (%rsi)            # v = a[i]
    add     rsi, 8
    xor     r11d, r11d             # c = 0
    test    rax, rax
    je      .Lstore
.Linner:                           # while (v) { v &= v-1; c++; }
    lea     r8, [rax-1]
    inc     r11
    and     rax, r8
    jnz     .Linner
.Lstore:
    mov     (%rdx), r11            # counts[i] = c
    add     rdx, 8
    dec     rcx
    jnz     .Lsloop

.Ldone:
    ret

    .section .rodata
    .align 32
.Lc55:     .quad 0x5555555555555555, 0x5555555555555555
           .quad 0x5555555555555555, 0x5555555555555555
.Lc33:     .quad 0x3333333333333333, 0x3333333333333333
           .quad 0x3333333333333333, 0x3333333333333333
.Lc0f:     .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
           .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
