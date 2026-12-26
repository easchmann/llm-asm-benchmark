/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each time step is done as two "half-steps" with swapped roles of
 * source and destination:
 *   half-step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   half-step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 * After an even number of half-steps the pointers are A and B again.
 *
 * Register use:
 *   rdi  = remaining half-steps (2 * tsteps)
 *   rdx  = source pointer, rcx = destination pointer (swapped each step)
 *   rax  = index i
 *   r8   = 1 + ((n-2) & -4)  (end of vectorised interior)
 *   r9   = n - 1             (end of interior, exclusive)
 *   ymm2 = broadcast of 3.0
 * Only caller-saved registers are touched.
 */

    .section .rodata
    .p2align 3
.LCthree:
    .double 3.0

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    addq    %rdi, %rdi              /* rdi = 2 * tsteps half-steps */
    vbroadcastsd .LCthree(%rip), %ymm2
    leaq    -2(%rsi), %r8
    andq    $-4, %r8                /* (n - 2) & -4 */
    addq    $1, %r8                 /* r8 = 1 + ((n-2) & -4) */
    leaq    -1(%rsi), %r9           /* r9 = n - 1 */

.Lhalfstep:
    movl    $1, %eax                /* i = 1 */

    /* vector part: four interior points per iteration */
.Lvec:
    cmpq    %r8, %rax
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0  /* src[i-1 .. i+2] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0   /* + src[i .. i+3] */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0  /* + src[i+1 .. i+4] */
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    /* dst[i .. i+3] */
    addq    $4, %rax
    jmp     .Lvec

    /* scalar remainder */
.Lscalar:
    cmpq    %r9, %rax
    jge     .Lnext
    vmovsd  -8(%rdx,%rax,8), %xmm0  /* src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   /* + src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  /* + src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)    /* dst[i] */
    addq    $1, %rax
    jmp     .Lscalar

.Lnext:
    xchgq   %rdx, %rcx              /* swap source and destination */
    subq    $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
