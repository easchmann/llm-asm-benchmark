/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * tmp = alpha * A * B          (ni x nj)
 * D   = beta  * D + tmp * C    (ni x nl)
 *
 * x86-64 System V, GNU as / AT&T syntax, AVX/AVX2 only.
 */

        .text
        .globl  mm2
        .type   mm2, @function
        .p2align 5
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 48 bytes pushed:
         * B  -> 56(%rsp),  C -> 64(%rsp),  D -> 72(%rsp) */

        movq    56(%rsp), %r10          /* r10 = B */
        movq    64(%rsp), %r11          /* r11 = C */
        movq    72(%rsp), %r12          /* r12 = D */

        movq    %r9, %r14               /* r14 = A */
        movq    %rsi, %r9
        andq    $-4, %r9                /* r9 = nj & ~3 (vector trip count) */

        xorl    %ebx, %ebx              /* i = 0 */
        movq    %r8, %r13               /* r13 = &tmp[i][0] */

        /* ---------------------------------------------------------
         * Phase 1:  tmp = alpha * A * B
         * --------------------------------------------------------- */
.Lrow1:
        cmpq    %rdi, %rbx              /* i >= ni ? */
        jae     .Lphase2

        /* zero the row tmp[i][*] */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax
        cmpq    %r9, %rax
        jae     .Lzscal
.Lzvec:
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lzvec
.Lzscal:
        cmpq    %rsi, %rax
        jae     .Lzdone
.Lzscal_loop:
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Lzscal_loop
.Lzdone:

        xorl    %ebp, %ebp              /* k = 0 */
        movq    %r10, %r15              /* r15 = &B[k][0] */
.Lk:
        cmpq    %rdx, %rbp              /* k >= nk ? */
        jae     .Lkdone

        vmulsd  (%r14,%rbp,8), %xmm0, %xmm2   /* s = alpha * A[i][k] */
        vbroadcastsd %xmm2, %ymm2             /* broadcast s */

        xorl    %eax, %eax
        cmpq    %r9, %rax
        jae     .Ljscal
.Ljvec:
        vmovupd (%r15,%rax,8), %ymm5           /* B[k][j .. j+3] */
        vmulpd  %ymm2, %ymm5, %ymm5           /* s * B[k][j ..]  */
        vaddpd  (%r13,%rax,8), %ymm5, %ymm5   /* + tmp[i][j ..]  */
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Ljvec
.Ljscal:
        cmpq    %rsi, %rax
        jae     .Ljdone
.Ljscal_loop:
        vmovsd  (%r15,%rax,8), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5            /* xmm2 = low lane of ymm2 */
        vaddsd  (%r13,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jb      .Ljscal_loop
.Ljdone:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15            /* B row += nj */
        jmp     .Lk
.Lkdone:
        incq    %rbx
        leaq    (%r13,%rsi,8), %r13            /* tmp row += nj */
        leaq    (%r14,%rdx,8), %r14            /* A row   += nk */
        jmp     .Lrow1

        /* ---------------------------------------------------------
         * Phase 2:  D = beta * D + tmp * C
         * --------------------------------------------------------- */
.Lphase2:
        movq    %rcx, %r9
        andq    $-4, %r9                /* r9 = nl & ~3 (vector trip count) */
        vbroadcastsd %xmm1, %ymm3       /* beta broadcast */

        xorl    %ebx, %ebx              /* i = 0 */
        movq    %r8, %r13               /* r13 = &tmp[i][0] */
        movq    %r12, %r14              /* r14 = &D[i][0] */

.Lp2row:
        cmpq    %rdi, %rbx              /* i >= ni ? */
        jae     .Ldone

        /* D[i][*] *= beta */
        xorl    %eax, %eax
        cmpq    %r9, %rax
        jae     .Lp2bscal
.Lp2bvec:
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lp2bvec
.Lp2bscal:
        cmpq    %rcx, %rax
        jae     .Lp2bdone
.Lp2bscal_loop:
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lp2bscal_loop
.Lp2bdone:

        xorl    %ebp, %ebp              /* j = 0 */
        movq    %r11, %r15              /* r15 = &C[j][0] */
.Lp2j:
        cmpq    %rsi, %rbp              /* j >= nj ? */
        jae     .Lp2rowdone

        vbroadcastsd (%r13,%rbp,8), %ymm2      /* t = tmp[i][j] */

        xorl    %eax, %eax
        cmpq    %r9, %rax
        jae     .Lp2lscal
.Lp2lvec:
        vmovupd (%r15,%rax,8), %ymm5           /* C[j][l .. l+3] */
        vmulpd  %ymm2, %ymm5, %ymm5            /* t * C[j][l ..] */
        vaddpd  (%r14,%rax,8), %ymm5, %ymm5    /* + D[i][l ..]   */
        vmovupd %ymm5, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .Lp2lvec
.Lp2lscal:
        cmpq    %rcx, %rax
        jae     .Lp2ldone
.Lp2lscal_loop:
        vmovsd  (%r15,%rax,8), %xmm5
        vmulsd  %xmm2, %xmm5, %xmm5            /* xmm2 = low lane of ymm2 */
        vaddsd  (%r14,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        incq    %rax
        cmpq    %rcx, %rax
        jb      .Lp2lscal_loop
.Lp2ldone:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15            /* C row += nl */
        jmp     .Lp2j
.Lp2rowdone:
        incq    %rbx
        leaq    (%r13,%rsi,8), %r13            /* tmp row += nj */
        leaq    (%r14,%rcx,8), %r14            /* D row   += nl */
        jmp     .Lp2row

        /* --------------------------------------------------------- */
.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
