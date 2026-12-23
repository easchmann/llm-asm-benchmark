/*
 * mm3 - three chained double-precision matrix multiplications
 *
 *   E = A * B      A (ni x nk) * B (nk x nj)  ->  E (ni x nj)
 *   F = C * D      C (nj x nm) * D (nm x nl)  ->  F (nj x nl)
 *   G = E * F      E (ni x nj) * F (nj x nl)  ->  G (ni x nl)
 *
 * All matrices are row major.  E and F are used as scratch space (they are
 * produced and consumed by this function), G is written in full.
 *
 * Method: for one output row, 4 adjacent output columns are accumulated at
 * once.  Because B is row major, the 4 doubles of a row of B that belong to
 * those columns are contiguous, so a plain 256 bit load is enough.  A single
 * scalar of the A row is broadcast into a 256 bit register.  The k loop is
 * unrolled by 4 with four independent accumulators so that the load latency
 * is hidden and the loop is throughput bound.  A trailing block with 1..3
 * valid columns is done with masked vector loads/stores (vmaskmovpd), which
 * never touch memory on the masked off lanes, hence no matrix overruns.
 *
 * Everything is AVX / AVX2, no AVX-512, no library calls.
 */

        .macro  mmul_kernel
        /*
         * rdi = number of output rows M   (>= 1)
         * rsi = inner dimension K         (>= 1)
         * rdx = number of output columns N(>= 1)
         * r8  = &A[0][0]   (A is M x K, row stride K)
         * r9  = &B[0][0]   (B is K x N, row stride N)
         * r10 = &O[0][0]   (O is M x N, row stride N)
         *
         * Clobbers : rax, rbx, rcx, rdx, rsi, rdi, r8-r15, ymm0-ymm12
         */
        movq    %rdx, %r14
        shlq    $3, %r14                /* r14 = N*8  (row stride in bytes) */

1:      /* ---------------- one output row ---------------- */
        movq    %rdx, %r12              /* columns left in this row         */
        movq    %r9,  %r11              /* &B[0][col]                       */
        movq    %r10, %r15              /* &O[row][col]                     */

2:      /* ---------------- column loop ---------------- */
        testq   %r12, %r12
        jle     8f                      /* row finished                     */
        cmpq    $4, %r12
        jb      6f                      /* 1..3 columns -> masked tail      */

        /* ---- full 4 column block: unmasked vector kernel ---- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r8,  %rbx              /* &A[row][k]                       */
        movq    %r11, %rcx              /* &B[k][col]                       */
        movq    %rsi, %rax              /* k counter                        */
        cmpq    $4, %rax
        jb      4f

