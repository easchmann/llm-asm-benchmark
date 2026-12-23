/*  ------------------------------------------------------------------
 *  syrk:  C <- alpha * A * A^T + beta * C   (lower triangle of C
 *         including the diagonal), row-major storage.
 *
 *  void syrk(long n, long m, double alpha, double beta,
 *            double *C, const double *A);
 *
 *  System V:  n = %rdi, m = %rsi, alpha = %xmm0, beta = %xmm1,
 *             C = %rdx, A = %rcx
 *  ------------------------------------------------------------------ */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx                    /* only callee-saved reg used   */

        movq    %rsi, %rbx
        andq    $-4, %rbx               /* rbx = m & ~3 (vector length) */
        movq    %rdx, %r9               /* r9  = &C[i][0]               */
        movq    %rcx, %r8               /* r8  = &A[i][0]               */
        xorl    %edx, %edx              /* i = 0                        */

        /* ---------------- outer loop: rows of C (i) ---------------- */
.Li_loop:
        cmpq    %rdi, %rdx
        jge     .Li_done                /* i >= n                       */

        movq    %rcx, %r10              /* r10 = &A[j][0] (j starts at 0)*/
        xorl    %r11d, %r11d            /* j = 0                        */

        /* ------------- inner loop: lower triangle (j <= i) --------- */
.Lj_loop:
        cmpq    %rdx, %r11
        jg      .Lj_done                /* j > i : row i finished       */

        /* ---- d = A[i][*] . A[j][*] (4-wide vector part) ---- */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulator                  */
        xorl    %eax, %eax              /* k = 0                        */
.Lv_loop:
        cmpq    %rbx, %rax
        jae     .Lv_done                /* k >= (m & ~3)                */
        vmovupd (%r8,%rax,8), %ymm3
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        jmp     .Lv_loop
.Lv_done:
        /* reduce the 4 vector lanes into xmm3[0] */
        vextractf128 $1, %ymm2, %xmm3   /* [p2 p3]                      */
        vaddpd  %xmm2, %xmm3, %xmm3     /* [p2+p0, p3+p1]               */
        vshufpd $1, %xmm3, %xmm3, %xmm4 /* [s1, s0]                     */
        vaddsd  %xmm4, %xmm3, %xmm3     /* s0+s1  -> d_vector           */

        /* ---- scalar tail: k = (m & ~3) .. m-1 ---- */
        movq    %rbx, %rax
.Ls_loop:
        cmpq    %rsi, %rax
        jge     .Ls_done                /* k >= m                       */
        vmovsd  (%r8,%rax,8), %xmm4
        vmulsd  (%r10,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3
        incq    %rax
        jmp     .Ls_loop
.Ls_done:
        /* ---- C[i][j] = beta * C[i][j] + alpha * d ---- */
        vmovsd  (%r9,%r11,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4     /* beta  * C[i][j]              */
        vmulsd  %xmm0, %xmm3, %xmm5     /* alpha * d                    */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r11,8)

        incq    %r11                    /* next column: j++             */
        leaq    (%r10,%rsi,8), %r10     /* next row of A, 8*m stride    */
        jmp     .Lj_loop

        /* ---------------- next row -------------------------------- */
.Lj_done:
        incq    %rdx                    /* i++                          */
        leaq    (%r8,%rsi,8), %r8       /* next row of A                */
        leaq    (%r9,%rdi,8), %r9       /* next row of C, 8*n stride    */
        jmp     .Li_loop

.Li_done:
        vzeroupper
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
