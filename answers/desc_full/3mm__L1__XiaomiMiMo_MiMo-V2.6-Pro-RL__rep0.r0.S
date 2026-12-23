/*
 *  mm3(long ni, long nj, long nk, long nl, long nm,
 *      double *E, const double *A, const double *B,
 *      double *F, const double *C, const double *D,
 *      double *G)
 *
 *      E = A * B        (ni x nk * nk x nj)
 *      F = C * D        (nj x nm * nm x nl)
 *      G = E * F        (ni x nj * nj x nl)
 *
 *  All matrices are stored row-major.
 *
 *  Register map inside the routine:
 *      r12 = ni   r13 = nj   r14 = nk   r15 = nl   rbx = nm   rbp = E
 *
 *  After pushing rbx, rbp and r12..r15 the incoming stack arguments are:
 *      56(%rsp) = A   64(%rsp) = B   72(%rsp) = F
 *      80(%rsp) = C   88(%rsp) = D   96(%rsp) = G
 *
 *  The three products share the same shape:
 *      for each row i
 *          for each inner index k
 *              a = M1[i][k]
 *              for each column j:  M3[i][j] += a * M2[k][j]
 *  i.e. the inner loop is strided over the columns of the output and can
 *  be vectorised with AVX (256 bit = 4 doubles), with a scalar tail.
 */

        .text

        /* ----------------------------------------------------------
         * ZEROMAT dst, cnt       - set *dst .. *(dst+cnt-1) to 0.0
         * clobbers: rax, rcx, rdx, xmm14/ymm14
         * ---------------------------------------------------------- */
        .macro  ZEROMAT dst, cnt
        vxorpd  %ymm14, %ymm14, %ymm14
        movq    \dst, %rcx              /* cursor                    */
        movq    \cnt, %rax              /* total number of doubles   */
        movq    %rax, %rdx
        andq    $-4, %rdx               /* 4-wide elements           */
        subq    %rdx, %rax              /* scalar tail elements      */
        testq   %rdx, %rdx
        jle     .Lzero_vend\@
.Lzero_vec\@:
        vmovupd %ymm14, (%rcx)
        addq    $32, %rcx
        subq    $4, %rdx
        jne     .Lzero_vec\@
.Lzero_vend\@:
        testq   %rax, %rax
        jle     .Lzero_send\@
.Lzero_sca\@:
        vmovsd  %xmm14, (%rcx)
        addq    $8, %rcx
        decq    %rax
        jne     .Lzero_sca\@
.Lzero_send\@:
        .endm

        /* ----------------------------------------------------------
         * ACCUM rlen
         *   r8  = pointer to the destination row
         *   rdx = pointer to the source row
         *   xmm0 / ymm0 = scalar factor (already broadcast)
         *   rlen = register holding the number of columns
         * clobbers: rax, r11, ymm0..ymm2, xmm0..xmm2
         * ---------------------------------------------------------- */
        .macro  ACCUM rlen
        movq    \rlen, %r11
        andq    $-4, %r11               /* vectorised elements       */
        xorl    %eax, %eax              /* j = 0                     */
.Lacc_vec\@:
        cmpq    %r11, %rax
        jge     .Lacc_vecend\@
        vmovupd (%r8,%rax,8), %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%r8,%rax,8)
        addq    $4, %rax
        jmp     .Lacc_vec\@
.Lacc_vecend\@:
.Lacc_sca\@:
        cmpq    \rlen, %rax
        jge     .Lacc_scaend\@
        vmovsd  (%r8,%rax,8), %xmm1
        vmovsd  (%rdx,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%r8,%rax,8)
        incq    %rax
        jmp     .Lacc_sca\@
.Lacc_scaend\@:
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* -------- save the arguments -------- */
        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  %rbx              /* nm */
        movq    %r9,  %rbp              /* E  */

        /* ========================================================
         *  E = A * B        E is ni x nj
         * ======================================================== */
        movq    %r12, %rax
        imulq   %r13, %rax              /* ni * nj */
        ZEROMAT %rbp, %rax

        movq    56(%rsp), %r9           /* A */
        movq    64(%rsp), %r10          /* B */
        xorl    %edi, %edi              /* i = 0 */
