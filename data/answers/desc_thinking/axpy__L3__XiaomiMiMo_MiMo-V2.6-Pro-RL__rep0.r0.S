/*
 *  axpy  --  y[i] = y[i] + a * x[i] ,  i = 0 .. n-1
 *
 *  void axpy(long n, double a, const double *x, double *y);
 *
 *  System V AMD64 ABI:  n -> rdi,  a -> xmm0,  x -> rsi,  y -> rdx
 *
 *  Implementation notes:
 *    - a is broadcast into ymm15 (AVX2 vbroadcastsd).
 *    - Main loop processes 8 doubles (2 x ymm) per iteration.
 *    - A 4-double vector block handles the middle tail.
 *    - A scalar SSE/AVX loop handles the remaining 0..3 elements.
 *    - Multiply and add are kept as separate operations (no FMA), so the
 *      rounding behaviour matches plain C  "y[i] = y[i] + a*x[i]".
 *    - Unaligned loads/stores (vmovupd/vmovsd) are used, so any pointer
 *      alignment is safe.  No calls, no stack usage.
 */

        .text
        .globl  axpy
        .type   axpy, @function
        .p2align 4
axpy:
        vbroadcastsd    %xmm0, %ymm15           /* ymm15 = [a a a a] */
        movq            %rdi, %rcx              /* rcx = remaining count */

        cmpq            $8, %rcx
        jb              .Llt8

        .p2align 4
.Lloop8:
        vmovupd         (%rsi), %ymm0
        vmovupd         32(%rsi), %ymm1
        vmulpd          %ymm15, %ymm0, %ymm0
        vmulpd          %ymm15, %ymm1, %ymm1
        vaddpd          (%rdx), %ymm0, %ymm0
        vaddpd          32(%rdx), %ymm1, %ymm1
        vmovupd         %ymm0, (%rdx)
        vmovupd         %ymm1, 32(%rdx)
        addq            $64, %rsi
        addq            $64, %rdx
        subq            $8, %rcx
        cmpq            $8, %rcx
        jae             .Lloop8

.Llt8:
        cmpq            $4, %rcx
        jb              .Llt4

        vmovupd         (%rsi), %ymm0
        vmulpd          %ymm15, %ymm0, %ymm0
        vaddpd          (%rdx), %ymm0, %ymm0
        vmovupd         %ymm0, (%rdx)
        addq            $32, %rsi
        addq            $32, %rdx
        subq            $4, %rcx

.Llt4:
        testq           %rcx, %rcx
        jz              .Ldone

        .p2align 4
.Lscalar:
        vmovsd          (%rsi), %xmm0
        vmulsd          %xmm15, %xmm0, %xmm0
        vaddsd          (%rdx), %xmm0, %xmm0
        vmovsd          %xmm0, (%rdx)
        addq            $8, %rsi
        addq            $8, %rdx
        decq            %rcx
        jnz             .Lscalar

.Ldone:
        vzeroupper
        ret

        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
