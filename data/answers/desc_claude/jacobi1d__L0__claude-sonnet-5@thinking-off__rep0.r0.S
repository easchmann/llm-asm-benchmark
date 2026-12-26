/* jacobi1d.S
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++)
 *         B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++)
 *         A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * Args (SysV):
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl jacobi1d
    .type jacobi1d,@function

jacobi1d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15        /* tsteps */
    movq    %rsi, %r14        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */

    /* number of elements to update: m = n - 2 (indices 1..n-2) */
    movq    %r14, %rbx
    subq    $2, %rbx
    testq   %rbx, %rbx
    jle     .Ldone            /* if n-2 <= 0, nothing to do */

    testq   %r15, %r15
    jle     .Ldone

    movsd   .Lthird(%rip), %xmm15   /* broadcast-ready constant 1/3 */
    vbroadcastsd .Lthird(%rip), %ymm15

    xorq    %rbp, %rbp        /* t = 0 */

.Ltstep_loop:
    /* ---- Pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0  for i=1..n-2 ---- */
    movq    $1, %rcx          /* i = 1 */
    movq    %rbx, %rax        /* count = n-2 */
    /* last index to write is n-2, i.e. i in [1, n-2] inclusive => count = n-2 */
    /* process 4 doubles at a time while (n-2 - i + 1) >= 4 */

.Lpass1_vec:
    /* remaining elements = (n-1) - i  (i from 1 to n-2 inclusive, exclusive end n-1) */
    movq    %r14, %rdx
    subq    $1, %rdx          /* rdx = n-1 (exclusive end) */
    subq    %rcx, %rdx        /* rdx = n-1-i = remaining count */
    cmpq    $4, %rdx
    jl      .Lpass1_scalar

    /* load A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    leaq    -8(%r12,%rcx,8), %rsi   /* &A[i-1] */
    vmovupd (%rsi), %ymm0           /* A[i-1..i+2] */
    vmovupd 8(%rsi), %ymm1          /* A[i..i+3] */
    vmovupd 16(%rsi), %ymm2         /* A[i+1..i+4] */
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    leaq    (%r13,%rcx,8), %rdi
    vmovupd %ymm3, (%rdi)

    addq    $4, %rcx
    jmp     .Lpass1_vec

.Lpass1_scalar:
    /* remaining = rdx (computed above), do scalar until i > n-2 */
    movq    %r14, %rdx
    subq    $2, %rdx          /* last valid index n-2 */
.Lpass1_scalar_loop:
    cmpq    %rdx, %rcx
    jg      .Lpass1_done
    movsd   -8(%r12,%rcx,8), %xmm0
    addsd   (%r12,%rcx,8), %xmm0
    addsd   8(%r12,%rcx,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lpass1_scalar_loop
.Lpass1_done:

    /* ---- Pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0  for i=1..n-2 ---- */
    movq    $1, %rcx

.Lpass2_vec:
    movq    %r14, %rdx
    subq    $1, %rdx
    subq    %rcx, %rdx
    cmpq    $4, %rdx
    jl      .Lpass2_scalar

    leaq    -8(%r13,%rcx,8), %rsi
    vmovupd (%rsi), %ymm0
    vmovupd 8(%rsi), %ymm1
    vmovupd 16(%rsi), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    leaq    (%r12,%rcx,8), %rdi
    vmovupd %ymm3, (%rdi)

    addq    $4, %rcx
    jmp     .Lpass2_vec

.Lpass2_scalar:
    movq    %r14, %rdx
    subq    $2, %rdx
.Lpass2_scalar_loop:
    cmpq    %rdx, %rcx
    jg      .Lpass2_done
    movsd   -8(%r13,%rcx,8), %xmm0
    addsd   (%r13,%rcx,8), %xmm0
    addsd   8(%r13,%rcx,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Lpass2_scalar_loop
.Lpass2_done:

    incq    %rbp
    cmpq    %r15, %rbp
    jl      .Ltstep_loop

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .double 0.33333333333333331483  /* 1.0/3.0 */
