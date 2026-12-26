/* jacobi1d.S
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 *
 * Implements:
 *   repeat tsteps times:
 *     for i = 1 .. n-2: B[i] = (A[i-1]+A[i]+A[i+1]) / 3
 *     for i = 1 .. n-2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3
 *
 * Uses AVX (256-bit, 4 doubles) for the bulk of each loop, with a
 * scalar tail for the remaining elements.
 */

    .section .rodata
    .align 8
.Lthird:
    .double 0.3333333333333333148296162562473

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    /* Safety check (n is guaranteed >= 3, but be defensive). */
    cmpq    $3, %rsi
    jl      .Lret

    /* r9 = n-1 : exclusive upper bound for index i (valid i: 1 .. n-2). */
    leaq    -1(%rsi), %r9

    /* Broadcast 1/3 into ymm15, kept constant across the whole function. */
    vbroadcastsd .Lthird(%rip), %ymm15

    /* rax = tsteps counter. */
    movq    %rdi, %rax

.Ltime_loop:
    testq   %rax, %rax
    jle     .Lret

    /* ---------------- Pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ---------------- */
    movq    $1, %r10              /* i = 1 */

.Lpass1_vec:
    leaq    4(%r10), %r11         /* r11 = i+4 */
    cmpq    %r9, %r11
    jg      .Lpass1_scalar        /* if i+4 > n-1, not enough for a full vector */

    leaq    -8(%rdx,%r10,8), %r8  /* r8 = &A[i-1] */
    vmovupd (%r8), %ymm0          /* A[i-1], A[i],   A[i+1], A[i+2] */
    vmovupd 8(%r8), %ymm1         /* A[i],   A[i+1], A[i+2], A[i+3] */
    vmovupd 16(%r8), %ymm2        /* A[i+1], A[i+2], A[i+3], A[i+4] */
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r10,8)

    addq    $4, %r10
    jmp     .Lpass1_vec

.Lpass1_scalar:
    cmpq    %r9, %r10
    jge     .Lpass2_init

    movsd   -8(%rdx,%r10,8), %xmm0   /* A[i-1] */
    movsd   (%rdx,%r10,8), %xmm1     /* A[i]   */
    movsd   8(%rdx,%r10,8), %xmm2    /* A[i+1] */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   %xmm0, (%rcx,%r10,8)

    incq    %r10
    jmp     .Lpass1_scalar

.Lpass2_init:
    /* ---------------- Pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ---------------- */
    movq    $1, %r10              /* i = 1 */

.Lpass2_vec:
    leaq    4(%r10), %r11
    cmpq    %r9, %r11
    jg      .Lpass2_scalar

    leaq    -8(%rcx,%r10,8), %r8  /* r8 = &B[i-1] */
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%r10,8)

    addq    $4, %r10
    jmp     .Lpass2_vec

.Lpass2_scalar:
    cmpq    %r9, %r10
    jge     .Ltime_next

    movsd   -8(%rcx,%r10,8), %xmm0   /* B[i-1] */
    movsd   (%rcx,%r10,8), %xmm1     /* B[i]   */
    movsd   8(%rcx,%r10,8), %xmm2    /* B[i+1] */
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   %xmm0, (%rdx,%r10,8)

    incq    %r10
    jmp     .Lpass2_scalar

.Ltime_next:
    decq    %rax
    jmp     .Ltime_loop

.Lret:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
