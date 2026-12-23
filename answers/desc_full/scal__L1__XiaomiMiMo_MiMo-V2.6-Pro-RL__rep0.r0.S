# void scal(long n, double a, double *x);
#
# System V AMD64 ABI:
#   n  -> rdi      (integer class)
#   a  -> xmm0     (SSE class, first FP argument)
#   x  -> rdx      (integer class)
#
# Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
# Uses AVX/AVX2 (256-bit vector path) with a scalar epilogue for the tail.

        .text
        .p2align 4
        .globl  scal
        .type   scal, @function
scal:
        testq   %rdi, %rdi              # n <= 0 -> nothing to do (n >= 1 expected)
        jle     .Lexit

        vbroadcastsd %xmm0, %ymm1       # ymm1 = [a a a a]

        movq    %rdx, %rcx              # rcx = walk pointer over x
        movq    %rdi, %rsi              # rsi = n
        andq    $3, %rdi                # rdi = n & 3   (scalar tail count)
        shrq    $2, %rsi                # rsi = n >> 2  (4-double blocks)

        testq   %rsi, %rsi
        je      .Ltail

        .p2align 4
.Lloop:
        vmovupd (%rcx), %ymm2           # load 4 doubles
        vmulpd  %ymm1, %ymm2, %ymm2     # multiply by a
        vmovupd %ymm2, (%rcx)           # store back
        addq    $32, %rcx
        decq    %rsi
        jnz     .Lloop

.Ltail:
        testq   %rdi, %rdi
        je      .Lexit

        .p2align 4
.Ltail_loop:
        vmovsd  (%rcx), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2     # xmm1[0] == a
        vmovsd  %xmm2, (%rcx)
        addq    $8, %rcx
        decq    %rdi
        jnz     .Ltail_loop

.Lexit:
        vzeroupper                      # clean upper part of YMM registers
        ret

        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
