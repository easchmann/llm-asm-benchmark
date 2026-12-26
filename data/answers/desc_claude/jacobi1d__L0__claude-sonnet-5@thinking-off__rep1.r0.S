/* void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++)
 *         B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++)
 *         A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 *
 * SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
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

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r12          /* n */
    cmpq    $3, %r12
    jl      .Ldone              /* nothing to update if n < 3 */

    movq    %rdx, %r13          /* A */
    movq    %rcx, %r14          /* B */
    movq    %rdi, %r15          /* tsteps */

    /* count = n - 2 (number of elements to update, indices 1..n-2) */
    movq    %r12, %rbx
    subq    $2, %rbx
    jle     .Ldone              /* shouldn't happen given n>=3, but be safe */

    movq    $0x3FD5555555555555, %rax   /* 1.0/3.0 as double bits */
    movq    %rax, %r8
    vmovq   %r8, %xmm0
    vbroadcastsd %xmm0, %ymm15          /* ymm15 = {1/3,1/3,1/3,1/3} */

.Ltstep_loop:
    testq   %r15, %r15
    jle     .Ldone

    /* ---- Pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0, i=1..n-2 ---- */
    movq    $1, %rcx            /* i = 1 */
    movq    %rbx, %r9           /* count */

.Lpass1_vec:
    cmpq    $4, %r9
    jl      .Lpass1_scalar_start

    vmovupd -8(%r13,%rcx,8), %ymm1   /* A[i-1..i+2] */
    vmovupd  0(%r13,%rcx,8), %ymm2   /* A[i..i+3]   */
    vmovupd  8(%r13,%rcx,8), %ymm3   /* A[i+1..i+4] */
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)

    addq    $4, %rcx
    subq    $4, %r9
    jmp     .Lpass1_vec

.Lpass1_scalar_start:
    testq   %r9, %r9
    jle     .Lpass2_setup

.Lpass1_scalar:
    movsd   -8(%r13,%rcx,8), %xmm1
    addsd   (%r13,%rcx,8), %xmm1
    addsd   8(%r13,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r14,%rcx,8)
    incq    %rcx
    decq    %r9
    jnz     .Lpass1_scalar

.Lpass2_setup:
    /* ---- Pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0, i=1..n-2 ---- */
    movq    $1, %rcx
    movq    %rbx, %r9

.Lpass2_vec:
    cmpq    $4, %r9
    jl      .Lpass2_scalar_start

    vmovupd -8(%r14,%rcx,8), %ymm1
    vmovupd  0(%r14,%rcx,8), %ymm2
    vmovupd  8(%r14,%rcx,8), %ymm3
    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)

    addq    $4, %rcx
    subq    $4, %r9
    jmp     .Lpass2_vec

.Lpass2_scalar_start:
    testq   %r9, %r9
    jle     .Ltstep_next

.Lpass2_scalar:
    movsd   -8(%r14,%rcx,8), %xmm1
    addsd   (%r14,%rcx,8), %xmm1
    addsd   8(%r14,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%rcx,8)
    incq    %rcx
    decq    %r9
    jnz     .Lpass2_scalar

.Ltstep_next:
    decq    %r15
    jnz     .Ltstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d
