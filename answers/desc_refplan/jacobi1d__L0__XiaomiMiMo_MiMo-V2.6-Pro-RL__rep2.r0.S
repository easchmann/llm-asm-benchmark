/* jacobi1d — x86-64 AVX implementation (System V, GNU assembler / AT&T syntax).
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * Each iteration consists of two half-steps (A->B, then B->A).  We run
 * 2*tsteps half-steps, swapping the source/destination pointers after each
 * one, so the pointer pair returns to (A,B) at the end.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B (all caller-saved) */

    shlq    $1, %rdi                 /* half-step count = 2 * tsteps          */
    leaq    -1(%rsi), %r9            /* r9 = n-1  : exclusive end of interior */
    leaq    -2(%rsi), %r8            /* r8 = n-2  : #interior elements        */
    andq    $-4, %r8                 /* round down to a multiple of 4         */
    incq    %r8                      /* r8 = 1 + ((n-2) & -4) : vector end    */

    vbroadcastsd .Lthree(%rip), %ymm2   /* ymm2 = {3.0, 3.0, 3.0, 3.0}       */

.Lhalf:
    movq    $1, %rax                 /* i = 1                                 */

    /* ---- vector part: 4 interior elements per iteration ------------------ */
.Lvec:
    cmpq    %r8, %rax
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0        /* src[i-1 .. i+2]                 */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0   /* + src[i   .. i+3]               */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0  /* + src[i+1 .. i+4]               */
    vdivpd  %ymm2, %ymm0, %ymm0           /* / 3.0                           */
    vmovupd %ymm0, (%rcx,%rax,8)          /* dst[i .. i+3]                   */
    addq    $4, %rax
    jmp     .Lvec

    /* ---- scalar part: remaining interior elements ------------------------ */
.Lscalar:
    cmpq    %r9, %rax                /* while (i < n-1)                       */
    jge     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar

    /* ---- one half-step done: swap source and destination ----------------- */
.Lswap:
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Lhalf

    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata,"a",@progbits
    .align  8
.Lthree:
    .double 3.0
