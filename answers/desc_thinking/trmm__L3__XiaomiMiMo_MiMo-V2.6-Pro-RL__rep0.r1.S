/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   B := alpha * A^T * B
 *
 * A : m x m, unit lower triangular (row-major, only A[k][i], k > i, used)
 * B : m x n (row-major), overwritten in place.
 *
 *   B[i][j] := alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * Row i is formed from rows k > i, which are untouched as long as i is
 * processed from top to bottom, so the update is done fully in place.
 *
 * System V ABI:  %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B
 *
 * Only SSE2/AVX/AVX2 instructions are used - no calls, no AVX-512.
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

        vbroadcastsd %xmm0, %ymm15          /* ymm15 = alpha in every lane */

        leaq    0(,%rsi,8), %r8             /* 8*n : bytes per B row        */
        leaq    0(,%rdi,8), %r9             /* 8*m : bytes per A row        */
        movq    %rcx, %r13                  /* r13 = &B[i][0]               */
        leaq    (%rdx,%r9), %r15            /* r15 = &A[1][0]  (i == 0)     */
        leaq    -1(%rdi), %r14              /* r14 = # rows below diag.     */

        .p2align 4
.Lrow:
        movq    %r13, %rbx                  /* rbx = &B[i][j]               */
        movq    %rsi, %rcx                  /* rcx = doubles left in row i  */

        /* ---- 16 doubles : 4 YMM accumulators (128 bytes) ------------ */
        .p2align 4
.Lcol16:
        cmpq    $16, %rcx
        jb      .Lcol8

        vmovupd   (%rbx),   %ymm0
        vmovupd  32(%rbx),  %ymm1
        vmovupd  64(%rbx),  %ymm2
        vmovupd  96(%rbx),  %ymm3

        movq    %r14, %r10                  /* k counter                    */
        leaq    (%rbx,%r8), %rbp            /* -> &B[i+1][j]                */
        movq    %r15, %r11                  /* -> &A[i+1][i]                */
        testq   %r10, %r10
        jz      .Le16

        .p2align 4
.Lk16:
        vbroadcastsd (%r11), %ymm4          /* a = A[k][i]                  */
        vmulpd   (%rbp),  %ymm4, %ymm5
        vaddpd   %ymm5,  %ymm0, %ymm0
        vmulpd  32(%rbp), %ymm4, %ymm5
        vaddpd   %ymm5,  %ymm1, %ymm1
        vmulpd  64(%rbp), %ymm4, %ymm5
        vaddpd   %ymm5,  %ymm2, %ymm2
        vmulpd  96(%rbp), %ymm4, %ymm5
        vaddpd   %ymm5,  %ymm3, %ymm3
        addq    %r8, %rbp                   /* next row of B                */
        addq    %r9, %r11                   /* next row of A                */
        decq    %r10
        jnz     .Lk16

.Le16:
        vmulpd  %ymm15, %ymm0, %ymm0        /* scale by alpha               */
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd   %ymm0,   (%rbx)
        vmovupd   %ymm1,  32(%rbx)
        vmovupd   %ymm2,  64(%rbx)
        vmovupd   %ymm3,  96(%rbx)
        addq    $128, %rbx
        subq    $16, %rcx
        jmp     .Lcol16

        /* ---- 8 doubles : 2 YMM accumulators (64 bytes) -------------- */
.Lcol8:
        cmpq    $8, %rcx
        jb      .Lcol4

        vmovupd   (%rbx),  %ymm0
        vmovupd  32(%rbx), %ymm1

        movq    %r14, %r10
        leaq    (%rbx,%r8), %rbp
        movq    %r15, %r11
        testq   %r10, %r10
        jz      .Le8

        .p2align 4
.Lk8:
        vbroadcastsd (%r11), %ymm4
        vmulpd   (%rbp),  %ymm4, %ymm5
        vaddpd   %ymm5,  %ymm0, %ymm0
        vmulpd  32(%rbp), %ymm4, %ymm5
        vaddpd   %ymm5,  %ymm1, %ymm1
        addq    %r8, %rbp
        addq    %r9, %r11
        decq    %r10
        jnz     .Lk8

.Le8:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm1, %ymm1
        vmovupd   %ymm0,  (%rbx)
        vmovupd   %ymm1, 32(%rbx)
        addq    $64, %rbx
        subq    $8, %rcx
        jmp     .Lcol8

        /* ---- 4 doubles : 1 YMM accumulator (32 bytes) --------------- */
.Lcol4:
        cmpq    $4, %rcx
        jb      .Lcol1

        vmovupd   (%rbx), %ymm0

        movq    %r14, %r10
        leaq    (%rbx,%r8), %rbp
        movq    %r15, %r11
        testq   %r10, %r10
        jz      .Le4

        .p2align 4
.Lk4:
        vbroadcastsd (%r11), %ymm4
        vmulpd   (%rbp), %ymm4, %ymm5
        vaddpd   %ymm5, %ymm0, %ymm0
        addq    %r8, %rbp
        addq    %r9, %r11
        decq    %r10
        jnz     .Lk4

.Le4:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd   %ymm0, (%rbx)
        addq    $32, %rbx
        subq    $4, %rcx
        jmp     .Lcol4

        /* ---- remaining 0..3 doubles, scalar ------------------------- */
.Lcol1:
        testq   %rcx, %rcx
        jz      .Lrowend

        .p2align 4
.Lsloop:
        vmovsd  (%rbx), %xmm0               /* B[i][j]                      */
        movq    %r14, %r10
        leaq    (%rbx,%r8), %rbp
        movq    %r15, %r11
        testq   %r10, %r10
        jz      .Lsend

        .p2align 4
.Lk1:
        vmovsd  (%r11), %xmm2               /* A[k][i]                      */
        vmulsd  (%rbp), %xmm2, %xmm2        /* A[k][i] * B[k][j]            */
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    %r8, %rbp
        addq    %r9, %r11
        decq    %r10
        jnz     .Lk1

.Lsend:
        vmulsd  %xmm15, %xmm0, %xmm0        /* * alpha (lane 0 of ymm15)    */
        vmovsd  %xmm0, (%rbx)
        addq    $8, %rbx
        decq    %rcx
        jnz     .Lsloop

        /* ---- next row of the outer loop ----------------------------- */
.Lrowend:
        addq    %r8, %r13                   /* next row of B                */
        addq    %r9, %r15                   /* next row of A ...            */
        addq    $8, %r15                    /* ... and the next column      */
        decq    %r14                        /* one row fewer below diagonal */
        decq    %rdi                        /* one row fewer to process     */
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
