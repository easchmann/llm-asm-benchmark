/*
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G);
 *
 *      A : ni x nk     B : nk x nj      E = A*B : ni x nj   (scratch)
 *      C : nj x nm     D : nm x nl      F = C*D : nj x nl   (scratch)
 *      E : ni x nj     F : nj x nl      G = E*F : ni x nl   (output)
 *
 *  All matrices are stored row major:
 *      element (i,j) of a matrix with c columns is at index i*c + j
 *
 *  Three matrix products are computed:  E = A*B,  F = C*D,  G = E*F.
 *  Each product is done with a rank-1 style loop that keeps 32 (or fewer)
 *  output elements of one row in ymm accumulators while streaming the row
 *  of the right operand, so the inner loop is fully vectorised with
 *  AVX FMA (VFMADD231PD) and only uses SSE2/AVX/AVX2 instructions.
 *
 *  System V AMD64 ABI, no external calls.
 */

        .text

/* ---------------------------------------------------------------------------
 * matmul  nRows, nMid, nCols, Left, Right, Out
 *
 *      Out[i][j] = sum_{k=0..nMid-1} Left[i][k] * Right[k][j]
 *
 * Left is nRows x nMid (row stride nMid), Right is nMid x nCols (row stride
 * nCols), Out is nRows x nCols (row stride nCols).  The six operands are
 * memory operands (local stack slots) that the macro loads into registers.
 * The macro is expanded three times, therefore only numeric local labels
 * are used inside of it.
 *
 * Register use inside the macro:
 *   %r8  rows left     %r9  k count / left row stride
 *   %r10 cols         %rdx right+out row stride (bytes)
 *   %rbx left row ptr  %rbp out row ptr
 *   %r15 row counter   %rdi byte offset of the current j block
 *   %rax out block ptr  %r11 right row ptr  %rsi left elem ptr
 *   %rcx k counter
 * ---------------------------------------------------------------------------
 */
        .macro  matmul nRows, nMid, nCols, Left, Right, Out

        movq    \nRows, %r8
        movq    \nMid,  %r9
        movq    \nCols, %r10
        movq    \Left,  %r12
        movq    \Right, %r13
        movq    \Out,   %r14

        testq   %r8, %r8
        jle     14f

        movq    %r10, %rdx
        salq    $3,   %rdx            /* row stride of Right/Out (bytes)  */
        movq    %r12, %rbx            /* pointer to current Left row      */
        movq    %r14, %rbp            /* pointer to current Out row       */
        movq    %r8,  %r15            /* rows left                        */

/* ------------------------------- row loop ------------------------------- */
1:      xorl    %edi, %edi            /* byte offset of current j block   */
        movq    %r10, %r8             /* columns left in this row         */

/* -------------------------- j block width dispatch ---------------------- */
2:      cmpq    $32, %r8
        jb      3f

        /* ---- width 32: eight ymm accumulators ---- */
        leaq    (%rbp,%rdi), %rax
        leaq    (%r13,%rdi), %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %rbx, %rsi
        movq    %r9,  %rcx
        .p2align 4
8:      vbroadcastsd    (%rsi), %ymm15
        vfmadd231pd    0(%r11), %ymm15, %ymm0
        vfmadd231pd   32(%r11), %ymm15, %ymm1
        vfmadd231pd   64(%r11), %ymm15, %ymm2
        vfmadd231pd   96(%r11), %ymm15, %ymm3
        vfmadd231pd  128(%r11), %ymm15, %ymm4
        vfmadd231pd  160(%r11), %ymm15, %ymm5
        vfmadd231pd  192(%r11), %ymm15, %ymm6
        vfmadd231pd  224(%r11), %ymm15, %ymm7
        addq    $8, %rsi
        addq    %rdx, %r11
        decq    %rcx
        jnz     8b
        vmovupd %ymm0,   0(%rax)
        vmovupd %ymm1,  32(%rax)
        vmovupd %ymm2,  64(%rax)
        vmovupd %ymm3,  96(%rax)
        vmovupd %ymm4, 128(%rax)
        vmovupd %ymm5, 160(%rax)
        vmovupd %ymm6, 192(%rax)
        vmovupd %ymm7, 224(%rax)
        addq    $256, %rdi
        subq    $32,  %r8
        jmp     2b

3:      cmpq    $16, %r8
        jb      4f

        /* ---- width 16: four ymm accumulators ---- */
        leaq    (%rbp,%rdi), %rax
        leaq    (%r13,%rdi), %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    %rbx, %rsi
        movq    %r9,  %rcx
        .p2align 4
