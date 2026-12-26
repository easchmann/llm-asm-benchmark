/* ==================================================================
 *  mm3(long ni, long nj, long nk, long nl, long nm,
 *      double *E, const double *A, const double *B,
 *      double *F, const double *C, const double *D,
 *      double *G)
 *
 *      G = (A*B)*(C*D)
 *
 *  Matrices are row major:
 *      A : ni x nk   B : nk x nj   C : nj x nm   D : nm x nl
 *      E : ni x nj   F : nj x nl   G : ni x nl
 *  E and F are scratch:   E = A*B,  F = C*D,  G = E*F
 *
 *  Each product is evaluated as
 *      for i:  for j-tile:  acc = 0;  for k: acc += L[i,k]*R[k,tile];
 *  with 4 ymm accumulators (16 doubles per tile) and 8/4/2/1 wide
 *  kernels for the ragged tail columns.  Unaligned moves are used.
 * ================================================================== */

        .text
        .p2align 4

        .globl  mm3
        .type   mm3, @function

/* ------------------------------------------------------------------
 *  MULMAT :  O = L * R      L (rows x klen), R (klen x ncol), O (rows x ncol)
 *  in  : %r12 = rows, %r13 = klen, %rsi = ncol*8 (row stride in bytes),
 *        %r15 = current L row, %rbx = current O row, %rdi = base of R
 *  out : %r15 and %rbx advanced; clobbers %rax, %r8-%r11, %ymm0-%ymm8
 * ------------------------------------------------------------------ */
        .macro  MULMAT
        testq   %r12, %r12
        jle     .Lg\@_done

.Lg\@_row:
        xorq    %r8, %r8                    /* byte offset inside the row */
        cmpq    $128, %rsi
        jb      .Lg\@_tail                  /* fewer than 16 columns */
        leaq    -128(%rsi), %r9             /* last full tile offset */

.Lg\@_tile:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %r15, %r10                  /* L ptr */
        leaq    (%rdi,%r8), %r11            /* R ptr */
        movq    %r13, %rax                  /* k counter */
.Lg\@_k:
        vbroadcastsd (%r10), %ymm4          /* a = L[i,k] */
        addq    $8, %r10
        vmovupd (%r11), %ymm5
        vmovupd 32(%r11), %ymm6
        vmovupd 64(%r11), %ymm7
        vmovupd 96(%r11), %ymm8
        addq    %rsi, %r11                  /* next k row of R */
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm4, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm3, %ymm3
        decq    %rax
        jnz     .Lg\@_k
        vmovupd %ymm0, (%rbx,%r8)
        vmovupd %ymm1, 32(%rbx,%r8)
        vmovupd %ymm2, 64(%rbx,%r8)
        vmovupd %ymm3, 96(%rbx,%r8)
        addq    $128, %r8
        cmpq    %r8, %r9
        jae     .Lg\@_tile

.Lg\@_tail:
        movq    %rsi, %rax
        subq    %r8, %rax                   /* bytes still left */
        jz      .Lg\@_next
        /* 8 columns */
        cmpq    $64, %rax
        jb      .Lg\@_t4
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %r15, %r10
        leaq    (%rdi,%r8), %r11
        movq    %r13, %rax
.Lg\@_k8:
        vbroadcastsd (%r10), %ymm4
        addq    $8, %r10
        vmovupd (%r11), %ymm5
        vmovupd 32(%r11), %ymm6
        addq    %rsi, %r11
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm1, %ymm1
        decq    %rax
        jnz     .Lg\@_k8
        vmovupd %ymm0, (%rbx,%r8)
        vmovupd %ymm1, 32(%rbx,%r8)
        addq    $64, %r8
        /* 4 columns */
.Lg\@_t4:
        movq    %rsi, %rax
        subq    %r8, %rax
        cmpq    $32, %rax
        jb      .Lg\@_t2
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r15, %r10
        leaq    (%rdi,%r8), %r11
        movq    %r13, %rax
