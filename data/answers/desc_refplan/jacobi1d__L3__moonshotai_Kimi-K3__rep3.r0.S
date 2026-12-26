/* jacobi1d - 1D Jacobi stencil, x86-64, System V ABI
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Implemented as 2*tsteps half-steps; each half-step reads the array in
 * rdx (source) and writes the interior of the array in rcx (destination),
 * then the pointers are swapped (first A -> B, then B -> A, ...).
 * After an even number of half-steps the pointers are back to A and B.
 */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    add     %rdi, %rdi              /* rdi = 2 * tsteps: number of half-steps */
    lea     -1(%rsi), %r9           /* r9 = n - 1: scalar loop bound (i < n-1) */
    lea     -2(%rsi), %r8
    and     $-4, %r8
    add     $1, %r8                 /* r8 = 1 + ((n-2) & -4): vector loop bound */
    vbroadcastsd .LC3(%rip), %ymm2  /* ymm2 = {3.0, 3.0, 3.0, 3.0} */

.Lhalfstep:                         /* one half-step: rcx[i] = (rdx[i-1]+rdx[i]+rdx[i+1])/3 */
    mov     $1, %eax                /* i = 1 */

.Lvector:                           /* vector part: 4 interior elements per iteration */
    cmp     %r8, %rax               /* while (i < r8) */
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm0  /* src[i-1 .. i+2] */
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0     /* + src[i .. i+3] */
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0    /* + src[i+1 .. i+4] */
    vdivpd  %ymm2, %ymm0, %ymm0     /* / 3.0 */
    vmovupd %ymm0, (%rcx,%rax,8)    /* dst[i .. i+3] */
    add     $4, %rax
    jmp     .Lvector

.Lscalar:                           /* scalar part: remaining interior elements */
    cmp     %r9, %rax               /* while (i < n - 1) */
    jge     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0  /* src[i-1] */
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0     /* + src[i] */
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    /* + src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0     /* / 3.0 */
    vmovsd  %xmm0, (%rcx,%rax,8)    /* dst[i] */
    add     $1, %rax
    jmp     .Lscalar

.Lswap:
    xchg    %rdx, %rcx              /* next half-step reads what was just written */
    sub     $1, %rdi
    jne     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8, "aM", @progbits, 8
    .align 8
.LC3:
    .double 3.0

    .section .note.GNU-stack, "", @progbits
