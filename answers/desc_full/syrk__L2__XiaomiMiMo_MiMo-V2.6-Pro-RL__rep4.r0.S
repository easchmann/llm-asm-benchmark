/*
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A);
 *
 * C = alpha * A * A^T + beta * C   (lower triangle of C, j <= i, only)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Method: for every row i, compute the dots  A[i] . A[j]  for all j <= i
 * with 4-wide AVX/AVX2 vector loops (rows are processed 4 at a time to share
 * the streamed A[i] data), then store  C[i][j] = alpha*dot + beta*C[i][j].
 *
 * Register usage inside the loops:
 *   rdi = n            rsi = m            r11 = m & ~7
 *   rcx = A base       rdx = group counter (rows processed 4 at a time)
 *   r8  = i            r9  = leftover row counter
 *   r12 = &A[i][0]     r13 = &C[i][0]
 *   r14..rbp = &A[j..j+k][0]   rax = &C[i][j]   r10 = k
 *   ymm12 = alpha (broadcast)  ymm13 = beta (broadcast)
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd %xmm0, %ymm12          /* alpha in all lanes */
        vbroadcastsd %xmm1, %ymm13          /* beta  in all lanes */

        movq    %rsi, %r11
        andq    $-8, %r11                   /* m8 = m & ~7 */

        movq    %rcx, %r12                  /* A_i = &A[i][0] */
        movq    %rdx, %r13                  /* C_i = &C[i][0] */
        xorl    %r8d, %r8d                  /* i = 0 */

/* ------------------------- row loop -------------------------------- */
.Li:
        movq    %r8, %rax
        incq    %rax                        /* rax = i+1 = #rows to touch */
        movq    %rax, %rdx
        shrq    $2, %rdx                    /* rdx = #groups of 4 rows */
        andq    $3, %rax                    /* rax = leftover rows (0..3) */
        movq    %rax, %r9
        movq    %r13, %rax                  /* rax = &C[i][j] */
        movq    %rcx, %r14                  /* r14 = &A[j][0] */

        testq   %rdx, %rdx
        jz      .Lrem

/* --------------- 4 rows at a time: A[i] . A[j..j+3] ---------------- */
.Lgroup:
        leaq    (%r14,%rsi,8), %r15         /* A[j+1] */
        leaq    (%r15,%rsi,8), %rbx         /* A[j+2] */
        leaq    (%rbx,%rsi,8), %rbp         /* A[j+3] */

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        xorl    %r10d, %r10d                /* k = 0 */
        testq   %r11, %r11
        jz      .Lg_tail

        .p2align 4
