/*
 * mm3.S — x86-64 (System V AMD64, GNU assembler, AT&T syntax)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 *   A : ni x nk   B : nk x nj   ->  E = A*B  : ni x nj   (scratch)
 *   C : nj x nm   D : nm x nl   ->  F = C*D  : nj x nl   (scratch)
 *   E : ni x nj   F : nj x nl   ->  G = E*F  : ni x nl   (output)
 *
 * All matrices are row major: element (p,q) of a matrix with c columns
 * lives at index p*c + q.  Every output row is zeroed before it is
 * accumulated, so G is written completely and its incoming contents are
 * irrelevant.  E and F are scratch.  No function is ever called (the
 * only `ret` is mm3's own).
 *
 * Only SSE2 / AVX / AVX2 class instructions are used (no AVX-512).
 */

        .text

/*
 * Generic kernel, expanded three times (once per phase):
 *
 *     O[i][j] = sum_t X[i][t] * Y[t][j]
 *
 *     O     : \nocc rows x \ncol cols      (output, row i is zeroed first)
 *     X     : \nocc rows x \ninn cols      (coefficients)
 *     Y     : \ninn rows x \ncol cols
 *
 * \Ob / \Xb / \Yb are memory operands that yield the three base pointers,
 * e.g. 16(%rbp) or -48(%rbp).
 *
 * Register map of the kernel (safe because no register holds a size
 * value across the call — the sizes live in %rbx/%r12..%r15):
 *   %rdi  row counter i         %rax  OROW  (output row base)
 *   %rsi  XP   (row of X)       %rcx  XEND  (end of row of X)
 *   %rdx  YP   (row of Y)       %r10  VP    (pointer into output row)
 *   %r11  BP   (pointer into Y) %r9   vector chunk counter
 *   %r8   scalar tail counter
 *   %ymm0   X[i][t] broadcast; %ymm1/%ymm2 accumulate; %ymm3 = 0
 *
 * Control flow (numeric local labels):
 *   1  row loop top          2/3/4/5  zeroing of the output row
 *   6  t loop top            7        vector accumulation (4 doubles)
 *   8  tail setup            9        scalar tail (0..3 doubles)
 *   10 t increment           11       row increment
 *
 *   Phase 1 :  O=E X=A Y=B nocc=ni ncol=nj  ninn=nk
 *   Phase 2 :  O=F X=C Y=D nocc=nj ncol=nl  ninn=nm
 *   Phase 3 :  O=G X=E Y=F nocc=ni ncol=nl  ninn=nj
 */
        .macro  KERNEL nocc, ncol, ninn, Ob, Xb, Yb

        xorq    %rdi, %rdi                  /* i = 0                     */
        movq    \Ob, %rax                   /* OROW = O                  */
        movq    \Xb, %rsi                   /* XP   = X (row i)          */

1:                                          /* ====== output row i ===== */
        movq    \Yb, %rdx                   /* YP = Y (row 0)            */
        vxorpd  %ymm3, %ymm3, %ymm3

        /* --- zero the output row [OROW, OROW + 8*ncol) --- */
        movq    %rax, %r10                  /* VP = OROW                 */
        movq    \ncol, %r9
        shrq    $2, %r9                     /* chunks = ncol >> 2        */
        testq   %r9, %r9
        jz      3f
2:
        vmovupd %ymm3, (%r10)               /* 4 doubles                 */
        addq    $32, %r10
        decq    %r9
        jnz     2b
3:
        movq    \ncol, %r8
        andq    $3, %r8                     /* tail = ncol & 3           */
        jz      5f
4:
        vmovsd  %xmm3, (%r10)               /* 1 double                  */
        addq    $8, %r10
        decq    %r8
        jnz     4b

        /* --- accumulate over the inner index t --- */
5:      leaq    (%rsi,\ninn,8), %rcx        /* XEND = XP + 8*ninn        */
6:                                          /* ====== t loop =========== */
        cmpq    %rcx, %rsi
        jae     11f                         /* done with this output row */
        vbroadcastsd (%rsi), %ymm0          /* X[i][t] in all 4 lanes    */
        movq    %rax, %r10                  /* VP = OROW                 */
        movq    %rdx, %r11                  /* BP = YP                   */
        movq    \ncol, %r9
        shrq    $2, %r9                     /* chunks = ncol >> 2        */
        testq   %r9, %r9
        jz      8f                          /* no vector part            */
7:
        vmovupd (%r10), %ymm1
        vmovupd (%r11), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r10)
        addq    $32, %r10
        addq    $32, %r11
        decq    %r9
        jnz     7b
8:
        movq    \ncol, %r8
        andq    $3, %r8                     /* tail = ncol & 3           */
        jz      10f
9:
        vmovsd  (%r10), %xmm1
        vmulsd  (%r11), %xmm0, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%r10)
        addq    $8, %r10
        addq    $8, %r11
        decq    %r8
        jnz     9b

10:                                         /* ----- next t ------------ */
        addq    $8, %rsi                    /* XP += 8                   */
        leaq    (%rdx,\ncol,8), %rdx        /* YP += 8*ncol              */
        jmp     6b

11:                                         /* ----- next row ---------- */
        leaq    (%rax,\ncol,8), %rax        /* OROW += 8*ncol            */
        addq    $1, %rdi                    /* XP already at row i+1     */
        cmpq    \nocc, %rdi
        jb      1b

        .endm


        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                    /* rsp = rbp-48              */

        /* Stack arguments, relative to the frame pointer:
         *   A = 16(%rbp)  B = 24(%rbp)  F = 32(%rbp)
         *   C = 40(%rbp)  D = 48(%rbp)  G = 56(%rbp)
         */
        movq    %r9, -48(%rbp)              /* E is needed again in p.3  */
        movq    %rdi, %r12                  /* ni                        */
        movq    %rsi, %r13                  /* nj                        */
        movq    %rdx, %r14                  /* nk                        */
        movq    %rcx, %r15                  /* nl                        */
        movq    %r8,  %rbx                  /* nm                        */

        /* --------- phase 1 : E = A * B -----------------------------
           E[i][j] = sum_k A[i][k] * B[k][j]  (i<ni, j<nj, k<nk)        */
        KERNEL  %r12, %r13, %r14, -48(%rbp), 16(%rbp), 24(%rbp)

        /* --------- phase 2 : F = C * D -----------------------------
           F[p][l] = sum_m C[p][m] * D[m][l]  (p<nj, l<nl, m<nm)        */
        KERNEL  %r13, %r15, %rbx, 32(%rbp), 40(%rbp), 48(%rbp)

        /* --------- phase 3 : G = E * F -----------------------------
           G[i][l] = sum_t E[i][t] * F[t][l]  (i<ni, l<nl, t<nj)        */
        KERNEL  %r12, %r15, %r13, 56(%rbp), -48(%rbp), 32(%rbp)

        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
