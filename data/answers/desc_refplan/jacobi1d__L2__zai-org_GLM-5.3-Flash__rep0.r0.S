/* jacobi1d: 3-point Jacobi stencil, two half-steps per time step.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: tsteps -> rdi, n -> rsi, A -> rdx, B -> rcx
 *
 * Each time step is split into two half-steps:
 *   half-step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0,  1 <= i <= n-2
 *   half-step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0,  1 <= i <= n-2
 * The source and destination pointers are swapped between half-steps, so
 * after an even number of half-steps rdx=A, rcx=B again.  Elements 0 and
 * n-1 are never written.
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    /* rdi = number of half-steps = 2 * tsteps */
    add     %rdi, %rdi

    /* r9 = n - 1 (one-past end of the interior) */
    lea     -1(%rsi), %r9

    /* r8 = 1 + ((n - 2) & -4): one-past end of the vectorized interior.
     * Interior indices run 1 .. n-2; the vector part handles 4-element
     * chunks aligned to i = 1, 5, 9, ...  With r8 as the exclusive end,
     * the last chunk reads at most index r8-1 <= n-2, so no access past
     * the final element occurs. */
    mov     %rsi, %r8
    sub     $2, %r8
    and     $-4, %r8
    inc     %r8

    /* ymm2 = broadcast 3.0 (low lane doubles as the scalar divisor) */
    vbroadcastsd    .LC0(%rip), %ymm2

.Lhalf_step:
    test    %rdi, %rdi
    je      .Ldone

    mov     $1, %rax                /* i = 1 */

    /* ---- vector part: i in [1, r8), step 4 ---- */
    cmp     %r8, %rax
    jae     .Lscalar
.Lvec:
    vmovupd -8(%rdx,%rax,8), %ymm0          /* src[i-1 .. i+2] */
    vmovupd 0(%rdx,%rax,8),  %ymm1          /* src[i   .. i+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8),  %ymm1          /* src[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, 0(%rcx,%rax,8)           /* dst[i .. i+3]   */
    add     $4, %rax
    cmp     %r8, %rax
    jb      .Lvec

    /* ---- scalar tail: i in [r8, n-1) ---- */
.Lscalar:
    cmp     %r9, %rax
    jae     .Lswap
.Lsc:
    vmovsd  -8(%rdx,%rax,8), %xmm0          /* src[i-1] */
    vaddsd  0(%rdx,%rax,8),  %xmm0, %xmm0   /* + src[i] */
    vaddsd  8(%rdx,%rax,8),  %xmm0, %xmm0   /* + src[i+1] */
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%rcx,%rax,8)
    inc     %rax
    cmp     %r9, %rax
    jb      .Lsc

.Lswap:
    xchg    %rdx, %rcx              /* source <-> destination */
    dec     %rdi
    jmp     .Lhalf_step

.Ldone:
    vzeroupper
    ret
    .size   jacobi1d, . - jacobi1d

    .section .rodata
    .align  32
.LC0:
    .double 3.0
