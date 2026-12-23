/*
 * mm3 - G = (A*B)(C*D)
 *
 *   A : ni x nk      B : nk x nj
 *   C : nj x nm      D : nm x nl
 *   E : ni x nj   (holds A*B)     F : nj x nl (holds C*D)
 *   G : ni x nl   (output)
 *
 * All matrices are row-major.
 *
 * GNU as, AT&T syntax, x86-64 SysV.
 */

        .text
        .globl  mm3
        .type   mm3, @function

/*
 * MATMUL:  Out(p x q) = X(p x m) * Y(m x q)
 *
 *   rdi = p, rsi = m, rdx = q, rcx = X, r8 = Y, r9 = Out
 *
 * Main kernel: register blocked 4 rows x 8 columns, accumulation over the
 * inner dimension k kept in ymm4..ymm11 (no out-of-range memory touches).
 * Left-over rows / columns are finished by simple scalar loops.
 *
 * Clobbers: rax, rbx, rbp, r10-r15, all xmm/ymm.  rsp is untouched.
 */
        .macro  MATMUL

        movq    %rdx, %r10
        shlq    $3, %r10                  /* r10 = 8*q  (bytes per row) */
        movq    %rsi, %r11
        shlq    $3, %r11                  /* r11 = 8*m  (bytes per row) */

        xorq    %rbp, %rbp                /* i0 = 0 */
.L\@_i:
        movq    %rdi, %rax
        subq    %rbp, %rax
        cmpq    $4, %rax
        jb      .L\@_rtail                /* less than 4 rows left */

        xorq    %rbx, %rbx                /* j0 = 0 */
.L\@_j:
        movq    %rdx, %rax
        subq    %rbx, %rax
        cmpq    $8, %rax
        jb      .L\@_inext                /* less than 8 columns left */

        /* ---- pointers for this 4x8 tile ---- */
        movq    %rbp, %rax
        imulq   %r11, %rax
        leaq    (%rcx,%rax), %r12         /* r12 = &X[i0][0]   */
        leaq    (%r8,%rbx,8), %r13        /* r13 = &Y[0][j0]   */
        movq    %rbp, %rax
        imulq   %r10, %rax
        leaq    (%r9,%rax), %r14
        leaq    (%r14,%rbx,8), %r14       /* r14 = &Out[i0][j0] */

        /* ---- zero the accumulators (4x8 tile) ---- */
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm8, %ymm8, %ymm8
        vxorpd  %ymm9, %ymm9, %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11

        xorq    %r15, %r15                /* k = 0 */
.L\@_k:
        cmpq    %rsi, %r15
        jae     .L\@_kend

        vbroadcastsd (%r12), %ymm1        /* a = X[i0][k]   */
        vmovupd (%r13), %ymm2             /* Y[k][j0..j0+3] */
        vmovupd 32(%r13), %ymm3           /* Y[k][j0+4..j0+7] */
        vmulpd  %ymm1, %ymm2, %ymm0
        vaddpd  %ymm0, %ymm4, %ymm4
        vmulpd  %ymm1, %ymm3, %ymm0
        vaddpd  %ymm0, %ymm5, %ymm5

        vbroadcastsd (%r12,%r11), %ymm1   /* X[i0+1][k] */
        vmulpd  %ymm1, %ymm2, %ymm0
        vaddpd  %ymm0, %ymm6, %ymm6
        vmulpd  %ymm1, %ymm3, %ymm0
        vaddpd  %ymm0, %ymm7, %ymm7

        vbroadcastsd (%r12,%r11,2), %ymm1 /* X[i0+2][k] */
        vmulpd  %ymm1, %ymm2, %ymm0
        vaddpd  %ymm0, %ymm8, %ymm8
        vmulpd  %ymm1, %ymm3, %ymm0
        vaddpd  %ymm0, %ymm9, %ymm9

        leaq    (%r12,%r11,2), %rax
        vbroadcastsd (%rax,%r11), %ymm1   /* X[i0+3][k] */
        vmulpd  %ymm1, %ymm2, %ymm0
        vaddpd  %ymm0, %ymm10, %ymm10
        vmulpd  %ymm1, %ymm3, %ymm0
        vaddpd  %ymm0, %ymm11, %ymm11

        addq    $8, %r12
        addq    %r10, %r13
        incq    %r15
        jmp     .L\@_k
.L\@_kend:

        /* ---- store the 4x8 tile ---- */
        vmovupd %ymm4, (%r14)
        vmovupd %ymm5, 32(%r14)
        leaq    (%r14,%r10), %rax
        vmovupd %ymm6, (%rax)
        vmovupd %ymm7, 32(%rax)
        leaq    (%r14,%r10,2), %rax
        vmovupd %ymm8, (%rax)
        vmovupd %ymm9, 32(%rax)
        addq    %r10, %rax
        vmovupd %ymm10, (%rax)
        vmovupd %ymm11, 32(%rax)

        addq    $8, %rbx
        jmp     .L\@_j

.L\@_inext:
        addq    $4, %rbp
        jmp     .L\@_i