.L1_rows:
        cmpq    %r12, %rdi
        jge     .L1_done

        /* Arow = A + i*nk , Erow = E + i*nj */
        movq    %rdi, %rsi
        imulq   %r14, %rsi
        leaq    (%r9,%rsi,8), %rsi
        movq    %rdi, %r8
        imulq   %r13, %r8
        leaq    (%rbp,%r8,8), %r8

        xorl    %ecx, %ecx              /* k = 0 */
.L1_k:
        cmpq    %r14, %rcx
        jge     .L1_kdone

        /* Brow = B + k*nj */
        movq    %rcx, %rdx
        imulq   %r13, %rdx
        leaq    (%r10,%rdx,8), %rdx

        vmovsd  (%rsi,%rcx,8), %xmm0    /* a = A[i][k] */
        vbroadcastsd %xmm0, %ymm0

        ACCUM   %r13

        incq    %rcx
        jmp     .L1_k
.L1_kdone:
        incq    %rdi
        jmp     .L1_rows
.L1_done:

        /* ========================================================
         *  F = C * D        F is nj x nl
         * ======================================================== */
        movq    %r13, %rax
        imulq   %r15, %rax              /* nj * nl */
        ZEROMAT 72(%rsp), %rax

        movq    80(%rsp), %r9           /* C */
        movq    88(%rsp), %r10          /* D */
        xorl    %edi, %edi              /* i = 0 */
.L2_rows:
        cmpq    %r13, %rdi
        jge     .L2_done

        /* Crow = C + i*nm , Frow = F + i*nl */
        movq    %rdi, %rsi
        imulq   %rbx, %rsi
        leaq    (%r9,%rsi,8), %rsi
        movq    72(%rsp), %r11          /* F (temporary) */
        movq    %rdi, %r8
        imulq   %r15, %r8
        leaq    (%r11,%r8,8), %r8

        xorl    %ecx, %ecx              /* k = 0 */
.L2_k:
        cmpq    %rbx, %rcx
        jge     .L2_kdone

        /* Drow = D + k*nl */
        movq    %rcx, %rdx
        imulq   %r15, %rdx
        leaq    (%r10,%rdx,8), %rdx

        vmovsd  (%rsi,%rcx,8), %xmm0    /* a = C[i][k] */
        vbroadcastsd %xmm0, %ymm0

        ACCUM   %r15

        incq    %rcx
        jmp     .L2_k
.L2_kdone:
        incq    %rdi
        jmp     .L2_rows
.L2_done:

        /* ========================================================
         *  G = E * F        G is ni x nl
         * ======================================================== */
        movq    %r12, %rax
        imulq   %r15, %rax              /* ni * nl */
        ZEROMAT 96(%rsp), %rax

        movq    %rbp, %r9               /* E */
        movq    72(%rsp), %r10          /* F */
        xorl    %edi, %edi              /* i = 0 */
.L3_rows:
        cmpq    %r12, %rdi
        jge     .L3_done

        /* Erow = E + i*nj , Grow = G + i*nl */
        movq    %rdi, %rsi
        imulq   %r13, %rsi
        leaq    (%r9,%rsi,8), %rsi
        movq    96(%rsp), %r11          /* G (temporary) */
        movq    %rdi, %r8
        imulq   %r15, %r8
        leaq    (%r11,%r8,8), %r8

        xorl    %ecx, %ecx              /* k = 0 */
.L3_k:
        cmpq    %r13, %rcx
        jge     .L3_kdone

        /* Frow = F + k*nl */
        movq    %rcx, %rdx
        imulq   %r15, %rdx
        leaq    (%r10,%rdx,8), %rdx

        vmovsd  (%rsi,%rcx,8), %xmm0    /* a = E[i][k] */
        vbroadcastsd %xmm0, %ymm0

        ACCUM   %r15

        incq    %rcx
        jmp     .L3_k
.L3_kdone:
        incq    %rdi
        jmp     .L3_rows
.L3_done:

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm3, .-mm3
