/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * x86-64 Linux, System V ABI, GNU assembler (AT&T syntax).
 * Uses SSE2 / AVX / AVX2 (no AVX-512).  Calls nothing, uses no stack.
 *
 * Registers:
 *   %rdi = tsteps (countdown)
 *   %rsi = n
 *   %rdx = A
 *   %rcx = B
 *   %r9  = count   = n-2  (number of interior points)
 *   %r11 = vcount  = (n-2) & ~3  (points processed 4-wide)
 *   %r8  = k       = index into interior points, 0-based
 *   %ymm4 = |3.0|3.0|3.0|3.0|     (%xmm4 low lane = 3.0 for scalar tail)
 */

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        leaq    -2(%rsi), %r9           /* r9  = n-2 = # interior points              */
        movq    %r9, %r11
        andq    $-4, %r11               /* r11 = (n-2) & ~3                           */
        vmovapd .Lc3(%rip), %ymm4       /* constant 3.0 in all four lanes             */

.Ltime:
        /* ---------------- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ------------------ */
        xorl    %r8d, %r8d              /* k = 0                                    */
        testq   %r11, %r11
        je      .Lb_tail

        .p2align 4
.Lb_vec:
        vmovupd (%rdx,%r8,8), %ymm0             /* A[k   .. k+3]  (= A[i-1 .. i+2])  */
        vaddpd  8(%rdx,%r8,8), %ymm0, %ymm0
        vaddpd  16(%rdx,%r8,8), %ymm0, %ymm0
        vdivpd  %ymm4, %ymm0, %ymm0             /* sum / 3.0                          */
        vmovupd %ymm0, 8(%rcx,%r8,8)            /* B[k+1 .. k+4]  (= B[i .. i+3])    */
        addq    $4, %r8
        cmpq    %r11, %r8
        jb      .Lb_vec

.Lb_tail:
        cmpq    %r9, %r8
        jae     .Lb_done
        vmovsd  (%rdx,%r8,8), %xmm0             /* A[i-1]                            */
        vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0     /* + A[i]                            */
        vaddsd  16(%rdx,%r8,8), %xmm0, %xmm0    /* + A[i+1]                          */
        vdivsd  %xmm4, %xmm0, %xmm0             /* / 3.0                             */
        vmovsd  %xmm0, 8(%rcx,%r8,8)            /* B[i]                              */
        addq    $1, %r8
        jmp     .Lb_tail
.Lb_done:

        /* ---------------- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ------------------ */
        xorl    %r8d, %r8d
        testq   %r11, %r11
        je      .La_tail

        .p2align 4
.La_vec:
        vmovupd (%rcx,%r8,8), %ymm0             /* B[k   .. k+3]  (= B[i-1 .. i+2])  */
        vaddpd  8(%rcx,%r8,8), %ymm0, %ymm0
        vaddpd  16(%rcx,%r8,8), %ymm0, %ymm0
        vdivpd  %ymm4, %ymm0, %ymm0             /* sum / 3.0                          */
        vmovupd %ymm0, 8(%rdx,%r8,8)            /* A[k+1 .. k+4]  (= A[i .. i+3])    */
        addq    $4, %r8
        cmpq    %r11, %r8
        jb      .La_vec

.La_tail:
        cmpq    %r9, %r8
        jae     .La_done
        vmovsd  (%rcx,%r8,8), %xmm0             /* B[i-1]                            */
        vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0     /* + B[i]                            */
        vaddsd  16(%rcx,%r8,8), %xmm0, %xmm0    /* + B[i+1]                          */
        vdivsd  %xmm4, %xmm0, %xmm0             /* / 3.0                             */
        vmovsd  %xmm0, 8(%rdx,%r8,8)            /* A[i]                              */
        addq    $1, %r8
        jmp     .La_tail
.La_done:

        decq    %rdi
        jnz     .Ltime

        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.Lc3:
        .double 3.0, 3.0, 3.0, 3.0

        .section .note.GNU-stack,"",@progbits
