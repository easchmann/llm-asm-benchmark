#
# trmv - y[i] = sum_{j=0..i} L[i][j] * x[j]   for i = 0..n-1
#        L: n x n row-major, only lower triangle incl. diagonal (j <= i) valid.
#
# void trmv(long n, const double *L, const double *x, double *y)
# System V AMD64: rdi = n, rsi = L, rdx = x, rcx = y
#
# Per row i: dot product of L[i][0..i] with x[0..i].
# Vectorized with 256-bit AVX (4 independent accumulators,
# 16 doubles per iteration), then 128-bit blocks, then a scalar
# tail of at most 3 elements, then a horizontal sum.
#

        .text
        .globl  trmv
        .type   trmv, @function

trmv:
        push    %r12                    # callee-saved register we use
        mov     %rdx, %r12              # r12 = base of x

        mov     %rdi, %r8
        shl     $3, %r8                 # r8 = row stride of L in bytes = 8*n

        xor     %r9, %r9                # r9 = i (row index)

        .p2align 4, 0x90
.Lrow_loop:
        mov     %r9, %r10
        inc     %r10                    # r10 = e = i+1 (elements in this row)
        mov     %r10, %r11
        shr     $4, %r11                # r11 = e >> 4  (# of 16-element blocks)
        and     $15, %r10               # r10 = e & 15  (leftover elements)

        vxorpd  %ymm0, %ymm0, %ymm0     # four 256-bit accumulators
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm6, %xmm6, %xmm6     # accumulator for the remainder

        mov     %rsi, %rax              # rax = &L[i][0]
        mov     %r12, %rdx              # rdx = &x[0]

        test    %r11, %r11
        jz      .Lrem4

        .p2align 4, 0x90
.Lvec16:
        vmovupd (%rax), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rax), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rax), %ymm4
        vmovupd 64(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rax), %ymm4
        vmovupd 96(%rdx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        add     $128, %rax
        add     $128, %rdx
        dec     %r11
        jnz     .Lvec16

.Lrem4:
        mov     %r10, %r11
        shr     $2, %r11                # number of remaining 4-element blocks
        and     $3, %r10                # number of remaining scalars (0..3)
        test    %r11, %r11
        jz      .Ltail

.Lvec4:
        vmovupd (%rax), %xmm4
        vmovupd (%rdx), %xmm5
        vmulpd  %xmm5, %xmm4, %xmm4
        vaddpd  %xmm4, %xmm6, %xmm6
        add     $32, %rax
        add     $32, %rdx
        dec     %r11
        jnz     .Lvec4

.Ltail:
        test    %r10, %r10
        jz      .Lhsum

.Ltail_loop:
        vmovsd  (%rax), %xmm4
        vmulsd  (%rdx), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm6, %xmm6
        add     $8, %rax
        add     $8, %rdx
        dec     %r10
        jnz     .Ltail_loop

.Lhsum:
        # horizontal sum of ymm0..ymm3 and xmm6
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm3, %ymm2, %ymm2
        vaddpd          %ymm2, %ymm0, %ymm0
        vextractf128    $0x1, %ymm0, %xmm1
        vaddpd          %xmm6, %xmm0, %xmm0
        vaddpd          %xmm1, %xmm0, %xmm0
        vhaddpd         %xmm0, %xmm0, %xmm0

        vmovsd  %xmm0, (%rcx)           # y[i] = result
        add     $8, %rcx

        add     %r8, %rsi               # advance to next row of L
        inc     %r9
        cmp     %rdi, %r9
        jb      .Lrow_loop

        vzeroupper
        pop     %r12
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
