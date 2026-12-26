/* jacobi1d.S -- 1D Jacobi stencil, System V x86-64
 *
 * void jacobi1d(long tsteps /* rdi */, long n /* rsi */,
 *               double *A /* rdx */, double *B /* rcx */)
 *
 * The computation is done as 2*tsteps half-steps.  Each half-step reads
 * the interior (indices 1 .. n-2) of the array in rdx and writes the
 * array in rcx, then the two pointers are swapped:
 *   half-step 1: A -> B,  half-step 2: B -> A,  ...
 * After an even number of half-steps the final values are back in A and B.
 * Boundary elements 0 and n-1 are never written.
 *
 * Only caller-saved registers are used; no stack frame is needed.
 */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    addq    %rdi, %rdi              /* rdi = 2 * tsteps (half-step count) */
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    incq    %r8                     /* r8 = 1 + ((n-2) & -4): vector bound */
    leaq    -1(%rsi), %r9           /* r9 = n-1: end of interior */
    vbroadcastsd .Lthree(%rip), %ymm2   /* ymm2 = {3.0, 3.0, 3.0, 3.0} */

.Louter:                            /* one half-step per iteration */
    movq    $1, %rax                /* i = 1 */
    cmpq    %r8, %rax
    jge     .Lscatest               /* fewer than 4 interior elements */

    /* vector part: dst[i..i+3] = (src[i-1..i+2] + src[i..i+3]
     *                             + src[i+1..i+4]) / 3.0 */
.Lvec:
    vmovupd -8(%rdx,%rax,8), %ymm0  /* src[i-1] .. src[i+2] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0   /* + src[i] .. src[i+3] */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0  /* + src[i+1] .. src[i+4] */
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    /* dst[i] .. dst[i+3] */
    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvec

.Lscatest:                          /* scalar remainder: i < n-1 */
    cmpq    %r9, %rax
    jge     .Lswap
.Lscal:
    vmovsd  -8(%rdx,%rax,8), %xmm0  /* src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0   /* + src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0  /* + src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)    /* dst[i] */
    incq    %rax
    cmpq    %r9, %rax
    jl      .Lscal

.Lswap:                             /* source becomes destination */
    xchgq   %rdx, %rcx
    decq    %rdi
    jnz     .Louter

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
