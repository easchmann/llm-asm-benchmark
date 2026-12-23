/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 * Computes                     B <- alpha * A^T * B
 * with A an m x m unit lower triangular matrix and B an m x n matrix, both
 * stored row-major.
 *
 * Unit lower triangular means: element (i,i) of A is taken to be 1 (whatever
 * is stored there is ignored) and only the strictly lower entries A[k][i],
 * k > i, are used; the rest of A is ignored.  Hence (A^T)_{i,k} = A_{k,i} is
 * non-zero only for k >= i (and equals 1 for k = i), and therefore
 *
 *      B[i][j] <- alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] ).
 *
 * Sweeping i = 0 .. m-1 leaves the rows k > i untouched when row i is formed,
 * so the update is done fully in place; row i is first loaded into registers
 * and only written back after all contributions from rows below are added.
 *
 * x86-64 System V:
 *   m -> %rdi    n -> %rsi    alpha -> %xmm0    A -> %rdx    B -> %rcx
 *
 * Only SSE2/AVX/AVX2 instructions are used (no AVX-512, no calls).
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r13
        pushq   %r14
        pushq   %r15

        testq   %rdi, %rdi
        jle     .Lexit
        testq   %rsi, %rsi
        jle     .Lexit

        vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha (all lanes) */

        leaq    0(,%rsi,8), %r8         /* %r8  = n*8 : byte stride of a B row */
        leaq    0(,%rdi,8), %r9         /* %r9  = m*8 : byte stride of an A row */
        movq    %rcx, %r13              /* %r13 -> &B[i][0]                    */
        leaq    (%rdx,%r9), %r15        /* %r15 -> &A[i+1][i] (i=0 -> &A[1][0])*/
        leaq    -1(%rdi), %r14          /* rows below the diagonal, m-1-i      */
        /* %rdi is the row counter (rows left to process) */

        .p2align 4
.Lrow:
        movq    %r13, %rbx              /* %rbx -> &B[i][j] (current block)  */
        movq    %rsi, %rcx              /* elements left in this row         */

        /* ---- 32 element blocks (4 YMM accumulators) ------------------ */
        .p2align 4
.Lcol32:
        cmpq    $32, %rcx
        jb      .Lcol16

        vmovupd (%rbx), %ymm0
        vmovupd 32(%rbx), %ymm1
        vmovupd 64(%rbx), %ymm2
        vmovupd 96(%rbx), %ymm3

        movq    %r14, %r10              /* k counter                        */
        leaq    (%rbx,%r8), %rbp        /* -> &B[i+1][j]                    */
        movq    %r15, %r11              /* -> &A[i+1][i]                    */
        testq   %r10, %r10
        jz      .Le32

        .p2align 4
.Lk32:
        vbroadcastsd (%r11), %ymm4      /* a = A[k][i]                      */
        vmulpd  (%rbp), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%rbp), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  64(%rbp), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  96(%rbp), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    %r8, %rbp               /* next row of B                    */
        addq    %r9, %r11               /* next row of A                    */
        decq    %r10
        jnz     .Lk32

.Le32:
        vmulpd  %ymm15, %ymm0, %ymm0    /* * alpha                          */
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%rbx)
        vmovupd %ymm1, 32(%rbx)
        vmovupd %ymm2, 64(%rbx)
        vmovupd %ymm3, 96(%rbx)
        addq    $128, %rbx
        subq    $32, %rcx
        jmp     .Lcol32

        /* ---- 16 element blocks (2 YMM accumulators) ------------------ */
.Lcol16:
        cmpq    $16, %rcx
        jb      .Lcol8

        vmovupd (%rbx), %ymm0
        vmovupd 32(%rbx), %ymm1

        movq    %r14, %r10
        leaq    (%rbx,%r8), %rbp
        movq    %r15, %r11
        testq   %r10, %r10
        jz      .Le16

        .p2align 4
.Lk16:
        vbroadcastsd (%r11), %ymm4
        vmulpd  (%rbp), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vmulpd  32(%rbp), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    %r8, %rbp
        addq    %r9, %r11
        decq    %r10
        jnz     .Lk16

.Le16:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, (%rbx)
        vmovupd %ymm1, 32(%rbx)
        addq    $64, %rbx
        subq    $16, %rcx

        /* ---- 8 element block (1 YMM accumulator) --------------------- */
.Lcol8:
        cmpq    $8, %rcx
        jb      .Lcol1

        vmovupd (%rbx), %ymm0

        movq    %r14, %r10
        leaq    (%rbx,%r8), %rbp
        movq    %r15, %r11
        testq   %r10, %r10
        jz      .Le8

        .p2align 4
.Lk8:
        vbroadcastsd (%r11), %ymm4
        vmulpd  (%rbp), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %r8, %rbp
        addq    %r9, %r11
        decq    %r10
        jnz     .Lk8

.Le8:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rbx)
        addq    $32, %rbx
        subq    $8, %rcx

        /* ---- remaining elements (< 8), scalar ----------------------- */
.Lcol1:
        testq   %rcx, %rcx
        jz      .Lrowend

.Lsloop:
        vmovsd  (%rbx), %xmm0           /* B[i][j]                          */
        movq    %r14, %r10
        leaq    (%rbx,%r8), %rbp
        movq    %r15, %r11
        testq   %r10, %r10
        jz      .Lsend

        .p2align 4
.Lk1:
        vmovsd  (%r11), %xmm2           /* A[k][i]                          */
        vmovsd  (%rbp), %xmm3           /* B[k][j]                          */
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    %r8, %rbp
        addq    %r9, %r11
        decq    %r10
        jnz     .Lk1

.Lsend:
        vmulsd  %xmm15, %xmm0, %xmm0    /* * alpha (low lane of ymm15)      */
        vmovsd  %xmm0, (%rbx)
        addq    $8, %rbx
        decq    %rcx
        jnz     .Lsloop

        /* ---- next row of the outer loop ------------------------------ */
.Lrowend:
        addq    %r8, %r13               /* next row of B                    */
        addq    %r9, %r15               /* A pointer: next row ...          */
        addq    $8, %r15                /* ... and next column              */
        decq    %r14                    /* one row less below the diagonal  */
        decq    %rdi                    /* one row less to process          */
        jnz     .Lrow

.Lexit:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
