/*
 * void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n  -> %rdi
 *   a  -> %xmm0
 *   x  -> %rsi
 *   y  -> %rdx
 *
 * Computes y[i] = a * x[i] + y[i]  for i = 0 .. n-1
 *
 * Strategy:
 *   - broadcast the scalar a into all four lanes of a 256-bit register
 *   - main loop: 4 doubles per iteration (AVX, 256-bit)
 *   - leftover:   2 doubles (VEX-encoded 128-bit, i.e. AVX/SSE2 width)
 *   - leftover:   1 double (scalar)
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
 * Used registers (%rax, %rcx, %rdi, %rsi, %rdx, %r8, %xmm0-2) are all
 * caller-saved, so no callee-saved state has to be preserved.
 */

        .text
        .p2align 4
        .globl axpy
        .type axpy, @function
axpy:
        /* ymm1 = (a, a, a, a)   (pure AVX: vmovddup + vinsertf128) */
        vmovddup        %xmm0, %xmm1
        vinsertf128     $1, %xmm1, %ymm1, %ymm1

        movq            %rdi, %rcx              /* rcx = n            */
        xorq            %rax, %rax              /* rax = i            */

        cmpq            $4, %rcx
        jb              .Lrest128

        leaq            -4(%rcx), %r8           /* r8 = n - 4         */

        .p2align 4
.Lloop256:
        vmovupd         (%rsi,%rax,8), %ymm2    /* ymm2 = x[i..i+3]   */
        vmulpd          %ymm1, %ymm2, %ymm2     /* ymm2 = a * x[...]  */
        vaddpd          (%rdx,%rax,8), %ymm2, %ymm2 /* + y[i..i+3]   */
        vmovupd         %ymm2, (%rdx,%rax,8)    /* y[i..i+3] = result */
        addq            $4, %rax
        cmpq            %r8, %rax
        jbe             .Lloop256

.Lrest128:
        movq            %rcx, %r8
        subq            %rax, %r8               /* remaining count    */
        cmpq            $2, %r8
        jb              .Lrest1

        vmovupd         (%rsi,%rax,8), %xmm2    /* 2 elements left    */
        vmulpd          %xmm1, %xmm2, %xmm2
        vaddpd          (%rdx,%rax,8), %xmm2, %xmm2
        vmovupd         %xmm2, (%rdx,%rax,8)
        addq            $2, %rax

.Lrest1:
        cmpq            %rcx, %rax
        jae             .Ldone

        .p2align 4
.Lloop1:
        vmulsd          (%rsi,%rax,8), %xmm1, %xmm2
        vaddsd          (%rdx,%rax,8), %xmm2, %xmm2
        vmovsd          %xmm2, (%rdx,%rax,8)
        addq            $1, %rax
        cmpq            %rcx, %rax
        jb              .Lloop1

.Ldone:
        vzeroupper                              /* avoid AVX->SSE penalties */
        ret

        .size axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
