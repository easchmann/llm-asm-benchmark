/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
 *   D[i][l]   = beta  * D[i][l] + sum_j tmp[i][j] * C[j][l]
 *
 * All matrices are row-major, none overlap, all sizes >= 1.
 * AVX 256-bit vectors, plain multiply + add (no FMA), scalar tails for
 * row lengths that are not a multiple of 4.
 */

        .text
        .p2align 5
        .globl  mm2
        .type   mm2, @function
mm2:
        /* Register arguments:                            *
         *   rdi=ni, rsi=nj, rdx=nk, rcx=nl               *
         *   xmm0=alpha, xmm1=beta                        *
         *   r8=tmp, r9=A                                 *
         * Stack arguments on entry: 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D.
         * After 48 bytes of pushes they are at 56/64/72(%rsp).      */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    56(%rsp), %r10                  /* B */
        movq    64(%rsp), %r11                  /* C */
        movq    72(%rsp), %r12                  /* D */

        vbroadcastsd %xmm1, %ymm3               /* ymm3 = beta,beta,beta,beta */

        /* ========================================================
           Phase 1: tmp = alpha * (A * B)
             r13 = &tmp[i][0]  (advances by 8*nj)
             r14 = &A[i][0]    (advances by 8*nk)
             r15 = &B[k][0]    (advances by 8*nj)
             rbx = i, rbp = k, rax = j, r9 = nj & -4
           ======================================================== */
        movq    %r8, %r13                       /* row pointer of tmp */
        movq    %r9, %r14                       /* row pointer of A   */
        movq    %rsi, %r9
        andq    $-4, %r9                        /* r9 = nj & -4       */

        xorq    %rbx, %rbx                      /* i = 0 */
.L1_rows:
        /* ---- zero row i of tmp (scratch space) ---- */
        vxorpd  %ymm4, %ymm4, %ymm4
        xorq    %rax, %rax                      /* j = 0 */
        testq   %r9, %r9
        jz      .L1_ztail
.L1_zvec:
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L1_zvec
.L1_ztail:
        cmpq    %rsi, %rax
        jae     .L1_zdone
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .L1_ztail
.L1_zdone:

        /* ---- for k = 0 .. nk-1 ---- */
        movq    %r10, %r15                      /* row pointer of B */
        xorq    %rbp, %rbp                      /* k = 0 */
.L1_k:
        cmpq    %rdx, %rbp
        jae     .L1_kdone

        vmovsd  (%r14,%rbp,8), %xmm6            /* A[i][k]          */
        vmulsd  %xmm0, %xmm6, %xmm6             /* alpha * A[i][k]  */
        vbroadcastsd %xmm6, %ymm2

        /* vector part over j */
        xorq    %rax, %rax
        testq   %r9, %r9
        jz      .L1_jtail
.L1_jvec:
        vmovupd (%r15,%rax,8), %ymm4            /* B[k][j..j+3]   */
        vmovupd (%r13,%rax,8), %ymm5            /* tmp[i][j..j+3] */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r13,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L1_jvec
.L1_jtail:
        cmpq    %rsi, %rax
        jae     .L1_jdone
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%r13,%rax,8), %xmm4, %xmm5
        vmovsd  %xmm5, (%r13,%rax,8)
        incq    %rax
        jmp     .L1_jtail
.L1_jdone:

        incq    %rbp
        leaq    (%r15,%rsi,8), %r15             /* next row of B */
        jmp     .L1_k
.L1_kdone:

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13             /* next row of tmp */
        leaq    (%r14,%rdx,8), %r14             /* next row of A   */
        cmpq    %rdi, %rbx
        jb      .L1_rows

        /* ========================================================
           Phase 2: D = beta * D + tmp * C
             r13 = &tmp[i][0]  (advances by 8*nj)
             r14 = &D[i][0]    (advances by 8*nl)
             r15 = &C[j][0]    (advances by 8*nl)
             rbx = i, rbp = j, rax = l, r9 = nl & -4
           ======================================================== */
        movq    %rcx, %r9
        andq    $-4, %r9                        /* r9 = nl & -4 */

        movq    %r8, %r13                       /* row pointer of tmp */
        movq    %r12, %r14                      /* row pointer of D   */

        xorq    %rbx, %rbx                      /* i = 0 */
.L2_rows:
        /* ---- scale row i of D by beta ---- */
        xorq    %rax, %rax
        testq   %r9, %r9
        jz      .L2_stail
.L2_svec:
        vmovupd (%r14,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L2_svec
.L2_stail:
        cmpq    %rcx, %rax
        jae     .L2_sdone
        vmovsd  (%r14,%rax,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        jmp     .L2_stail
.L2_sdone:

        /* ---- for j = 0 .. nj-1 ---- */
        movq    %r11, %r15                      /* row pointer of C */
        xorq    %rbp, %rbp                      /* j = 0 */
.L2_j:
        cmpq    %rsi, %rbp
        jae     .L2_jdone

        vmovsd  (%r13,%rbp,8), %xmm6            /* tmp[i][j] */
        vbroadcastsd %xmm6, %ymm2

        /* vector part over l */
        xorq    %rax, %rax
        testq   %r9, %r9
        jz      .L2_ltail
.L2_lvec:
        vmovupd (%r15,%rax,8), %ymm4            /* C[j][l..l+3] */
        vmovupd (%r14,%rax,8), %ymm5            /* D[i][l..l+3] */
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%r14,%rax,8)
        addq    $4, %rax
        cmpq    %r9, %rax
        jb      .L2_lvec
.L2_ltail:
        cmpq    %rcx, %rax
        jae     .L2_ldone
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vaddsd  (%r14,%rax,8), %xmm4, %xmm5
        vmovsd  %xmm5, (%r14,%rax,8)
        incq    %rax
        jmp     .L2_ltail
.L2_ldone:

        incq    %rbp
        leaq    (%r15,%rcx,8), %r15             /* next row of C */
        jmp     .L2_j
.L2_jdone:

        incq    %rbx
        leaq    (%r13,%rsi,8), %r13             /* next row of tmp */
        leaq    (%r14,%rcx,8), %r14             /* next row of D   */
        cmpq    %rdi, %rbx
        jb      .L2_rows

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