.Lg_vec:
        vmovupd (%r12,%r10,8), %ymm8        /* A[i][k..k+3] */
        vmovupd 32(%r12,%r10,8), %ymm9      /* A[i][k+4..k+7] */

        vmovupd (%r14,%r10,8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm0, %ymm0
        vmovupd 32(%r14,%r10,8), %ymm10
        vmulpd  %ymm9, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm4, %ymm4

        vmovupd (%r15,%r10,8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm1, %ymm1
        vmovupd 32(%r15,%r10,8), %ymm10
        vmulpd  %ymm9, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm5, %ymm5

        vmovupd (%rbx,%r10,8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmovupd 32(%rbx,%r10,8), %ymm10
        vmulpd  %ymm9, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm6, %ymm6

        vmovupd (%rbp,%r10,8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm3, %ymm3
        vmovupd 32(%rbp,%r10,8), %ymm10
        vmulpd  %ymm9, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm7, %ymm7

        addq    $8, %r10
        cmpq    %r11, %r10
        jb      .Lg_vec

/* scalar leftovers of the 4-row kernel (m % 8 elements) */
.Lg_tail:
        vxorpd  %xmm8, %xmm8, %xmm8
        vxorpd  %xmm9, %xmm9, %xmm9
        vxorpd  %xmm10, %xmm10, %xmm10
        vxorpd  %xmm11, %xmm11, %xmm11
        cmpq    %rsi, %r10
        jae     .Lg_reduce

.Lg_scal:
        vmovsd  (%r12,%r10,8), %xmm14
        vmovsd  (%r14,%r10,8), %xmm15
        vmulsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm8, %xmm8
        vmovsd  (%r15,%r10,8), %xmm15
        vmulsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm9, %xmm9
        vmovsd  (%rbx,%r10,8), %xmm15
        vmulsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm10, %xmm10
        vmovsd  (%rbp,%r10,8), %xmm15
        vmulsd  %xmm14, %xmm15, %xmm15
        vaddsd  %xmm15, %xmm11, %xmm11
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Lg_scal

/* reduce 8 accumulators to 4 packed dot products, add scalar leftovers */
.Lg_reduce:
        vaddpd  %ymm4, %ymm0, %ymm0         /* row j   lane sums */
        vaddpd  %ymm5, %ymm1, %ymm1         /* row j+1 */
        vaddpd  %ymm6, %ymm2, %ymm2         /* row j+2 */
        vaddpd  %ymm7, %ymm3, %ymm3         /* row j+3 */

        vextractf128 $1, %ymm0, %xmm4
        vextractf128 $1, %ymm1, %xmm5
        vextractf128 $1, %ymm2, %xmm6
        vextractf128 $1, %ymm3, %xmm7
        vaddpd  %xmm4, %xmm0, %xmm0
        vaddpd  %xmm5, %xmm1, %xmm1
        vaddpd  %xmm6, %xmm2, %xmm2
        vaddpd  %xmm7, %xmm3, %xmm3

        vunpcklpd %xmm1, %xmm0, %xmm4       /* [j.lo , (j+1).lo] */
        vunpckhpd %xmm1, %xmm0, %xmm5       /* [j.hi , (j+1).hi] */
        vunpcklpd %xmm3, %xmm2, %xmm6
        vunpckhpd %xmm3, %xmm2, %xmm7
        vaddpd  %xmm5, %xmm4, %xmm4         /* [dot0, dot1] */
        vaddpd  %xmm7, %xmm6, %xmm6         /* [dot2, dot3] */
        vinsertf128 $1, %xmm6, %ymm4, %ymm4 /* [dot0, dot1, dot2, dot3] */

        vunpcklpd %xmm9, %xmm8, %xmm8       /* scalar leftovers */
        vunpcklpd %xmm11, %xmm10, %xmm10
        vinsertf128 $1, %xmm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4

        /* C[i][j..j+3] = alpha*dot + beta*C[i][j..j+3] */
        vmulpd  %ymm12, %ymm4, %ymm4
        vmovupd (%rax), %ymm5
        vmulpd  %ymm13, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rax)

        addq    $32, %rax                   /* next column of C */
        leaq    (%rbp,%rsi,8), %r14         /* next group of A rows */
        decq    %rdx
        jnz     .Lgroup

/* ------------------ remaining rows (1..3) -------------------------- */
.Lrem:
        testq   %r9, %r9
        jz      .Lnext

.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xorl    %r10d, %r10d
        testq   %r11, %r11
        jz      .Lr_tail

        .p2align 4
.Lr_vec:
        vmovupd (%r14,%r10,8), %ymm2
        vmovupd (%r12,%r10,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r14,%r10,8), %ymm2
        vmovupd 32(%r12,%r10,8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        addq    $8, %r10
        cmpq    %r11, %r10
        jb      .Lr_vec

.Lr_tail:
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm4
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm2
        vaddpd  %xmm2, %xmm4, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4         /* sum in both lanes */
        cmpq    %rsi, %r10
        jae     .Lr_upd

.Lr_scal:
        vmovsd  (%r14,%r10,8), %xmm2
        vmovsd  (%r12,%r10,8), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm4, %xmm4
        incq    %r10
        cmpq    %rsi, %r10
        jb      .Lr_scal

.Lr_upd:
        vmulsd  %xmm12, %xmm4, %xmm4        /* alpha * dot */
        vmovsd  (%rax), %xmm5
        vmulsd  %xmm13, %xmm5, %xmm5        /* beta * C[i][j] */
        vaddsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%rax)

        addq    $8, %rax
        leaq    (%r14,%rsi,8), %r14         /* next row of A */
        decq    %r9
        jnz     .Lrow

/* --------------------- next row of the result ---------------------- */
.Lnext:
        leaq    (%r12,%rsi,8), %r12         /* A_i += rowsize */
        leaq    (%r13,%rdi,8), %r13         /* C_i += n */
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Li

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
