/* call-id: 341342 */
.globl jacobi1d
.type jacobi1d,@function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps
 * rsi = n
 * rdx = A
 * rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *   for (i = 1; i < n-1; i++)
 *     B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0;
 *   for (i = 1; i < n-1; i++)
 *     A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0;
 * }
 */

.section .rodata
.align 32
third_vec:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333
third_scalar:
    .double 0.3333333333333333

.text
jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone

    subq    $2, %rsi          /* rsi = n-2 = last valid index (i runs 1..n-2) */
    cmpq    $1, %rsi
    jl      .Ldone            /* if n-2 < 1, no work (n<3 shouldn't happen but guard) */

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        /* tsteps */
    movq    %rsi, %r14        /* last index = n-2 */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */

    vbroadcastsd third_scalar(%rip), %ymm0   /* ymm0 = 1/3 broadcast, used throughout */

.Ltloop:
    /* ---- pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..r14 ---- */
    movq    $1, %rax

    movq    %r14, %r8
    subq    %rax, %r8
    incq    %r8               /* r8 = count = r14 - 1 + 1 = r14 */
    cmpq    $4, %r8
    jl      .Lp1_scalar_loop

    movq    %r14, %r9
    subq    $3, %r9           /* last index for which i..i+3 all <= r14 */
.Lp1_vec_loop:
    cmpq    %r9, %rax
    jg      .Lp1_scalar_loop

    /* load A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    movq    %rax, %rbx
    decq    %rbx
    vmovupd (%r12,%rbx,8), %ymm1      /* A[i-1 .. i+2] */
    vmovupd 8(%r12,%rbx,8), %ymm2     /* A[i .. i+3] */
    vmovupd 16(%r12,%rbx,8), %ymm3    /* A[i+1 .. i+4] */

    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm4, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lp1_vec_loop

.Lp1_scalar_loop:
    cmpq    %r14, %rax
    jg      .Lp1_done

    movq    %rax, %rbx
    decq    %rbx
    vmovsd  (%r12,%rbx,8), %xmm1       /* A[i-1] */
    vmovsd  (%r12,%rax,8), %xmm2       /* A[i] */
    movq    %rax, %rbx
    incq    %rbx
    vmovsd  (%r12,%rbx,8), %xmm3       /* A[i+1] */

    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  third_scalar(%rip), %xmm4, %xmm4

    vmovsd  %xmm4, (%r13,%rax,8)

    incq    %rax
    jmp     .Lp1_scalar_loop

.Lp1_done:
    /* ---- pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..r14 ---- */
    movq    $1, %rax

    movq    %r14, %r9
    subq    $3, %r9
.Lp2_vec_loop:
    cmpq    %r9, %rax
    jg      .Lp2_scalar_loop

    movq    %rax, %rbx
    decq    %rbx
    vmovupd (%r13,%rbx,8), %ymm1      /* B[i-1 .. i+2] */
    vmovupd 8(%r13,%rbx,8), %ymm2     /* B[i .. i+3] */
    vmovupd 16(%r13,%rbx,8), %ymm3    /* B[i+1 .. i+4] */

    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4

    vmovupd %ymm4, (%r12,%rax,8)

    addq    $4, %rax
    jmp     .Lp2_vec_loop

.Lp2_scalar_loop:
    cmpq    %r14, %rax
    jg      .Lp2_done

    movq    %rax, %rbx
    decq    %rbx
    vmovsd  (%r13,%rbx,8), %xmm1       /* B[i-1] */
    vmovsd  (%r13,%rax,8), %xmm2       /* B[i] */
    movq    %rax, %rbx
    incq    %rbx
    vmovsd  (%r13,%rbx,8), %xmm3       /* B[i+1] */

    vaddsd  %xmm1, %xmm2, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmulsd  third_scalar(%rip), %xmm4, %xmm4

    vmovsd  %xmm4, (%r12,%rax,8)

    incq    %rax
    jmp     .Lp2_scalar_loop

.Lp2_done:
    decq    %r15
    jnz     .Ltloop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    vzeroupper
    ret

.size jacobi1d,.-jacobi1d
