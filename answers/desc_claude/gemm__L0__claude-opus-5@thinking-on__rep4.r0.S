/* gemm: C = beta*C + alpha*A*B
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk
 *   xmm0 = alpha, xmm1 = beta
 *   rcx = C, r8 = A, r9 = B
 *
 * Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).
 * The scalar t = alpha*A[i*nk+k] is formed first and then multiplied by
 * B[k*nj+j], matching the reference expression (alpha*A)*B exactly.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp

        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

        vbroadcastsd %xmm1, %ymm15          /* beta  (broadcast) */
        vbroadcastsd %xmm0, %ymm14          /* alpha (broadcast); xmm14 = alpha */

        movq    %rsi, %r10                  /* nj */
        movq    %rdx, %r11                  /* nk */
        leaq    0(,%rsi,8), %r12            /* nj*8 : C row stride, B row stride */
        leaq    0(,%rdx,8), %r13            /* nk*8 : A row stride */

        /* precompute vector loop limits */
        movq    %r10, %rax
        andq    $-16, %rax
        movq    %rax, 0(%rsp)               /* nj & ~15 */
        movq    %r10, %rax
        andq    $-4, %rax
        movq    %rax, 8(%rsp)               /* nj & ~3  */
        movq    %r9,  16(%rsp)              /* B base   */

        movq    %rcx, %rbx                  /* C row pointer */
        movq    %r8,  %rbp                  /* A row pointer */
        movq    %rdi, %r14                  /* i counter */

/* ---------------- loop over i ---------------- */
.Li_loop:

        /* ---- C[i][0..nj-1] *= beta ---- */
        xorq    %rax, %rax
        movq    8(%rsp), %r15               /* nj & ~3 */
        testq   %r15, %r15
        jz      .Lscale_rem
.Lscale_v:
        vmulpd  (%rbx,%rax,8), %ymm15, %ymm0
        vmovupd %ymm0, (%rbx,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lscale_v
.Lscale_rem:
        cmpq    %r10, %rax
        jae     .Lk_init
.Lscale_s:
        vmulsd  (%rbx,%rax,8), %xmm15, %xmm0
        vmovsd  %xmm0, (%rbx,%rax,8)
        addq    $1, %rax
        cmpq    %r10, %rax
        jb      .Lscale_s

/* ---- loop over k ---- */
.Lk_init:
        testq   %r11, %r11
        jle     .Li_next

        movq    16(%rsp), %rsi              /* B row pointer (k = 0) */
        movq    %rbp, %rcx                  /* &A[i*nk + k] */
        movq    %r11, %rdi                  /* k counter */

.Lk_loop:
        vmulsd  (%rcx), %xmm14, %xmm13      /* t = alpha * A[i*nk+k] */
        vbroadcastsd %xmm13, %ymm13

        xorq    %rax, %rax
        movq    0(%rsp), %r15               /* nj & ~15 */
        testq   %r15, %r15
        jz      .Lj4

.Lj16:
        vmovupd   (%rsi,%rax,8), %ymm0
        vmovupd 32(%rsi,%rax,8), %ymm1
        vmovupd 64(%rsi,%rax,8), %ymm2
        vmovupd 96(%rsi,%rax,8), %ymm3
        vmulpd  %ymm13, %ymm0, %ymm0
        vmulpd  %ymm13, %ymm1, %ymm1
        vmulpd  %ymm13, %ymm2, %ymm2
        vmulpd  %ymm13, %ymm3, %ymm3
        vaddpd    (%rbx,%rax,8), %ymm0, %ymm0
        vaddpd  32(%rbx,%rax,8), %ymm1, %ymm1
        vaddpd  64(%rbx,%rax,8), %ymm2, %ymm2
        vaddpd  96(%rbx,%rax,8), %ymm3, %ymm3
        vmovupd %ymm0,   (%rbx,%rax,8)
        vmovupd %ymm1, 32(%rbx,%rax,8)
        vmovupd %ymm2, 64(%rbx,%rax,8)
        vmovupd %ymm3, 96(%rbx,%rax,8)
        addq    $16, %rax
        cmpq    %r15, %rax
        jb      .Lj16

.Lj4:
        movq    8(%rsp), %r15               /* nj & ~3 */
        cmpq    %r15, %rax
        jae     .Lj1
.Lj4l:
        vmovupd (%rsi,%rax,8), %ymm0
        vmulpd  %ymm13, %ymm0, %ymm0
        vaddpd  (%rbx,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%rbx,%rax,8)
        addq    $4, %rax
        cmpq    %r15, %rax
        jb      .Lj4l

.Lj1:
        cmpq    %r10, %rax
        jae     .Lj_done
.Lj1l:
        vmulsd  (%rsi,%rax,8), %xmm13, %xmm0
        vaddsd  (%rbx,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%rax,8)
        addq    $1, %rax
        cmpq    %r10, %rax
        jb      .Lj1l
.Lj_done:

        addq    $8, %rcx                    /* next A element in row i */
        addq    %r12, %rsi                  /* next B row */
        decq    %rdi
        jnz     .Lk_loop

.Li_next:
        addq    %r12, %rbx                  /* next C row */
        addq    %r13, %rbp                  /* next A row */
        decq    %r14
        jnz     .Li_loop

.Ldone:
        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   gemm, .-gemm
        .section .note.GNU-stack,"",@progbits
