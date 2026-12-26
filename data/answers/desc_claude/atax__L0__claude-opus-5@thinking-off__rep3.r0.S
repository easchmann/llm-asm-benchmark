/* atax:  tmp = A*x ;  y = A^T * tmp
 *
 * void atax(long m, long n, const double *A,
 *           const double *x, double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Only SSE2/AVX/AVX2 are used (no FMA, no AVX-512).
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        testq   %rsi, %rsi
        jle     .Lret                   /* n <= 0 -> nothing to do */

        movq    %rsi, %r10
        andq    $-4, %r10               /* r10 = n & ~3 : vector trip count */

/* ---------------------------------------------------------------- */
/* Phase 1: y[0..n-1] = 0                                           */
/* ---------------------------------------------------------------- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %rax, %rax
        cmpq    %r10, %rax
        jae     .Lzero_tail

        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%r8,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lzero_vec

.Lzero_tail:
        cmpq    %rsi, %rax
        jae     .Lzero_done
        .p2align 4
.Lzero_tail_loop:
        vmovsd  %xmm0, (%r8,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lzero_tail_loop
.Lzero_done:

        testq   %rdi, %rdi
        jle     .Lret                   /* m <= 0 -> y already zeroed */

/* ---------------------------------------------------------------- */
/* Phase 2: row loop                                                */
/*   r11 = i, rdx = &A[i*n] (advanced by 8*n per row)               */
/* ---------------------------------------------------------------- */
        xorq    %r11, %r11

        .p2align 4
.Lrow:
/* ---- pass 1: s = sum_j A[i][j] * x[j] -------------------------- */
        vxorpd  %xmm1, %xmm1, %xmm1     /* acc0 */
        vxorpd  %xmm2, %xmm2, %xmm2     /* acc1 */
        xorq    %rax, %rax
        cmpq    %r10, %rax
        jae     .Ldot_tail

        .p2align 4
.Ldot_vec:
        vmovupd (%rdx,%rax,8), %ymm3
        vmulpd  (%rcx,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Ldot_vec

.Ldot_tail:
        /* horizontal sum of ymm1 into xmm1 (scalar) */
        vaddpd          %ymm2, %ymm1, %ymm1
        vextractf128    $1, %ymm1, %xmm2
        vaddpd          %xmm2, %xmm1, %xmm1
        vunpckhpd       %xmm1, %xmm1, %xmm2
        vaddsd          %xmm2, %xmm1, %xmm1

        /* scalar remainder j = r10 .. n-1 */
        cmpq    %rsi, %rax
        jae     .Ldot_done
        .p2align 4
.Ldot_tail_loop:
        vmovsd  (%rdx,%rax,8), %xmm3
        vmulsd  (%rcx,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm1
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Ldot_tail_loop
.Ldot_done:

        /* tmp[i] = s */
        vmovsd  %xmm1, (%r9,%r11,8)

/* ---- pass 2: y[j] += A[i][j] * s ------------------------------- */
        vbroadcastsd    %xmm1, %ymm0    /* ymm0 = {s,s,s,s} */
        xorq    %rax, %rax
        cmpq    %r10, %rax
        jae     .Lsax_tail

        .p2align 4
.Lsax_vec:
        vmovupd (%rdx,%rax,8), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3
        vaddpd  (%r8,%rax,8), %ymm3, %ymm3
        vmovupd %ymm3, (%r8,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      .Lsax_vec

.Lsax_tail:
        cmpq    %rsi, %rax
        jae     .Lsax_done
        .p2align 4
.Lsax_tail_loop:
        vmovsd  (%rdx,%rax,8), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r8,%rax,8), %xmm3, %xmm3
        vmovsd  %xmm3, (%r8,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lsax_tail_loop
.Lsax_done:

/* ---- advance to next row --------------------------------------- */
        leaq    (%rdx,%rsi,8), %rdx     /* A += n */
        incq    %r11
        cmpq    %rdi, %r11
        jb      .Lrow

.Lret:
        vzeroupper
        ret
        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
