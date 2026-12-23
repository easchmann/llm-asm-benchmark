/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * System V AMD64:  tsteps = %rdi, n = %rsi, A = %rdx, B = %rcx.
 * Elements 0 and n-1 of both arrays are never written (fixed boundaries).
 * Clobbers: %rax, %r8, %r9, %rdi, %xmm0-%xmm2, %ymm0-%ymm2, %ymm15.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

        .p2align 5
jacobi1d:
        vmovupd .LCthree(%rip), %ymm15          /* {3.0, 3.0, 3.0, 3.0} */

        testq   %rdi, %rdi                      /* no time steps -> nothing to do */
        jle     .Lret

.Ltime_loop:
        /* ---- B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---- */
        movq    %rsi, %rax
        subq    $2, %rax                        /* m = n - 2 interior outputs     */
        movq    %rax, %r8
        andq    $-4, %r8                        /* outputs done by vector code    */
        shlq    $3, %r8                         /* ... as a byte count (q end)    */
        xorl    %r9d, %r9d                      /* q = 8*(i-1), first output      */
        .p2align 4
.LvecAB:
        cmpq    %r8, %r9
        jae     .LtailAB
        vmovupd   (%rdx,%r9), %ymm0             /* A[i-1 .. i+2] */
        vmovupd  8(%rdx,%r9), %ymm1             /* A[i   .. i+3] */
        vmovupd 16(%rdx,%r9), %ymm2             /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0             /* (A[i-1] + A[i])               */
        vaddpd  %ymm0, %ymm2, %ymm0             /* + A[i+1]                      */
        vdivpd  %ymm15, %ymm0, %ymm0            /* / 3.0                         */
        vmovupd %ymm0, 8(%rcx,%r9)              /* B[i .. i+3] */
        addq    $32, %r9
        jmp     .LvecAB
.LtailAB:
        shlq    $3, %rax                        /* 8*m = end of interior */
        .p2align 4
.LscAB:
        cmpq    %rax, %r9
        jae     .LdoneAB
        vmovsd    (%rdx,%r9), %xmm0             /* A[i-1] */
        vaddsd  8(%rdx,%r9), %xmm0, %xmm0       /* + A[i]  */
        vaddsd 16(%rdx,%r9), %xmm0, %xmm0       /* + A[i+1]*/
        vdivsd  %xmm15, %xmm0, %xmm0            /* / 3.0   */
        vmovsd  %xmm0, 8(%rcx,%r9)              /* B[i] */
        addq    $8, %r9
        jmp     .LscAB
.LdoneAB:

        /* ---- A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---- */
        movq    %rsi, %rax
        subq    $2, %rax                        /* m = n - 2 interior outputs     */
        movq    %rax, %r8
        andq    $-4, %r8                        /* outputs done by vector code    */
        shlq    $3, %r8                         /* ... as a byte count (q end)    */
        xorl    %r9d, %r9d                      /* q = 8*(i-1), first output      */
        .p2align 4
.LvecBA:
        cmpq    %r8, %r9
        jae     .LtailBA
        vmovupd   (%rcx,%r9), %ymm0             /* B[i-1 .. i+2] */
        vmovupd  8(%rcx,%r9), %ymm1             /* B[i   .. i+3] */
        vmovupd 16(%rcx,%r9), %ymm2             /* B[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0             /* (B[i-1] + B[i])               */
        vaddpd  %ymm0, %ymm2, %ymm0             /* + B[i+1]                      */
        vdivpd  %ymm15, %ymm0, %ymm0            /* / 3.0                         */
        vmovupd %ymm0, 8(%rdx,%r9)              /* A[i .. i+3] */
        addq    $32, %r9
        jmp     .LvecBA
.LtailBA:
        shlq    $3, %rax                        /* 8*m = end of interior */
        .p2align 4
.LscBA:
        cmpq    %rax, %r9
        jae     .LdoneBA
        vmovsd    (%rcx,%r9), %xmm0             /* B[i-1] */
        vaddsd  8(%rcx,%r9), %xmm0, %xmm0       /* + B[i]  */
        vaddsd 16(%rcx,%r9), %xmm0, %xmm0       /* + B[i+1]*/
        vdivsd  %xmm15, %xmm0, %xmm0            /* / 3.0   */
        vmovsd  %xmm0, 8(%rdx,%r9)              /* A[i] */
        addq    $8, %r9
        jmp     .LscBA
.LdoneBA:

        decq    %rdi
        jne     .Ltime_loop
.Lret:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section        .rodata
        .p2align 5
.LCthree:
        .double 3.0, 3.0, 3.0, 3.0

        .section        .note.GNU-stack,"",@progbits
