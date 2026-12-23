/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B   (System V AMD64)
 *
 * Strategy: 2*tsteps half-steps.  Each half-step reads the interior of the
 * source array (starting as A) and writes the interior of the destination
 * array (starting as B) with the 5-point average scaled by 0.2, then the
 * two array pointers are swapped.  AVX (256-bit, unaligned) is used for
 * groups of 4 columns, scalar SSE for the remainder of each row.
 */
    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    pushq   %rbx
    pushq   %r12
    vbroadcastsd .LC0(%rip), %ymm15   /* ymm15 = {0.2, 0.2, 0.2, 0.2} */
    addq    %rdi, %rdi                /* rdi = 2*tsteps half-steps */

.Lhalf:
    /* per half-step: set row pointers to row 1 and its neighbours */
    leaq    (,%rsi,8), %rax           /* rax = 8*n  (row pitch in bytes) */
    leaq    (%rdx,%rax), %r10         /* r10 = &src[1][0]   (row i)   */
    movq    %rdx, %rbx                /* rbx = &src[0][0]   (row i-1) */
    leaq    (%r10,%rax), %r12         /* r12 = &src[2][0]   (row i+1) */
    leaq    (%rcx,%rax), %r11         /* r11 = &dst[1][0]   (row i)   */
    movq    $1, %r8                   /* i = 1 */

.Lrow:
    /* vector loop bound: rax = 1 + ((n-2) & -4) */
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    addq    $1, %rax
    movq    $1, %r9                   /* j = 1 */
.Lvecchk:
    cmpq    %rax, %r9
    jge     .Lvecend
    vmovupd (%r10,%r9,8), %ymm0       /* centre  A[i][j]   */
    vaddpd  -8(%r10,%r9,8), %ymm0, %ymm0   /* + left   A[i][j-1] */
    vaddpd  8(%r10,%r9,8), %ymm0, %ymm0    /* + right  A[i][j+1] */
    vaddpd  (%r12,%r9,8), %ymm0, %ymm0     /* + down   A[i+1][j] */
    vaddpd  (%rbx,%r9,8), %ymm0, %ymm0     /* + up     A[i-1][j] */
    vmulpd  %ymm15, %ymm0, %ymm0      /* * 0.2 */
    vmovupd %ymm0, (%r11,%r9,8)       /* B[i][j] = ...   */
    addq    $4, %r9
    jmp     .Lvecchk
.Lvecend:
    /* scalar remainder, same summation order */
    leaq    -1(%rsi), %rax            /* bound n-1 */
.Lscalchk:
    cmpq    %rax, %r9
    jge     .Lrowend
    vmovsd  (%r10,%r9,8), %xmm0
    vaddsd  -8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  8(%r10,%r9,8), %xmm0, %xmm0
    vaddsd  (%r12,%r9,8), %xmm0, %xmm0
    vaddsd  (%rbx,%r9,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r9,8)
    addq    $1, %r9
    jmp     .Lscalchk
.Lrowend:
    /* advance the four row pointers by one row (8*n bytes) */
    leaq    (,%rsi,8), %rax
    addq    %rax, %r10
    addq    %rax, %rbx
    addq    %rax, %r12
    addq    %rax, %r11
    addq    $1, %r8
    leaq    -1(%rsi), %rax
    cmpq    %rax, %r8                 /* while (i < n-1) */
    jl      .Lrow

    xchgq   %rdx, %rcx                /* swap source and destination */
    subq    $1, %rdi
    jne     .Lhalf

    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
