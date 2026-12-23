/* jacobi1d(long tsteps, long n, double *A, double *B)
 * rdi = tsteps, rsi = n, rdx = A, rcx = B  (System V AMD64)
 *
 * Implemented as 2*tsteps half-steps.  Each half-step reads the
 * source array in rdx and writes the destination array in rcx;
 * the two pointers are swapped afterwards, so pass 1 is A->B,
 * pass 2 is B->A, etc.  Only indices 1 .. n-2 are ever written.
 *
 * Register use:
 *   rdi  = half-steps remaining (2*tsteps)
 *   rsi  = n
 *   rdx  = source pointer
 *   rcx  = destination pointer
 *   rax  = index i
 *   r8   = vector loop end: 1 + ((n-2) & -4), i.e. 1 + (count of
 *          interior elements rounded down to a multiple of 4)
 *   r9   = scalar loop end: n-1
 *   ymm2 = 3.0 broadcast to all four lanes
 */

    .section .rodata
    .align 8
.LC0:
    .double 3.0

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    addq    %rdi, %rdi              /* rdi = 2 * tsteps half-steps */
    leaq    -2(%rsi), %r8
    andq    $-4, %r8                /* (n-2) rounded down to a multiple of 4 */
    incq    %r8                     /* r8 = 1 + ((n-2) & -4) */
    leaq    -1(%rsi), %r9           /* r9 = n-1 */
    vbroadcastsd .LC0(%rip), %ymm2  /* ymm2 = {3.0, 3.0, 3.0, 3.0} */

.Lhalfstep:
    movl    $1, %eax                /* i = 1 */

    /* vector part: dst[i..i+3] = (src[i-1..i+2] + src[i..i+3]
     *                            + src[i+1..i+4]) / 3.0          */
.Lvloop:
    cmpq    %r8, %rax               /* while (i < r8) */
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0  /* src[i-1 .. i+2] */
    vaddpd  (%rdx,%rax,8),  %ymm0, %ymm0   /* + src[i .. i+3]  */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0   /* + src[i+1 .. i+4] */
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    /* dst[i .. i+3] */
    addq    $4, %rax
    jmp     .Lvloop

    /* scalar part: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
.Lscalar:
    cmpq    %r9, %rax               /* while (i < n-1) */
    jge     .Lnext
    vmovsd  -8(%rdx,%rax,8), %xmm0  /* src[i-1] */
    vaddsd  (%rdx,%rax,8),  %xmm0, %xmm0   /* + src[i]   */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0   /* + src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)    /* dst[i] */
    addq    $1, %rax
    jmp     .Lscalar

.Lnext:
    xchgq   %rdx, %rcx              /* swap source/destination roles */
    subq    $1, %rdi
    jg      .Lhalfstep

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