/* ---------------- remaining rows (i = rbp .. p-1), all columns ---------- */
.L\@_rtail:
.L\@_ri:
        cmpq    %rdi, %rbp
        jae     .L\@_ctail
        xorq    %rbx, %rbx
.L\@_rj:
        cmpq    %rdx, %rbx
        jae     .L\@_rinext

        movq    %rbp, %rax
        imulq   %r11, %rax
        leaq    (%rcx,%rax), %r12         /* &X[i][0] */
        leaq    (%r8,%rbx,8), %r13        /* &Y[0][j] */
        movq    %rbp, %rax
        imulq   %r10, %rax
        leaq    (%r9,%rax), %r14
        leaq    (%r14,%rbx,8), %r14       /* &Out[i][j] */

        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %r15, %r15
.L\@_rk:
        cmpq    %rsi, %r15
        jae     .L\@_rkend
        vmovsd  (%r12), %xmm1
        vmulsd  (%r13), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %r12
        addq    %r10, %r13
        incq    %r15
        jmp     .L\@_rk
.L\@_rkend:
        vmovsd  %xmm0, (%r14)
        incq    %rbx
        jmp     .L\@_rj
.L\@_rinext:
        incq    %rbp
        jmp     .L\@_ri

/* ---------------- remaining columns (j = jtail .. q-1), all rows --------- */
.L\@_ctail:
        movq    %rdx, %rbx
        andq    $-8, %rbx                 /* j = 8*floor(q/8) */
.L\@_cj:
        cmpq    %rdx, %rbx
        jae     .L\@_end
        xorq    %rbp, %rbp
.L\@_ci:
        cmpq    %rdi, %rbp
        jae     .L\@_cjnext

        movq    %rbp, %rax
        imulq   %r11, %rax
        leaq    (%rcx,%rax), %r12         /* &X[i][0] */
        leaq    (%r8,%rbx,8), %r13        /* &Y[0][j] */
        movq    %rbp, %rax
        imulq   %r10, %rax
        leaq    (%r9,%rax), %r14
        leaq    (%r14,%rbx,8), %r14       /* &Out[i][j] */

        vxorpd  %xmm0, %xmm0, %xmm0
        xorq    %r15, %r15
.L\@_ck:
        cmpq    %rsi, %r15
        jae     .L\@_ckend
        vmovsd  (%r12), %xmm1
        vmulsd  (%r13), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %r12
        addq    %r10, %r13
        incq    %r15
        jmp     .L\@_ck
.L\@_ckend:
        vmovsd  %xmm0, (%r14)
        incq    %rbp
        jmp     .L\@_ci
.L\@_cjnext:
        incq    %rbx
        jmp     .L\@_cj

.L\@_end:
        .endm

/* ====================================================================== */
        .p2align 4
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        subq    $96, %rsp

        /* keep every argument in our own frame (stack offsets below) */
        movq    %rdi, 0(%rsp)             /* ni */
        movq    %rsi, 8(%rsp)             /* nj */
        movq    %rdx, 16(%rsp)            /* nk */
        movq    %rcx, 24(%rsp)            /* nl */
        movq    %r8,  32(%rsp)            /* nm */
        movq    %r9,  40(%rsp)            /* E  */

        movq    152(%rsp), %rax           /* A */
        movq    %rax, 48(%rsp)
        movq    160(%rsp), %rax           /* B */
        movq    %rax, 56(%rsp)
        movq    168(%rsp), %rax           /* F */
        movq    %rax, 64(%rsp)
        movq    176(%rsp), %rax           /* C */
        movq    %rax, 72(%rsp)
        movq    184(%rsp), %rax           /* D */
        movq    %rax, 80(%rsp)
        movq    192(%rsp), %rax           /* G */
        movq    %rax, 88(%rsp)

        /* ---------------- E (ni x nj) = A (ni x nk) * B (nk x nj) -------- */
        movq    0(%rsp), %rdi             /* p = ni */
        movq    16(%rsp), %rsi            /* m = nk */
        movq    8(%rsp), %rdx             /* q = nj */
        movq    48(%rsp), %rcx            /* X = A  */
        movq    56(%rsp), %r8             /* Y = B  */
        movq    40(%rsp), %r9             /* Out = E */
        MATMUL

        /* ---------------- F (nj x nl) = C (nj x nm) * D (nm x nl) ------- */
        movq    8(%rsp), %rdi             /* p = nj */
        movq    32(%rsp), %rsi            /* m = nm */
        movq    24(%rsp), %rdx            /* q = nl */
        movq    72(%rsp), %rcx            /* X = C  */
        movq    80(%rsp), %r8             /* Y = D  */
        movq    64(%rsp), %r9             /* Out = F */
        MATMUL

        /* ---------------- G (ni x nl) = E (ni x nj) * F (nj x nl) ------- */
        movq    0(%rsp), %rdi             /* p = ni */
        movq    8(%rsp), %rsi             /* m = nj */
        movq    24(%rsp), %rdx            /* q = nl */
        movq    40(%rsp), %rcx            /* X = E  */
        movq    64(%rsp), %r8             /* Y = F  */
        movq    88(%rsp), %r9             /* Out = G */
        MATMUL

        addq    $96, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3
