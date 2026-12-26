/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * Each tstep is executed as two "half-steps": one reads the array in rdx
 * and writes the array in rcx, after which the two pointers are swapped.
 * A separate start-of-interior index (1) and end of the interior (n-1)
 * plus a vector-part limit 1 + ((n-2) & -4) are used, so that the vector
 * loop covers multiples of four interior elements and a scalar loop
 * handles the 0..3 remaining ones.  Only caller-saved registers are used.
 */

        .section .note.GNU-stack, "", @progbits

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        /* rdi = tsteps, rsi = n, rdx = source (A), rcx = dest (B) */

        addq    %rdi, %rdi              /* half-steps = 2 * tsteps        */
        testq   %rdi, %rdi
        jle     .Ldone                  /* nothing to do if tsteps <= 0   */

        leaq    -1(%rsi), %r9           /* r9 = n-1, exclusive end of      */
                                        /*     the interior                */
        leaq    -2(%rsi), %r8           /* r8 = n-2                        */
        andq    $-4, %r8                /* also round down to mult. of 4   */
        incq    %r8                     /* r8 = 1 + ((n-2) & -4):          */
                                        /*     vector loop bound           */

        vbroadcastsd .LC0(%rip), %ymm2  /* 3.0, 3.0, 3.0, 3.0              */

        .p2align 4
.Lhalf:                                 /* one relaxation half-step        */
        movq    $1, %rax                /* i = 1                           */

        .p2align 4
.Lvec:                                  /* i = 1, 5, 9, ... < r8           */
        cmpq    %r8, %rax
        jge     .Lscalar
        vmovupd  -8(%rdx,%rax,8), %ymm0 /* src[i-1 .. i+2]                 */
        vmovupd   (%rdx,%rax,8), %ymm1 /* src[i   .. i+3]                 */
        vaddpd   %ymm1, %ymm0, %ymm0    /* (a + b)                         */
        vmovupd   8(%rdx,%rax,8), %ymm1 /* src[i+1 .. i+4]                 */
        vaddpd   %ymm1, %ymm0, %ymm0    /* ((a + b) + c)                   */
        vdivpd   %ymm2, %ymm0, %ymm0    /* / 3.0                           */
        vmovupd  %ymm0, (%rcx,%rax,8)   /* dst[i .. i+3]                   */
        addq    $4, %rax
        jmp     .Lvec

        .p2align 4
.Lscalar:                               /* i from r8 up to n-2             */
        cmpq    %r9, %rax
        jge     .Lswap
        vmovsd  -8(%rdx,%rax,8), %xmm0  /* src[i-1]                        */
        vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
        vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm2, %xmm0, %xmm0     /* / 3.0 (xmm2 lane 0 is 3.0)      */
        vmovsd  %xmm0, (%rcx,%rax,8)    /* dst[i]                          */
        incq    %rax
        jmp     .Lscalar

.Lswap:
        xchgq   %rdx, %rcx              /* swap source and destination     */
        decq    %rdi                    /* one half-step done              */
        jg      .Lhalf

        vzeroupper
.Ldone:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  32
.LC0:
        .double 3.0
