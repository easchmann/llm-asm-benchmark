/* spmv: sparse matrix-vector product for a matrix in CSR storage.
 *
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * Calling convention (System V AMD64):
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,      y is the 7th argument on the stack.
 *
 * Only AVX (128/256 bit) instructions are used, no external calls.
 */

        .text
        .globl  spmv
        .type   spmv, @function
        .p2align 5
spmv:
        /* rdi = nrows, rdx = rowptr, rcx = col, r8 = val, r9 = x,
           y is at 8(%rsp)                               */
        pushq   %r12                      /* we use r12/r13, keep ABI       */
        pushq   %r13
        movq    24(%rsp), %r12            /* r12 = y (running pointer)      */
        movq    %rdi, %r13                /* r13 = rows remaining           */
        movq    %rdx, %rsi                /* rsi = rowptr (running)         */
        /* rcx = col[], r8 = val[], r9 = x[] unchanged                      */

        .p2align 4
.Lrow:
        movq    (%rsi), %rax              /* k    = rowptr[i]               */
        movq    8(%rsi), %rdi             /* kend = rowptr[i+1]             */
        addq    $8, %rsi                  /* prepare for the next row       */

        vxorpd  %ymm0, %ymm0, %ymm0       /* lane accumulators              */
        vxorpd  %ymm1, %ymm1, %ymm1

        movq    %rdi, %r10
        subq    %rax, %r10
        shrq    $3, %r10                  /* full 8 element chunks          */
        je      .Ltail

        .p2align 4
.Lhead: /* processes 8 non zeros per iteration: k .. k+7 */
        /* elements k+0 .. k+3  (gathered into ymm8)                        */
        movq      (%rcx,%rax,8),  %r11    /* col[k]                         */
        movq     8(%rcx,%rax,8),  %rdx    /* col[k+1]                       */
        vmovsd   (%r9,%r11,8),    %xmm8   /* x[col[k]]                      */
        vmovsd   (%r9,%rdx,8),    %xmm9   /* x[col[k+1]]                    */
        vunpcklpd %xmm9, %xmm8,   %xmm8   /* [x0,x1]                        */
        movq    16(%rcx,%rax,8),  %r11
        movq    24(%rcx,%rax,8),  %rdx
        vmovsd  (%r9,%r11,8),     %xmm9
        vmovsd  (%r9,%rdx,8),     %xmm10
        vunpcklpd %xmm10, %xmm9,  %xmm9   /* [x2,x3]                        */
        vinsertf128 $1, %xmm9, %ymm8, %ymm8 /* [x0,x1,x2,x3]                */
        vmovupd (%r8,%rax,8),     %ymm10  /* [v0,v1,v2,v3]                  */
        vmulpd  %ymm10, %ymm8,    %ymm8
        vaddpd  %ymm8, %ymm0,     %ymm0

        /* elements k+4 .. k+7  (gathered into ymm8)                        */
        movq    32(%rcx,%rax,8),  %r11
        movq    40(%rcx,%rax,8),  %rdx
        vmovsd  (%r9,%r11,8),     %xmm8
        vmovsd  (%r9,%rdx,8),     %xmm9
        vunpcklpd %xmm9, %xmm8,   %xmm8
        movq    48(%rcx,%rax,8),  %r11
        movq    56(%rcx,%rax,8),  %rdx
        vmovsd  (%r9,%r11,8),     %xmm9
        vmovsd  (%r9,%rdx,8),     %xmm10
        vunpcklpd %xmm10, %xmm9,  %xmm9
        vinsertf128 $1, %xmm9, %ymm8, %ymm8
        vmovupd 32(%r8,%rax,8),   %ymm10  /* [v4,v5,v6,v7]                  */
        vmulpd  %ymm10, %ymm8,    %ymm8
        vaddpd  %ymm8, %ymm1,     %ymm1

        addq    $8, %rax
        decq    %r10
        jnz     .Lhead

.Ltail: /* 0 .. 7 elements left in the row                                  */
        movq    %rdi, %r10
        subq    %rax, %r10
        shrq    $1, %r10                  /* complete pairs left            */
        je      .Ltail1
.Ltailpair:
        movq      (%rcx,%rax,8), %r11
        movq      8(%rcx,%rax,8), %rdx
        vmovsd    (%r9,%r11,8),  %xmm8
        vmovsd    (%r9,%rdx,8),  %xmm9
        vmovupd   (%r8,%rax,8),  %xmm10
        vunpcklpd %xmm9, %xmm8,  %xmm8
        vmulpd    %xmm10, %xmm8, %xmm8
        vaddpd    %xmm8, %xmm0,  %xmm0     /* accumulated in ymm0 lanes     */
        addq    $2, %rax
        decq    %r10
        jnz     .Ltailpair
.Ltail1:                                    /* at most one element left      */
        cmpq    %rdi, %rax
        je      .Lsum
        movq    (%rcx,%rax,8), %r11
        vmovsd  (%r8,%rax,8),  %xmm8
        vmovsd  (%r9,%r11,8),  %xmm9
        vmulsd  %xmm8, %xmm9,  %xmm8
        vaddsd  %xmm8, %xmm0,  %xmm0
.Lsum:  /* horizontal sum of the lanes and store y[i]                        */
        vaddpd        %ymm1, %ymm0, %ymm0
        vextractf128  $1, %ymm0, %xmm1
        vaddpd        %xmm1, %xmm0, %xmm0
        vunpckhpd     %xmm0, %xmm0, %xmm1
        vaddsd        %xmm1, %xmm0, %xmm0
        vmovsd        %xmm0, (%r12)
        addq    $8, %r12
        decq    %r13
        jnz     .Lrow

        popq    %r13
        popq    %r12
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
