# void popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Arguments:  %rdi = n, %rsi = a, %rdx = counts (all caller-saved, freely used)
#
# Algorithm: process 4 elements at a time with AVX2 SWAR popcount:
#   v = v - ((v >> 1) & 0x5555...)
#   v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
#   v = (v + (v >> 4)) & 0x0f0f...
#   per-64-bit-lane popcount = vpsadbw against zero
# Remainder (n & 3) elements handled scalarly with v &= v-1 counting loop.

        .text
        .globl  popcount
        .p2align 4
popcount:
        # %rcx = number of full 4-element groups = n >> 2
        mov     %rdi, %rcx
        shr     $2, %rcx
        je      .Ltail                  # n < 4: skip vector path entirely

        # constant setup
        vpxor   %ymm7, %ymm7, %ymm7     # hard zero for vpsadbw
        vmovdqa .Lc55(%rip), %ymm4      # 0x5555555555555555 x 4
        vmovdqa .Lc33(%rip), %ymm5      # 0x3333333333333333 x 4
        vmovdqa .Lc0f(%rip), %ymm6      # 0x0f0f0f0f0f0f0f0f x 4

        .p2align 4
.Lvloop:
        vmovdqu (%rsi), %ymm0           # 4 elements of a

        # v = v - ((v >> 1) & 0x5555...)
        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm4, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0

        # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm5, %ymm0, %ymm2
        vpand   %ymm5, %ymm1, %ymm1
        vpaddq  %ymm1, %ymm2, %ymm0

        # v = (v + (v >> 4)) & 0x0f0f...
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm6, %ymm0, %ymm0

        # each lane: sum its 8 bytes -> full popcount (0..64)
        vpsadbw %ymm7, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx)           # 4 counts
        add     $32, %rsi
        add     $32, %rdx
        dec     %rcx
        jnz     .Lvloop

.Ltail:
        # remaining = n & 3
        mov     %edi, %ecx
        and     $3, %ecx
        je      .Ldone

        .p2align 4
.Lsloop:                                # one element per iteration
        mov     (%rsi), %rax            # v = a[i]
        add     $8, %rsi
        xor     %r11d, %r11d            # c = 0
        test    %rax, %rax
        je      .Lstore
.Linner:                                # while (v) { v &= v-1; c++; }
        lea     -1(%rax), %r8
        inc     %r11
        and     %r8, %rax
        jnz     .Linner
.Lstore:
        mov     %r11, (%rdx)            # counts[i] = c
        add     $8, %rdx
        dec     %rcx
        jnz     .Lsloop

.Ldone:
        ret

        .section .rodata
        .align 32
.Lc55:  .quad 0x5555555555555555, 0x5555555555555555
        .quad 0x5555555555555555, 0x5555555555555555
.Lc33:  .quad 0x3333333333333333, 0x3333333333333333
        .quad 0x3333333333333333, 0x3333333333333333
.Lc0f:  .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
        .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
