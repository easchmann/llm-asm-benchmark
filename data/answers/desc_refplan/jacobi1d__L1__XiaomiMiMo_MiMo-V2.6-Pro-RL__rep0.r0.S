/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * One iteration of the reference loop is treated as two half-steps
 * (A -> B, then B -> A).  Each half-step reads from the source pointer
 * and writes to the destination pointer; the two pointers are swapped
 * after every half step, so after 2*tsteps half-steps A and B are back
 * to their roles.
 *
 * Only indices 1 .. n-2 are ever written in either array.
 */

    .text
    .p2align 4
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    salq    $1, %rdi                    /* rdi = 2 * tsteps (number of half-steps) */

    leaq    -1(%rsi), %r9               /* r9 = n - 1: first interior index not written */
    leaq    -2(%rsi), %r8               /* n - 2 interior elements */
    andq    $-4, %r8                    /* round down to a multiple of 4 */
    addq    $1, %r8                     /* r8 = 1 + ((n-2) & -4): end of vector part */

    vbroadcastsd .LC0(%rip), %ymm2      /* ymm2 = 3.0 in all four lanes */
    vmovsd  .LC0(%rip), %xmm4           /* xmm4 = 3.0 (scalar) */

    .p2align 4
.Lhalf:
    /*
     * Vector part: for i = 1, 5, 9, ... while i < r8, four interior
     * elements at once.  Loads cover src[i-1 .. i+2], src[i .. i+3],
     * src[i+1 .. i+4]; the largest index read is n-1 and the largest
     * index written is n-2.
     */
    movq    $1, %rax                    /* i = 1 */

    .p2align 4
.Lvec:
    cmpq    %r8, %rax
    jae     .Lsca

    vmovupd -8(%rdx,%rax,8), %ymm0      /* src[i-1 .. i+2] */
    vmovupd   (%rdx,%rax,8), %ymm1      /* src[i   .. i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0         /* (src[i-1]+src[i]) .. */
    vmovupd  8(%rdx,%rax,8), %ymm1      /* src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0         /* .. + src[i+1]  (left to right) */
    vdivpd  %ymm2, %ymm0, %ymm0         /* / 3.0 */
    vmovupd %ymm0, (%rcx,%rax,8)        /* dst[i .. i+3] */

    addq    $4, %rax
    jmp     .Lvec

    .p2align 4
.Lsca:
    /*
     * Scalar part: the remaining interior elements, i = r8 .. n-2.
     */
    movq    %r8, %rax

    .p2align 4
.Lscalar:
    cmpq    %r9, %rax
    jae     .Ldone_half

    vmovsd  -8(%rdx,%rax,8), %xmm0      /* src[i-1] */
    vmovsd    (%rdx,%rax,8), %xmm1      /* src[i]   */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd   8(%rdx,%rax,8), %xmm1      /* src[i+1] */
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0         /* / 3.0 */
    vmovsd  %xmm0, (%rcx,%rax,8)        /* dst[i]   */

    addq    $1, %rax
    jmp     .Lscalar

.Ldone_half:
    xchgq   %rdx, %rcx                  /* swap source and destination */
    decq    %rdi
    jnz     .Lhalf

    vzeroupper
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.LC0:
    .double 3.0