.Lg\@_k4:
        vbroadcastsd (%r10), %ymm4
        addq    $8, %r10
        vmovupd (%r11), %ymm5
        addq    %rsi, %r11
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        decq    %rax
        jnz     .Lg\@_k4
        vmovupd %ymm0, (%rbx,%r8)
        addq    $32, %r8
        /* 2 columns */
.Lg\@_t2:
        movq    %rsi, %rax
        subq    %r8, %rax
        cmpq    $16, %rax
        jb      .Lg\@_t1
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r15, %r10
        leaq    (%rdi,%r8), %r11
        movq    %r13, %rax
.Lg\@_k2:
        vmovddup (%r10), %xmm4
        addq    $8, %r10
        vmovupd (%r11), %xmm5
        addq    %rsi, %r11
        vmulpd  %xmm4, %xmm5, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        decq    %rax
        jnz     .Lg\@_k2
        vmovupd %xmm0, (%rbx,%r8)
        addq    $16, %r8
        /* 1 column */
.Lg\@_t1:
        movq    %rsi, %rax
        subq    %r8, %rax
        cmpq    $8, %rax
        jb      .Lg\@_next
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r15, %r10
        leaq    (%rdi,%r8), %r11
        movq    %r13, %rax
.Lg\@_k1:
        vmovsd  (%r10), %xmm4
        addq    $8, %r10
        vmovsd  (%r11), %xmm5
        addq    %rsi, %r11
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        decq    %rax
        jnz     .Lg\@_k1
        vmovsd  %xmm0, (%rbx,%r8)

.Lg\@_next:
        leaq    (%r15,%r13,8), %r15         /* next row of L */
        addq    %rsi, %rbx                  /* next row of O */
        decq    %r12
        jnz     .Lg\@_row
.Lg\@_done:
        .endm

/* ------------------------------------------------------------------ */

mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $88, %rsp

        movq    %rdi, -48(%rbp)             /* ni */
        movq    %rsi, -56(%rbp)             /* nj */
        movq    %rdx, -64(%rbp)             /* nk */
        movq    %rcx, -72(%rbp)             /* nl */
        movq    %r8,  -80(%rbp)             /* nm */
        movq    %r9,  -88(%rbp)             /* E  */

        /* ------------------- E = A * B : (ni x nk)*(nk x nj) ---------- */
        movq    -48(%rbp), %r12             /* rows = ni */
        movq    -64(%rbp), %r13             /* klen = nk */
        movq    -56(%rbp), %r14             /* ncol = nj */
        leaq    (,%r14,8), %rsi
        movq    16(%rbp),  %r15             /* L = A */
        movq    24(%rbp),  %rdi             /* R = B */
        movq    -88(%rbp), %rbx             /* O = E */
        MULMAT

        /* ------------------- F = C * D : (nj x nm)*(nm x nl) ---------- */
        movq    -56(%rbp), %r12             /* rows = nj */
        movq    -80(%rbp), %r13             /* klen = nm */
        movq    -72(%rbp), %r14             /* ncol = nl */
        leaq    (,%r14,8), %rsi
        movq    40(%rbp),  %r15             /* L = C */
        movq    48(%rbp),  %rdi             /* R = D */
        movq    32(%rbp),  %rbx             /* O = F */
        MULMAT

        /* ------------------- G = E * F : (ni x nj)*(nj x nl) ---------- */
        movq    -48(%rbp), %r12             /* rows = ni */
        movq    -56(%rbp), %r13             /* klen = nj */
        movq    -72(%rbp), %r14             /* ncol = nl */
        leaq    (,%r14,8), %rsi
        movq    -88(%rbp), %r15             /* L = E */
        movq    32(%rbp),  %rdi             /* R = F */
        movq    56(%rbp),  %rbx             /* O = G */
        MULMAT

        vzeroupper
        addq    $88, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section        .note.GNU-stack,"",@progbits
