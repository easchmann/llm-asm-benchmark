/* jacobi1d.S
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * repeat tsteps times:
 *   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1]) / 3
 *   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3
 *
 * SysV AMD64 ABI, AT&T syntax.
 */

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    /* args: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        /* tsteps */
    movq    %rsi, %r14        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */

    /* count = n - 2 (number of interior elements to update), i from 1..n-2 */
    movq    %r14, %rbx
    subq    $2, %rbx
    cmpq    $1, %rbx
    jl      .Ldone            /* if n-2 < 1, nothing to do (n<3 shouldn't happen, but guard) */

    testq   %r15, %r15
    jle     .Ldone

    movq    $0, %rbp          /* tstep counter */

    vmovsd  .Lthird(%rip), %xmm15   /* 1.0/3.0 broadcastable scalar */
    vbroadcastsd .Lthird(%rip), %ymm14

.Lstep_loop:
    cmpq    %r15, %rbp
    jge     .Ldone

    /* ---- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2 ---- */
    movq    $1, %r8           /* i */
    movq    %rbx, %r9         /* count = n-2 */
    /* process 4 doubles at a time while remaining >= 4 */
.Lphase1_vec:
    movq    %r14, %r10
    subq    $2, %r10           /* last valid i (inclusive) = n-2 */
    movq    %r10, %r11
    subq    %r8, %r11
    addq    $1, %r11           /* remaining = (n-2) - i + 1 */
    cmpq    $4, %r11
    jl      .Lphase1_scalar

    /* load A[i-1 .. i-1+3], A[i..i+3], A[i+1..i+4] */
    leaq    -8(%r12,%r8,8), %rax   /* &A[i-1] */
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    leaq    (%r13,%r8,8), %rcx2
    vmovupd %ymm3, (%rcx2)

    addq    $4, %r8
    jmp     .Lphase1_vec

.Lphase1_scalar:
    movq    %r10, %r9
.Lphase1_scalar_loop:
    cmpq    %r9, %r8
    jg      .Lphase1_done
    leaq    -8(%r12,%r8,8), %rax
    vmovsd  (%rax), %xmm0
    vmovsd  8(%rax), %xmm1
    vmovsd  16(%rax), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    leaq    (%r13,%r8,8), %rcx2
    vmovsd  %xmm0, (%rcx2)
    incq    %r8
    jmp     .Lphase1_scalar_loop
.Lphase1_done:

    /* ---- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2 ---- */
    movq    $1, %r8
.Lphase2_vec:
    movq    %r14, %r10
    subq    $2, %r10
    movq    %r10, %r11
    subq    %r8, %r11
    addq    $1, %r11
    cmpq    $4, %r11
    jl      .Lphase2_scalar

    leaq    -8(%r13,%r8,8), %rax
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    leaq    (%r12,%r8,8), %rcx2
    vmovupd %ymm3, (%rcx2)

    addq    $4, %r8
    jmp     .Lphase2_vec

.Lphase2_scalar:
    movq    %r10, %r9
.Lphase2_scalar_loop:
    cmpq    %r9, %r8
    jg      .Lphase2_done
    leaq    -8(%r13,%r8,8), %rax
    vmovsd  (%rax), %xmm0
    vmovsd  8(%rax), %xmm1
    vmovsd  16(%rax), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    leaq    (%r12,%r8,8), %rcx2
    vmovsd  %xmm0, (%rcx2)
    incq    %r8
    jmp     .Lphase2_scalar_loop
.Lphase2_done:

    incq    %rbp
    jmp     .Lstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .double 0.3333333333333333
