/*
 * mm2(long ni, long nj, long nk, long nl,
 *     double alpha, double beta,
 *     double *tmp, const double *A, const double *B,
 *     const double *C, double *D)
 *
 *      tmp = alpha * (A*B)          (ni x nk)*(nk x nj) -> ni x nj
 *      D   = beta * D + (tmp*C)     (ni x nj)*(nj x nl) -> ni x nl
 *
 *  All matrices are row-major.  x86-64, System V AMD64 ABI, GNU assembler
 *  (AT&T syntax).  Only SSE2/AVX/AVX2 (no FMA, no AVX-512) instructions are
 *  used, and no external function is called.
 *
 *  Register map (after the prologue):
 *        r12 = ni      r13 = nj      r14 = nk      rbx = nl
 *        r8  = tmp     r9  = A
 *        0(%rsp) = alpha   8(%rsp) = beta
 *        104(%rsp) = B     112(%rsp) = C    120(%rsp) = D
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $48, %rsp

        vmovsd  %xmm0, (%rsp)              /* alpha */
        vmovsd  %xmm1, 8(%rsp)             /* beta  */
        mov     %rdi, %r12                 /* ni */
        mov     %rsi, %r13                 /* nj */
        mov     %rdx, %r14                 /* nk */
        mov     %rcx, %rbx                 /* nl */

/* =====================================================================
 *  Phase 1 :  tmp = alpha * A * B
 *     rows of tmp are processed 4 at a time, columns 8 at a time,
 *     the k-loop (over nk) is the innermost loop.
 * ===================================================================== */

        xor     %r15, %r15                 /* i0 = 0 */
        .p2align 4
.L1_i:
        lea     4(%r15), %r11
        cmp     %r12, %r11
        ja      .L1_rows_tail              /* fewer than 4 rows left */
        xor     %rbp, %rbp                 /* jb = 0 */
        .p2align 4

.L1_j8:
        lea     8(%rbp), %r11
        cmp     %r13, %r11
        ja      .L1_j4                     /* fewer than 8 cols left */

        /* ---- kernel: 4 rows x 8 cols ---- */
        mov     %r15, %rax
        imul    %r14, %rax                 /* i0*nk */
        lea     (%r9,%rax,8), %rax         /* &A[i0][0] */
        lea     (%rax,%r14,8), %rcx        /* &A[i0+1][0] */
        lea     (%rcx,%r14,8), %rdx
        lea     (%rdx,%r14,8), %rsi
        mov     104(%rsp), %rdi
        lea     (%rdi,%rbp,8), %rdi        /* &B[0][jb] */
        mov     %r14, %r10                 /* k counter = nk */
        vxorpd  %ymm0,  %ymm0,  %ymm0
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15

        .p2align 4
