/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64 ABI:
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Uses only SSE2 (baseline for x86-64). Each sweep is vectorized two
 * elements at a time, with a scalar tail. The addition order per element
 * is ((left + center) + right) / 3.0, matching the scalar reference
 * exactly. Elements 0 and n-1 of A and B are never written.
 *
 * Register use:
 *   r8  = remaining time steps
 *   r9  = n-1 (exclusive upper bound of the interior loop)
 *   r10 = A, r11 = B
 *   rax = loop index i (1 .. n-2)
 *   rsi = temporary for the loop-bound check
 *   xmm7 = {3.0, 3.0}
 */

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

/*
 * SWEEP src, dst
 *   for i = 1 .. n-2:  dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 */
    .macro SWEEP src, dst
    movq    $1, %rax                    /* i = 1 */
1:  leaq    2(%rax), %rsi               /* i+2 */
    cmpq    %r9, %rsi                   /* need i+2 <= n-1 for a pair */
    jg      2f
    movupd  -8(\src,%rax,8), %xmm0      /* src[i-1], src[i]   */
    movupd  (\src,%rax,8), %xmm1        /* src[i],   src[i+1] */
    addpd   %xmm1, %xmm0                /* (left + center)    */
    movupd  8(\src,%rax,8), %xmm2       /* src[i+1], src[i+2] */
    addpd   %xmm2, %xmm0                /* + right            */
    divpd   %xmm7, %xmm0                /* / 3.0              */
    movupd  %xmm0, (\dst,%rax,8)        /* dst[i], dst[i+1]   */
    addq    $2, %rax
    jmp     1b
2:  cmpq    %r9, %rax                   /* one element left?  */
    jge     3f
    movsd   -8(\src,%rax,8), %xmm0
    movsd   (\src,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(\src,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm7, %xmm0
    movsd   %xmm0, (\dst,%rax,8)
3:
    .endm

jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret                       /* nothing to do if tsteps <= 0 */

    movq    %rdi, %r8                   /* time-step counter */
    leaq    -1(%rsi), %r9               /* r9 = n-1 */
    movq    %rdx, %r10                  /* A */
    movq    %rcx, %r11                  /* B */

    movabsq $0x4008000000000000, %rax   /* IEEE-754 bits of 3.0 */
    movq    %rax, %xmm7
    unpcklpd %xmm7, %xmm7               /* xmm7 = {3.0, 3.0} */

.Ltime:
    SWEEP   %r10, %r11                  /* B[i] = avg3(A) */
    SWEEP   %r11, %r10                  /* A[i] = avg3(B) */
    decq    %r8
    jnz     .Ltime

.Lret:
    ret

    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
