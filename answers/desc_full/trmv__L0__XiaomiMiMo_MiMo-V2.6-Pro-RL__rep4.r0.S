#
# void trmv(long n, const double *L, const double *x, double *y);
#
#   for (i = 0; i < n; i++) {
#       y[i] = 0;
#       for (j = 0; j <= i; j++)
#           y[i] += L[i*n + j] * x[j];
#   }
#
# L is row-major n x n, only j <= i used.  System V ABI:
#   rdi = n, rsi = L, rdx = x, rcx = y
#
# Implementation: one row of L is a dot product against x; it is computed
# with 4 x 4-wide AVX accumulators (16 elements per pass), then 4-wide
# chunks, then at most 3 scalar elements.  All loads are exactly inside the
# valid lower-triangle / x elements, so nothing outside the arrays is read.
#

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function
trmv:
        testq   %rdi, %rdi
        jle     .Lexit

        movq    %rdx, %r8                # r8  = x base (constant)
        movq    %rdi, %rax               # rax = rows remaining = n
        shlq    $3, %rdi                 # rdi = 8*n = byte stride between L rows
        movq    %rsi, %rdx               # rdx = start of current L row
        movl    $1, %r11d                # r11 = i+1 = elements in current row

        .p2align 4
.Lrow:
        movq    %rdx, %rsi               # rsi = walking pointer along L row
        movq    %r8,  %r9                # r9  = walking pointer along x
        movq    %r11, %r10               # r10 = elements still to do

        vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulators
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm8, %ymm8, %ymm8      # scalar accumulator for the tail

        cmpq    $16, %r10
        jb      .Lmid

        .p2align 4
.Lbig:                                   # 16 elements per iteration
        vmovupd (%rsi),     %ymm4
        vmovupd 32(%rsi),   %ymm5
        vmovupd 64(%rsi),   %ymm6
        vmovupd 96(%rsi),   %ymm7
        vmulpd  (%r9),      %ymm4, %ymm4
        vmulpd  32(%r9),    %ymm5, %ymm5
        vmulpd  64(%r9),    %ymm6, %ymm6
        vmulpd  96(%r9),    %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %r9
        subq    $16, %r10
        cmpq    $16, %r10
        jae     .Lbig

.Lmid:
        cmpq    $4, %r10
        jb      .Ltail

        .p2align 4
.Lmidl:                                  # 4 elements per iteration
        vmovupd (%rsi), %ymm4
        vmulpd  (%r9),  %ymm4, %ymm4
        vaddpd  %ymm4,  %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %r9
        subq    $4, %r10
        cmpq    $4, %r10
        jae     .Lmidl

.Ltail:                                  # 0..3 remaining elements
        testq   %r10, %r10
        jz      .Lreduce

        .p2align 4
.Ltaill:
        vmovsd  (%rsi), %xmm4
        vmovsd  (%r9),  %xmm5
        vmulsd  %xmm5,  %xmm4, %xmm4
        vaddsd  %xmm4,  %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %r9
        decq    %r10
        jnz     .Ltaill

.Lreduce:
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm8, %xmm0, %xmm0      # add the scalar tail
        vmovsd  %xmm0, (%rcx)            # y[i] = ...

        addq    $8, %rcx                 # next y element
        addq    %rdi, %rdx               # next row of L
        incq    %r11                     # next row is one element longer
        decq    %rax
        jnz     .Lrow

        vzeroupper
.Lexit:
        ret

        .size   trmv, .-trmv
        .section .note.GNU-stack,"",@progbits