.L1_k8:
        vmovupd          (%rdi), %ymm8      /* B[k][jb .. jb+3] */
        vmovupd       32(%rdi), %ymm9      /* B[k][jb+4 .. jb+7] */

        vbroadcastsd    (%rax), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0,  %ymm0
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm12, %ymm12

        vbroadcastsd    (%rcx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm1,  %ymm1
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm13, %ymm13

        vbroadcastsd    (%rdx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2,  %ymm2
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm14, %ymm14

        vbroadcastsd    (%rsi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3,  %ymm3
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm15, %ymm15

        add     $8, %rax
        add     $8, %rcx
        add     $8, %rdx
        add     $8, %rsi
        lea     (%rdi,%r13,8), %rdi        /* next row of B */
        dec     %r10
        jnz     .L1_k8

        /* scale by alpha and store into tmp */
        vbroadcastsd (%rsp), %ymm10
        vmulpd  %ymm10, %ymm0,  %ymm0
        vmulpd  %ymm10, %ymm1,  %ymm1
        vmulpd  %ymm10, %ymm2,  %ymm2
        vmulpd  %ymm10, %ymm3,  %ymm3
        vmulpd  %ymm10, %ymm12, %ymm12
        vmulpd  %ymm10, %ymm13, %ymm13
        vmulpd  %ymm10, %ymm14, %ymm14
        vmulpd  %ymm10, %ymm15, %ymm15

        mov     %r15, %r11
        imul    %r13, %r11                 /* i0*nj */
        add     %rbp, %r11                 /* + jb */
        lea     (%r8,%r11,8), %r11         /* &tmp[i0][jb] */
        vmovupd %ymm0,  (%r11)
        vmovupd %ymm12, 32(%r11)
        lea     (%r11,%r13,8), %r11
        vmovupd %ymm1,  (%r11)
        vmovupd %ymm13, 32(%r11)
        lea     (%r11,%r13,8), %r11
        vmovupd %ymm2,  (%r11)
        vmovupd %ymm14, 32(%r11)
        lea     (%r11,%r13,8), %r11
        vmovupd %ymm3,  (%r11)
        vmovupd %ymm15, 32(%r11)

        add     $8, %rbp
        jmp     .L1_j8

.L1_j4:
        lea     4(%rbp), %r11
        cmp     %r13, %r11
        ja      .L1_i_next                 /* fewer than 4 cols left */

        /* ---- kernel: 4 rows x 4 cols ---- */
        mov     %r15, %rax
        imul    %r14, %rax                 /* i0*nk */
        lea     (%r9,%rax,8), %rax
        lea     (%rax,%r14,8), %rcx
        lea     (%rcx,%r14,8), %rdx
        lea     (%rdx,%r14,8), %rsi
        mov     104(%rsp), %rdi
        lea     (%rdi,%rbp,8), %rdi
        mov     %r14, %r10
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        .p2align 4
.L1_k4:
        vmovupd        (%rdi), %ymm8
        vbroadcastsd   (%rax), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vbroadcastsd   (%rcx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1
        vbroadcastsd   (%rdx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vbroadcastsd   (%rsi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        add     $8, %rax
        add     $8, %rcx
        add     $8, %rdx
        add     $8, %rsi
        lea     (%rdi,%r13,8), %rdi
        dec     %r10
        jnz     .L1_k4

        vbroadcastsd (%rsp), %ymm10
        vmulpd  %ymm10, %ymm0, %ymm0
        vmulpd  %ymm10, %ymm1, %ymm1
        vmulpd  %ymm10, %ymm2, %ymm2
        vmulpd  %ymm10, %ymm3, %ymm3

        mov     %r15, %r11
        imul    %r13, %r11
        add     %rbp, %r11
        lea     (%r8,%r11,8), %r11
        vmovupd %ymm0, (%r11)
        lea     (%r11,%r13,8), %r11
        vmovupd %ymm1, (%r11)
        lea     (%r11,%r13,8), %r11
        vmovupd %ymm2, (%r11)
        lea     (%r11,%r13,8), %r11
        vmovupd %ymm3, (%r11)

.L1_i_next:
        add     $4, %r15
        jmp     .L1_i

/* ---- remaining rows of tmp (at most 3), one row at a time ---- */
.L1_rows_tail:
        cmp     %r12, %r15
        jae     .L1_cols_tail

        .p2align 4
.L1_r:
        xor     %rbp, %rbp
.L1_rj:
        lea     4(%rbp), %r11
        cmp     %r13, %r11
        ja      .L1_rj_end

        /* ---- kernel: 1 row x 4 cols ---- */
        mov     %r15, %rax
        imul    %r14, %rax
        lea     (%r9,%rax,8), %rax
        mov     104(%rsp), %rdi
        lea     (%rdi,%rbp,8), %rdi
        mov     %r14, %r10
        vxorpd  %ymm0, %ymm0, %ymm0
.L1_rk:
        vmovupd        (%rdi), %ymm8
        vbroadcastsd   (%rax), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        add     $8, %rax
        lea     (%rdi,%r13,8), %rdi
        dec     %r10
        jnz     .L1_rk

        vbroadcastsd (%rsp), %ymm10
        vmulpd  %ymm10, %ymm0, %ymm0
        mov     %r15, %r11
        imul    %r13, %r11
        add     %rbp, %r11
        vmovupd %ymm0, (%r8,%r11,8)

        add     $4, %rbp
        jmp     .L1_rj
.L1_rj_end:
        inc     %r15
        cmp     %r12, %r15
        jb      .L1_r

/* ---- remaining columns of tmp (at most 3), scalar, all rows ---- */
.L1_cols_tail:
        mov     %r13, %rbp
        and     $-4, %rbp                  /* j = nj & ~3 */
        .p2align 4
.L1_ctj:
        cmp     %r13, %rbp
        jae     .L2_start
        xor     %r15, %r15
.L1_cti:
        cmp     %r12, %r15
        jae     .L1_ctj_end

        mov     %r15, %rax
        imul    %r14, %rax
        lea     (%r9,%rax,8), %rax         /* &A[i][0] */
        mov     104(%rsp), %rdi
        lea     (%rdi,%rbp,8), %rdi        /* &B[0][j] */
        mov     %r14, %r10
        vxorpd  %xmm7, %xmm7, %xmm7
.L1_ctk:
        vmovsd         (%rdi), %xmm6
        vmulsd        (%rax), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        add     $8, %rax
        lea     (%rdi,%r13,8), %rdi
        dec     %r10
        jnz     .L1_ctk
        vmulsd  (%rsp), %xmm7, %xmm7       /* * alpha */

        mov     %r15, %r11
        imul    %r13, %r11
        add     %rbp, %r11
        vmovsd  %xmm7, (%r8,%r11,8)

        inc     %r15
        jmp     .L1_cti
.L1_ctj_end:
        inc     %rbp
        jmp     .L1_ctj

/* =====================================================================
 *  Phase 2 :  D = beta * D + tmp * C
 *     "A" -> tmp (row step nj), "B" -> C (row step nl), out -> D,
 *     k dimension = nj.
 * ===================================================================== */

.L2_start:
        xor     %r15, %r15
        .p2align 4
.L2_i:
        lea     4(%r15), %r11
        cmp     %r12, %r11
        ja      .L2_rows_tail
        xor     %rbp, %rbp
        .p2align 4

.L2_j8:
        lea     8(%rbp), %r11
        cmp     %rbx, %r11                 /* nl */
        ja      .L2_j4

        /* ---- kernel: 4 rows x 8 cols ---- */
        mov     %r15, %rax
        imul    %r13, %rax                 /* i0*nj */
        lea     (%r8,%rax,8), %rax         /* &tmp[i0][0] */
        lea     (%rax,%r13,8), %rcx
        lea     (%rcx,%r13,8), %rdx
        lea     (%rdx,%r13,8), %rsi
        mov     112(%rsp), %rdi
        lea     (%rdi,%rbp,8), %rdi        /* &C[0][jb] */
        mov     %r13, %r10                 /* k counter = nj */
        vxorpd  %ymm0,  %ymm0,  %ymm0
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15

        .p2align 4
.L2_k8:
        vmovupd          (%rdi), %ymm8
        vmovupd       32(%rdi), %ymm9

        vbroadcastsd    (%rax), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0,  %ymm0
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm12, %ymm12

        vbroadcastsd    (%rcx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm1,  %ymm1
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm13, %ymm13

        vbroadcastsd    (%rdx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2,  %ymm2
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm14, %ymm14

        vbroadcastsd    (%rsi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3,  %ymm3
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm15, %ymm15

        add     $8, %rax
        add     $8, %rcx
        add     $8, %rdx
        add     $8, %rsi
        lea     (%rdi,%rbx,8), %rdi        /* next row of C */
        dec     %r10
        jnz     .L2_k8

        /* D = beta*D + acc , store */
        vbroadcastsd 8(%rsp), %ymm10       /* beta */
        mov     %r15, %r11
        imul    %rbx, %r11                 /* i0*nl */
        add     %rbp, %r11                 /* + jb */
        mov     120(%rsp), %rdi
        lea     (%rdi,%r11,8), %r11

        vmovupd       (%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        vmovupd     32(%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm12, %ymm12
        vmovupd %ymm12, 32(%r11)

        lea     (%r11,%rbx,8), %r11
        vmovupd       (%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        vmovupd     32(%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm13, %ymm13
        vmovupd %ymm13, 32(%r11)

        lea     (%r11,%rbx,8), %r11
        vmovupd       (%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmovupd %ymm2, (%r11)
        vmovupd     32(%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm14, %ymm14
        vmovupd %ymm14, 32(%r11)

        lea     (%r11,%rbx,8), %r11
        vmovupd       (%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        vmovupd %ymm3, (%r11)
        vmovupd     32(%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm15, %ymm15
        vmovupd %ymm15, 32(%r11)

        add     $8, %rbp
        jmp     .L2_j8

.L2_j4:
        lea     4(%rbp), %r11
        cmp     %rbx, %r11
        ja      .L2_i_next

        /* ---- kernel: 4 rows x 4 cols ---- */
        mov     %r15, %rax
        imul    %r13, %rax
        lea     (%r8,%rax,8), %rax
        lea     (%rax,%r13,8), %rcx
        lea     (%rcx,%r13,8), %rdx
        lea     (%rdx,%r13,8), %rsi
        mov     112(%rsp), %rdi
        lea     (%rdi,%rbp,8), %rdi
        mov     %r13, %r10
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        .p2align 4
.L2_k4:
        vmovupd        (%rdi), %ymm8
        vbroadcastsd   (%rax), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vbroadcastsd   (%rcx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1
        vbroadcastsd   (%rdx), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vbroadcastsd   (%rsi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        add     $8, %rax
        add     $8, %rcx
        add     $8, %rdx
        add     $8, %rsi
        lea     (%rdi,%rbx,8), %rdi
        dec     %r10
        jnz     .L2_k4

        vbroadcastsd 8(%rsp), %ymm10
        mov     %r15, %r11
        imul    %rbx, %r11
        add     %rbp, %r11
        mov     120(%rsp), %rdi
        lea     (%rdi,%r11,8), %r11

        vmovupd (%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        lea     (%r11,%rbx,8), %r11
        vmovupd (%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm1, %ymm1
        vmovupd %ymm1, (%r11)
        lea     (%r11,%rbx,8), %r11
        vmovupd (%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm2, %ymm2
        vmovupd %ymm2, (%r11)
        lea     (%r11,%rbx,8), %r11
        vmovupd (%r11), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        vmovupd %ymm3, (%r11)

.L2_i_next:
        add     $4, %r15
        jmp     .L2_i

/* ---- remaining rows of D (at most 3), one row at a time ---- */
.L2_rows_tail:
        cmp     %r12, %r15
        jae     .L2_cols_tail

        .p2align 4
.L2_r:
        xor     %rbp, %rbp
.L2_rj:
        lea     4(%rbp), %r11
        cmp     %rbx, %r11
        ja      .L2_rj_end

        /* ---- kernel: 1 row x 4 cols ---- */
        mov     %r15, %rax
        imul    %r13, %rax
        lea     (%r8,%rax,8), %rax         /* &tmp[i][0] */
        mov     112(%rsp), %rdi
        lea     (%rdi,%rbp,8), %rdi
        mov     %r13, %r10
        vxorpd  %ymm0, %ymm0, %ymm0
.L2_rk:
        vmovupd        (%rdi), %ymm8
        vbroadcastsd   (%rax), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        add     $8, %rax
        lea     (%rdi,%rbx,8), %rdi
        dec     %r10
        jnz     .L2_rk

        vbroadcastsd 8(%rsp), %ymm10
        mov     %r15, %r11
        imul    %rbx, %r11
        add     %rbp, %r11
        mov     120(%rsp), %rdi
        vmovupd (%rdi,%r11,8), %ymm8
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi,%r11,8)

        add     $4, %rbp
        jmp     .L2_rj
.L2_rj_end:
        inc     %r15
        cmp     %r12, %r15
        jb      .L2_r

/* ---- remaining columns of D (at most 3), scalar, all rows ---- */
.L2_cols_tail:
        mov     %rbx, %rbp
        and     $-4, %rbp                  /* j = nl & ~3 */
        .p2align 4
.L2_ctj:
        cmp     %rbx, %rbp
        jae     .L2_done
        xor     %r15, %r15
.L2_cti:
        cmp     %r12, %r15
        jae     .L2_ctj_end

        mov     %r15, %rax
        imul    %r13, %rax
        lea     (%r8,%rax,8), %rax         /* &tmp[i][0] */
        mov     112(%rsp), %rdi
        lea     (%rdi,%rbp,8), %rdi        /* &C[0][j] */
        mov     %r13, %r10
        vxorpd  %xmm7, %xmm7, %xmm7
.L2_ctk:
        vmovsd         (%rdi), %xmm6
        vmulsd        (%rax), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm7, %xmm7
        add     $8, %rax
        lea     (%rdi,%rbx,8), %rdi
        dec     %r10
        jnz     .L2_ctk

        mov     %r15, %r11
        imul    %rbx, %r11
        add     %rbp, %r11
        mov     120(%rsp), %rdi
        vmovsd         (%rdi,%r11,8), %xmm6
        vmulsd  8(%rsp), %xmm6, %xmm6     /* beta * D */
        vaddsd  %xmm6, %xmm7, %xmm7
        vmovsd  %xmm7, (%rdi,%r11,8)

        inc     %r15
        jmp     .L2_cti
.L2_ctj_end:
        inc     %rbp
        jmp     .L2_ctj

.L2_done:
        vzeroupper
        add     $48, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
