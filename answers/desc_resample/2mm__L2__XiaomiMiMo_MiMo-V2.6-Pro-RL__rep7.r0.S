/*
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D)
 *
 *      D   = alpha * A * B * C + beta * D
 *      tmp = alpha * A * B            (scratch, ni x nj, contents not checked)
 *
 *  A : ni x nk,  B : nk x nj,  C : nj x nl,  D : ni x nl,  tmp : ni x nj
 *  Every matrix is stored row major.
 *
 *  GNU assembler, AT&T syntax, x86-64 System V ABI, AVX2 (4 doubles / ymm).
 *
 *  Strategy:
 *
 *    step 1:  tmp = alpha * (A*B)
 *        for every row i, for every 16 column block j0 of B:
 *            acc0..acc3 = sum_k A[i][k] * B[k][j0..j0+16)
 *            (inner loop over k, four ymm accumulators)
 *            tmp[i][j0..j0+16) = alpha * acc
 *
 *    step 2:  D = beta * D + tmp * C
 *        for every row i, for every 16 column block l0 of C:
 *            acc0..acc3 = sum_j tmp[i][j] * C[j][l0..l0+16)
 *            D[i][l0..l0+16) = beta * D[i][l0..l0+16) + acc
 *
 *    Column tails shorter than 16 use the very same kernels with
 *    vmaskmovpd loads/stores, so memory outside of the matrices is never
 *    touched, no matter what the runtime sizes are.
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $96, %rsp

        /*
         *  stack frame:
         *      0(%rsp)   mask for the nj column tail   (32 bytes)
         *     32(%rsp)   mask for the nl column tail   (32 bytes)
         *     64(%rsp)   alpha
         *     72(%rsp)   beta
         */
        movsd   %xmm0, 64(%rsp)                 /* alpha */
        movsd   %xmm1, 72(%rsp)                 /* beta  */

        movq    %rdi, %r15                      /* ni  */
        movq    %rsi, %r14                      /* nj  */
        movq    %rdx, %r13                      /* nk  */
        movq    %rcx, %r12                      /* nl  */
        movq    %r8,  %rbp                      /* tmp */
        movq    %r9,  %rbx                      /* A   */

        /* 7th - 9th parameter arrived on the stack */
        movq    152(%rsp), %r8                  /* B */
        movq    160(%rsp), %r9                  /* C */
        movq    168(%rsp), %r10                 /* D */

        /* ---------- build the two "first n lanes set" masks ---------- */
        movq    %r14, %rax
        andq    $15, %rax                       /* nj & 15 */
        leaq    0(%rsp), %rdi
        xorl    %ecx, %ecx
1:      cmpq    %rcx, %rax
        jbe     2f
        movq    $-1, (%rdi,%rcx,8)
        jmp     3f
2:      movq    $0, (%rdi,%rcx,8)
3:      incq    %rcx
        cmpq    $8, %rcx
        jb      1b

        movq    %r12, %rax
        andq    $15, %rax                       /* nl & 15 */
        leaq    32(%rsp), %rdi
        xorl    %ecx, %ecx
1:      cmpq    %rcx, %rax
        jbe     2f
        movq    $-1, (%rdi,%rcx,8)
        jmp     3f
2:      movq    $0, (%rdi,%rcx,8)
3:      incq    %rcx
        cmpq    $8, %rcx
        jb      1b

/*
 *  BLK_TMP (mask)
 *      tmp[i][j0..j0+16) = alpha * sum_k A[i][k] * B[k][j0..j0+16)
 *      in : %rax = &A[i][0], %rdi = &tmp[i][0], %rdx = j0
 *      out: 16 entries of row i of tmp written
 *      clobbers %rcx, %r11, %ymm0..%ymm8 (the mask register is read only)
 */
        .macro  BLK_TMP M
        leaq    (%r8,%rdx,8), %r11              /* b = &B[0][j0] */
        xorl    %ecx, %ecx                      /* k = 0 */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
1:                                              /* ---- k loop ---- */
        vbroadcastsd (%rax,%rcx,8), %ymm6       /* r = A[i][k] */
        .ifnb <\M>
        vmaskmovpd 0(%r11), \M, %ymm5
        vmaskmovpd 32(%r11), \M, %ymm4
        vmaskmovpd 64(%r11), \M, %ymm7
        vmaskmovpd 96(%r11), \M, %ymm8
        .else
        vmovupd 0(%r11), %ymm5
        vmovupd 32(%r11), %ymm4
        vmovupd 64(%r11), %ymm7
        vmovupd 96(%r11), %ymm8
        .endif
        vmulpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm6, %ymm7, %ymm7
        vmulpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        leaq    (%r11,%r14,8), %r11             /* b += nj (next row of B) */
        incq    %rcx
        cmpq    %r13, %rcx
        jb      1b
        /* ---- scale with alpha and store ---- */
        leaq    (%rdi,%rdx,8), %rcx             /* &tmp[i][j0] */
        vbroadcastsd 64(%rsp), %ymm6            /* alpha */
        vmulpd  %ymm6, %ymm0, %ymm0
        vmulpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm3, %ymm3
        .ifnb <\M>
        vmaskmovpd %ymm0, \M, 0(%rcx)
        vmaskmovpd %ymm1, \M, 32(%rcx)
        vmaskmovpd %ymm2, \M, 64(%rcx)
        vmaskmovpd %ymm3, \M, 96(%rcx)
        .else
        vmovupd %ymm0, 0(%rcx)
        vmovupd %ymm1, 32(%rcx)
        vmovupd %ymm2, 64(%rcx)
        vmovupd %ymm3, 96(%rcx)
        .endif
        .endm

