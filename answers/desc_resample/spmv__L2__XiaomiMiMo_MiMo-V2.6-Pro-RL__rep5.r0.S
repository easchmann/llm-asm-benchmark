/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * y = M*x for a CSR sparse matrix.  GNU assembler, AT&T syntax, x86-64 SysV.
 * Uses AVX (VEX-encoded SSE2/SSE4 idioms) only; no AVX-512, no external calls.
 *
 * Register usage:
 *   rdi = nrows (in)  -> y (out pointer)
 *   rsi = ncols (in)  -> end of rowptr walk
 *   rdx = rowptr (walking pointer)
 *   rcx = col base, r8 = val base, r9 = x base
 *   rax = current index k into col/val, rbx = k_end = rowptr[i+1]
 *   r10, r11 = scratch column indices, r12 = temporary loop counter
 *
 *   xmm0 = [val[k], val[k+1]]  xmm1 = [col[k], col[k+1]]
 *   xmm2 = [x[col[k]], x[col[k+1]]]   xmm3 = scratch
 *   xmm4..xmm7 = pair accumulators [a0, a1]
 */
        .text
        .globl  spmv
        .type   spmv, @function

spmv:
        leaq    (%rdx,%rdi,8), %rsi         /* rsi = end of rowptr walk   */
        movq    8(%rsp), %rdi               /* rdi = y (7th argument)     */
        pushq   %rbx
        pushq   %r12

        .p2align 4
.Lrow_loop:
        movq    (%rdx), %rax                /* k     = rowptr[i]          */
        movq    8(%rdx), %rbx               /* k_end = rowptr[i+1]        */
        addq    $8, %rdx                    /* advance rowptr pointer     */

        vpxor   %xmm4, %xmm4, %xmm4         /* clear accumulators         */
        vpxor   %xmm5, %xmm5, %xmm5
        vpxor   %xmm6, %xmm6, %xmm6
        vpxor   %xmm7, %xmm7, %xmm7

        movq    %rbx, %r10
        subq    %rax, %r10                  /* n = number of nonzeros     */
        cmpq    $8, %r10
        jb      .Ltail_pairs                /* short row: no block loop   */
        shrq    $3, %r10                    /* nb = n / 8                 */
        movq    %r10, %r12

        .p2align 4
.Lblock_loop:
        /* --- pair 0 : indices k, k+1  -> xmm4 ----------------------- */
        vmovdqu (%rcx,%rax,8), %xmm1        /* [c0,c1]                    */
        vmovq   %xmm1, %r10                 /* r10 = c0                   */
        vmovhlps %xmm1, %xmm1, %xmm3        /* xmm3[0] = c1               */
        vmovq   %xmm3, %r11                 /* r11 = c1                   */
        vmovdqu (%r8,%rax,8), %xmm0         /* [v0,v1]                    */
        vmovsd  (%r9,%r10,8), %xmm2         /* xmm2[0] = x[c0]            */
        vmovhpd (%r9,%r11,8), %xmm2, %xmm2  /* xmm2[1] = x[c1]            */
        vmulpd  %xmm0, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm4, %xmm4

        /* --- pair 1 : indices k+2, k+3  -> xmm5 --------------------- */
        vmovdqu 16(%rcx,%rax,8), %xmm1
        vmovq   %xmm1, %r10
        vmovhlps %xmm1, %xmm1, %xmm3
        vmovq   %xmm3, %r11
        vmovdqu 16(%r8,%rax,8), %xmm0
        vmovsd  (%r9,%r10,8), %xmm2
        vmovhpd (%r9,%r11,8), %xmm2, %xmm2
        vmulpd  %xmm0, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm5, %xmm5

        /* --- pair 2 : indices k+4, k+5  -> xmm6 --------------------- */
        vmovdqu 32(%rcx,%rax,8), %xmm1
        vmovq   %xmm1, %r10
        vmovhlps %xmm1, %xmm1, %xmm3
        vmovq   %xmm3, %r11
        vmovdqu 32(%r8,%rax,8), %xmm0
        vmovsd  (%r9,%r10,8), %xmm2
        vmovhpd (%r9,%r11,8), %xmm2, %xmm2
        vmulpd  %xmm0, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm6, %xmm6

        /* --- pair 3 : indices k+6, k+7  -> xmm7 --------------------- */
        vmovdqu 48(%rcx,%rax,8), %xmm1
        vmovq   %xmm1, %r10
        vmovhlps %xmm1, %xmm1, %xmm3
        vmovq   %xmm3, %r11
        vmovdqu 48(%r8,%rax,8), %xmm0
        vmovsd  (%r9,%r10,8), %xmm2
        vmovhpd (%r9,%r11,8), %xmm2, %xmm2
        vmulpd  %xmm0, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm7, %xmm7

        addq    $8, %rax
        decq    %r12
        jnz     .Lblock_loop

        .p2align 4
.Ltail_pairs:
        leaq    2(%rax), %r12               /* next k for a pair          */
        cmpq    %rbx, %r12
        ja      .Ltail_scalar               /* fewer than 2 left          */
        vmovdqu (%rcx,%rax,8), %xmm1
        vmovq   %xmm1, %r10
        vmovhlps %xmm1, %xmm1, %xmm3
        vmovq   %xmm3, %r11
        vmovdqu (%r8,%rax,8), %xmm0
        vmovsd  (%r9,%r10,8), %xmm2
        vmovhpd (%r9,%r11,8), %xmm2, %xmm2
        vmulpd  %xmm0, %xmm2, %xmm2
        vaddpd  %xmm2, %xmm4, %xmm4
        movq    %r12, %rax
        jmp     .Ltail_pairs

.Ltail_scalar:
        cmpq    %rbx, %rax
        jae     .Lreduce                    /* row completely consumed    */
        movq    (%rcx,%rax,8), %r10
        vmovsd  (%r9,%r10,8), %xmm2
        vmulsd  (%r8,%rax,8), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4         /* accumulate in lane 0       */
        addq    $1, %rax
        jmp     .Ltail_scalar

.Lreduce:
        vaddpd  %xmm5, %xmm4, %xmm4         /* combine accumulators       */
        vaddpd  %xmm7, %xmm6, %xmm6
        vaddpd  %xmm6, %xmm4, %xmm4         /* xmm4 = [S0,S1]             */
        vmovhlps %xmm4, %xmm4, %xmm5        /* xmm5[0] = S1               */
        vaddsd  %xmm5, %xmm4, %xmm4         /* total   = S0+S1            */
        vmovsd  %xmm4, (%rdi)               /* y[i] = total               */
        addq    $8, %rdi
        cmpq    %rsi, %rdx                  /* more rows?                 */
        jb      .Lrow_loop

        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv
        .section .note.GNU-stack,"",@progbits