3:      /* ---- k loop, 4 iterations at a time ---- */
        vbroadcastsd  0(%rbx), %ymm4
        vmovupd  0(%rcx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0

        vbroadcastsd  8(%rbx), %ymm6
        vmovupd  0(%rcx,%r14,1), %ymm7
        vmulpd  %ymm7, %ymm6, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        vbroadcastsd 16(%rbx), %ymm8
        vmovupd  0(%rcx,%r14,2), %ymm9
        vmulpd  %ymm9, %ymm8, %ymm9
        vaddpd  %ymm9, %ymm2, %ymm2

        leaq    (%rcx,%r14,2), %r13
        addq    %r14, %r13              /* &B[k+3][col]                     */
        vbroadcastsd 24(%rbx), %ymm10
        vmovupd (%r13), %ymm11
        vmulpd  %ymm11, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3

        addq    $32, %rbx
        leaq    (%rcx,%r14,4), %rcx     /* rcx += 4 row strides             */
        subq    $4, %rax
        cmpq    $4, %rax
        jae     3b

4:      /* ---- k tail, 0..3 remaining iterations ---- */
        testq   %rax, %rax
        jz      5f
        vbroadcastsd (%rbx), %ymm4
        vmovupd (%rcx), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %rbx
        addq    %r14, %rcx
        decq    %rax
        jnz     4b

5:      /* ---- combine accumulators and store the 4 columns ---- */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd %ymm0, (%r15)
        addq    $32, %r15
        addq    $32, %r11
        subq    $4, %r12
        jmp     2b

6:      /* ---- masked tail block: r12 = 1..3 valid columns ---- */
        leaq    masktab(%rip), %r13
        leaq    -32(%r13,%r12,32), %r13 /* mask entry for r12 lanes         */
        vmovdqu (%r13), %ymm12

        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r8,  %rbx
        movq    %r11, %rcx
        movq    %rsi, %rax
7:
        vbroadcastsd (%rbx), %ymm4
        vmaskmovpd (%rcx), %ymm12, %ymm5
        vmulpd  %ymm5, %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    $8, %rbx
        addq    %r14, %rcx
        decq    %rax
        jnz     7b
        vmaskmovpd %ymm0, %ymm12, (%r15)

8:      /* ---- next row ---- */
        leaq    (%r8,%rsi,8), %r8       /* A row -> next row (K doubles)    */
        addq    %r14, %r10              /* O row -> next row (N doubles)    */
        decq    %rdi
        jnz     1b
        .endm


        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp              /* 6*8 + 104 = 152 => args at +160  */

        /* ---- copy the arguments into local slots ---- */
        movq    %rdi,  0(%rsp)          /* ni                               */
        movq    %rsi,  8(%rsp)          /* nj                               */
        movq    %rdx, 16(%rsp)          /* nk                               */
        movq    %rcx, 24(%rsp)          /* nl                               */
        movq    %r8,  32(%rsp)          /* nm                               */
        movq    %r9,  40(%rsp)          /* E                                */
        movq    160(%rsp), %rax         /* A                                */
        movq    %rax, 48(%rsp)
        movq    168(%rsp), %rax         /* B                                */
        movq    %rax, 56(%rsp)
        movq    176(%rsp), %rax         /* F                                */
        movq    %rax, 64(%rsp)
        movq    184(%rsp), %rax         /* C                                */
        movq    %rax, 72(%rsp)
        movq    192(%rsp), %rax         /* D                                */
        movq    %rax, 80(%rsp)
        movq    200(%rsp), %rax         /* G                                */
        movq    %rax, 88(%rsp)

        /* =================  E = A * B  (ni x nk) * (nk x nj)  ================= */
        movq     0(%rsp), %rdi          /* rows  = ni                       */
        movq    16(%rsp), %rsi          /* K     = nk                       */
        movq     8(%rsp), %rdx          /* cols  = nj                       */
        movq    48(%rsp), %r8           /* A                                 */
        movq    56(%rsp), %r9           /* B                                 */
        movq    40(%rsp), %r10          /* result: E                         */
        mmul_kernel

        /* =================  F = C * D  (nj x nm) * (nm x nl)  ================= */
        movq     8(%rsp), %rdi          /* rows  = nj                       */
        movq    32(%rsp), %rsi          /* K     = nm                       */
        movq    24(%rsp), %rdx          /* cols  = nl                       */
        movq    72(%rsp), %r8           /* C                                 */
        movq    80(%rsp), %r9           /* D                                 */
        movq    64(%rsp), %r10          /* result: F                         */
        mmul_kernel

        /* =================  G = E * F  (ni x nj) * (nj x nl)  ================= */
        movq     0(%rsp), %rdi          /* rows  = ni                       */
        movq     8(%rsp), %rsi          /* K     = nj                       */
        movq    24(%rsp), %rdx          /* cols  = nl                       */
        movq    40(%rsp), %r8           /* E                                 */
        movq    64(%rsp), %r9           /* F                                 */
        movq    88(%rsp), %r10          /* result: G                         */
        mmul_kernel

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


        .section .rodata
        .balign 32
masktab:                        /* masks for 1, 2, 3 and 4 valid lanes   */
        .quad   -1,  0,  0,  0
        .quad   -1, -1,  0,  0
        .quad   -1, -1, -1,  0
        .quad   -1, -1, -1, -1

        .section .note.GNU-stack,"",@progbits