/*
 *  BLK_D (mask)
 *      D[i][l0..l0+16) = beta * D[i][l0..l0+16)
 *                        + sum_j tmp[i][j] * C[j][l0..l0+16)
 *      in : %rax = &tmp[i][0], %rbx = &D[i][0], %rdx = l0
 *      clobbers %rcx, %r11, %rdi, %ymm0..%ymm8
 */
        .macro  BLK_D M
        leaq    (%r9,%rdx,8), %r11              /* c = &C[0][l0] */
        leaq    (%rbx,%rdx,8), %rdi             /* d = &D[i][l0] */
        xorl    %ecx, %ecx                      /* j = 0 */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
1:                                              /* ---- j loop ---- */
        vbroadcastsd (%rax,%rcx,8), %ymm6       /* r = tmp[i][j] */
        .ifnb <\M>
        vmaskmovpd 0(%r11), \M, %ymm5
        vmaskmovpd 32(%r11), \M, %ymm4
        vmaskmovpd 64(%r11), \M, %ymm7
        vmaskmovpd 96(%r11), \M, %ymm8
        .else
        vmovupd 0(%r11), %ymm5
        vmovupd 32(%r11), %ymm4
        vmovupd 64(%r11), %ymm7
        vmovupd 96(%r11), %ymm8
        .endif
        vmulpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm6, %ymm7, %ymm7
        vmulpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        leaq    (%r11,%r12,8), %r11             /* c += nl (next row of C) */
        incq    %rcx
        cmpq    %r14, %rcx
        jb      1b
        /* ---- acc += beta * D[i][l0..l0+16) ---- */
        vbroadcastsd 72(%rsp), %ymm6            /* beta */
        .ifnb <\M>
        vmaskmovpd 0(%rdi), \M, %ymm5
        vmaskmovpd 32(%rdi), \M, %ymm4
        vmaskmovpd 64(%rdi), \M, %ymm7
        vmaskmovpd 96(%rdi), \M, %ymm8
        .else
        vmovupd 0(%rdi), %ymm5
        vmovupd 32(%rdi), %ymm4
        vmovupd 64(%rdi), %ymm7
        vmovupd 96(%rdi), %ymm8
        .endif
        vmulpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm6, %ymm7, %ymm7
        vmulpd  %ymm6, %ymm8, %ymm8
        vaddpd  %ymm5, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm7, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm3, %ymm3
        .ifnb <\M>
        vmaskmovpd %ymm0, \M, 0(%rdi)
        vmaskmovpd %ymm1, \M, 32(%rdi)
        vmaskmovpd %ymm2, \M, 64(%rdi)
        vmaskmovpd %ymm3, \M, 96(%rdi)
        .else
        vmovupd %ymm0, 0(%rdi)
        vmovupd %ymm1, 32(%rdi)
        vmovupd %ymm2, 64(%rdi)
        vmovupd %ymm3, 96(%rdi)
        .endif
        .endm

/* =================================================================== */
        /* ---------- step 1:  tmp = alpha * (A * B) ---------- */
        xorl    %esi, %esi                      /* i = 0 */
.Li1:
        movq    %rsi, %rax
        imulq   %r13, %rax                      /* i * nk */
        leaq    (%rbx,%rax,8), %rax             /* &A[i][0] */
        movq    %rsi, %rdi
        imulq   %r14, %rdi                      /* i * nj */
        leaq    (%rbp,%rdi,8), %rdi             /* &tmp[i][0] */

        xorl    %edx, %edx                      /* j0 = 0 */
.Lj1:
        movq    %r14, %rcx
        subq    %rdx, %rcx                      /* columns left in the row */
        cmpq    $16, %rcx
        jb      .Lj1_tail

        BLK_TMP                                 /* full 16 column block */
        addq    $16, %rdx
        cmpq    %r14, %rdx
        jb      .Lj1
        jmp     .Li1_next

.Lj1_tail:                                      /* 1..15 ragged columns */
        testq   %rcx, %rcx
        jz      .Li1_next
        vmovdqu 0(%rsp), %ymm9                  /* nj tail mask */
        BLK_TMP %ymm9

.Li1_next:
        incq    %rsi
        cmpq    %r15, %rsi
        jb      .Li1

        /* ---------- step 2:  D = beta * D + tmp * C ---------- */
        xorl    %esi, %esi                      /* i = 0 */
.Li2:
        movq    %rsi, %rax
        imulq   %r14, %rax                      /* i * nj */
        leaq    (%rbp,%rax,8), %rax             /* &tmp[i][0] */
        movq    %rsi, %rbx
        imulq   %r12, %rbx                      /* i * nl */
        leaq    (%r10,%rbx,8), %rbx             /* &D[i][0] */

        xorl    %edx, %edx                      /* l0 = 0 */
.Ll2:
        movq    %r12, %rcx
        subq    %rdx, %rcx                      /* columns left in the row */
        cmpq    $16, %rcx
        jb      .Ll2_tail

        BLK_D                                   /* full 16 column block */
        addq    $16, %rdx
        cmpq    %r12, %rdx
        jb      .Ll2
        jmp     .Li2_next

.Ll2_tail:                                      /* 1..15 ragged columns */
        testq   %rcx, %rcx
        jz      .Li2_next
        vmovdqu 32(%rsp), %ymm9                 /* nl tail mask */
        BLK_D %ymm9

.Li2_next:
        incq    %rsi
        cmpq    %r15, %rsi
        jb      .Li2

        /* ---------- epilogue ---------- */
        vzeroupper
        addq    $96, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
