/* jacobi1d.s - x86-64 AVX implementation */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

    .section .rodata
    .align 8
.Lone_third:
    .double 0.3333333333333333
    .align 32
.Lvec_one_third:
    .double 0.3333333333333333, 0.3333333333333333
    .double 0.3333333333333333, 0.3333333333333333

    .text

/* void jacobi1d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B */
jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* r8 = n-2, r9 = vector count, r10 = scalar tail count */
    leaq    -2(%rsi), %r8
    movq    %r8, %r9
    shrq    $2, %r9
    movq    %r8, %r10
    andq    $3, %r10

    vmovupd .Lvec_one_third(%rip), %ymm3

.Ltstep_loop:

    /* ----- B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ----- */
    movq    $1, %r12
    testq   %r9, %r9
    jz      .Lb_tail
    movq    %r9, %r13

.Lb_vector_loop:
    leaq    -8(%rdx, %r12, 8), %r14
    vmovupd (%r14), %ymm0
    leaq    (%rdx, %r12, 8), %r14
    vmovupd (%r14), %ymm1
    leaq    8(%rdx, %r12, 8), %r14
    vmovupd (%r14), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0

    leaq    (%rcx, %r12, 8), %r14
    vmovupd %ymm0, (%r14)

    addq    $4, %r12
    decq    %r13
    jnz     .Lb_vector_loop

.Lb_tail:
    movq    %r10, %r13
    testq   %r13, %r13
    jz      .Lb_tail_end

.Lb_tail_loop:
    leaq    -8(%rdx, %r12, 8), %r14
    vmovsd  (%r14), %xmm0
    leaq    (%rdx, %r12, 8), %r14
    vaddsd  (%r14), %xmm0, %xmm0
    leaq    8(%rdx, %r12, 8), %r14
    vaddsd  (%r14), %xmm0, %xmm0
    vmovsd  .Lone_third(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    leaq    (%rcx, %r12, 8), %r14
    vmovsd  %xmm0, (%r14)

    incq    %r12
    decq    %r13
    jnz     .Lb_tail_loop
.Lb_tail_end:

    /* ----- A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ----- */
    movq    $1, %r12
    testq   %r9, %r9
    jz      .La_tail
    movq    %r9, %r13

.La_vector_loop:
    leaq    -8(%rcx, %r12, 8), %r14
    vmovupd (%r14), %ymm0
    leaq    (%rcx, %r12, 8), %r14
    vmovupd (%r14), %ymm1
    leaq    8(%rcx, %r12, 8), %r14
    vmovupd (%r14), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0

    leaq    (%rdx, %r12, 8), %r14
    vmovupd %ymm0, (%r14)

    addq    $4, %r12
    decq    %r13
    jnz     .La_vector_loop

.La_tail:
    movq    %r10, %r13
    testq   %r13, %r13
    jz      .La_tail_end

.La_tail_loop:
    leaq    -8(%rcx, %r12, 8), %r14
    vmovsd  (%r14), %xmm0
    leaq    (%rcx, %r12, 8), %r14
    vaddsd  (%r14), %xmm0, %xmm0
    leaq    8(%rcx, %r12, 8), %r14
    vaddsd  (%r14), %xmm0, %xmm0
    vmovsd  .Lone_third(%rip), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    leaq    (%rdx, %r12, 8), %r14
    vmovsd  %xmm0, (%r14)

    incq    %r12
    decq    %r13
    jnz     .La_tail_loop
.La_tail_end:

    decq    %rdi
    jnz     .Ltstep_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