9:      vbroadcastsd   (%rsi), %ymm15
        vfmadd231pd    0(%r11), %ymm15, %ymm0
        vfmadd231pd   32(%r11), %ymm15, %ymm1
        vfmadd231pd   64(%r11), %ymm15, %ymm2
        vfmadd231pd   96(%r11), %ymm15, %ymm3
        addq    $8, %rsi
        addq    %rdx, %r11
        decq    %rcx
        jnz     9b
        vmovupd %ymm0,  0(%rax)
        vmovupd %ymm1, 32(%rax)
        vmovupd %ymm2, 64(%rax)
        vmovupd %ymm3, 96(%rax)
        addq    $128, %rdi
        subq    $16,  %r8
        jmp     2b

4:      cmpq    $8, %r8
        jb      5f

        /* ---- width 8: two ymm accumulators ---- */
        leaq    (%rbp,%rdi), %rax
        leaq    (%r13,%rdi), %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %rbx, %rsi
        movq    %r9,  %rcx
10:     vbroadcastsd   (%rsi), %ymm15
        vfmadd231pd    0(%r11), %ymm15, %ymm0
        vfmadd231pd   32(%r11), %ymm15, %ymm1
        addq    $8, %rsi
        addq    %rdx, %r11
        decq    %rcx
        jnz     10b
        vmovupd %ymm0,  0(%rax)
        vmovupd %ymm1, 32(%rax)
        addq    $64, %rdi
        subq    $8,  %r8
        jmp     2b

5:      cmpq    $4, %r8
        jb      6f

        /* ---- width 4: one ymm accumulator ---- */
        leaq    (%rbp,%rdi), %rax
        leaq    (%r13,%rdi), %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rbx, %rsi
        movq    %r9,  %rcx
11:     vbroadcastsd   (%rsi), %ymm15
        vfmadd231pd    0(%r11), %ymm15, %ymm0
        addq    $8, %rsi
        addq    %rdx, %r11
        decq    %rcx
        jnz     11b
        vmovupd %ymm0, (%rax)
        addq    $32, %rdi
        subq    $4,  %r8
        jmp     2b

        /* ---- scalar tail: 1..3 remaining columns ---- */
6:      testq   %r8, %r8
        jle     7f
        leaq    (%rbp,%rdi), %rax     /* out column pointer               */
        leaq    (%r13,%rdi), %r11     /* right column pointer             */
12:     vxorpd  %xmm0, %xmm0, %xmm0
        movq    %rbx, %rsi            /* left element pointer             */
        movq    %r11, %rdi            /* walking right element pointer    */
        movq    %r9,  %rcx
13:     vmovsd  (%rsi), %xmm1
        vfmadd231sd (%rdi), %xmm1, %xmm0
        addq    $8, %rsi
        addq    %rdx, %rdi
        decq    %rcx
        jnz     13b
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %r11
        decq    %r8
        jnz     12b

/* ----------------------------- next row --------------------------------- */
7:      leaq    (%rbx,%r9,8), %rbx    /* next Left row                    */
        addq    %rdx, %rbp            /* next Out row                     */
        decq    %r15
        jnz     1b

14:
        .endm


/* ========================================================================= */
        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp            /* local parameter area (16B aligned) */

        /* ---- save the arguments in the local area ----
           ( six pushes + 104 bytes => stack args are at 160(%rsp) ... ) */
        movq    %rdi,  0(%rsp)        /* ni */
        movq    %rsi,  8(%rsp)        /* nj */
        movq    %rdx, 16(%rsp)        /* nk */
        movq    %rcx, 24(%rsp)        /* nl */
        movq    %r8,  32(%rsp)        /* nm */
        movq    %r9,  72(%rsp)        /* E  */

        movq    160(%rsp), %rax       /* A */
        movq    %rax, 40(%rsp)
        movq    168(%rsp), %rax       /* B */
        movq    %rax, 48(%rsp)
        movq    184(%rsp), %rax       /* C */
        movq    %rax, 56(%rsp)
        movq    192(%rsp), %rax       /* D */
        movq    %rax, 64(%rsp)
        movq    176(%rsp), %rax       /* F */
        movq    %rax, 80(%rsp)
        movq    200(%rsp), %rax       /* G */
        movq    %rax, 88(%rsp)

        /* ---- E = A * B :   (ni x nk) * (nk x nj) -> (ni x nj) ---- */
        matmul  0(%rsp), 16(%rsp), 8(%rsp), 40(%rsp), 48(%rsp), 72(%rsp)

        /* ---- F = C * D :   (nj x nm) * (nm x nl) -> (nj x nl) ---- */
        matmul  8(%rsp), 32(%rsp), 24(%rsp), 56(%rsp), 64(%rsp), 80(%rsp)

        /* ---- G = E * F :   (ni x nj) * (nj x nl) -> (ni x nl) ---- */
        matmul  0(%rsp), 8(%rsp), 24(%rsp), 72(%rsp), 80(%rsp), 88(%rsp)

        vzeroupper
        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3
