    .text
    .globl jacobi2d
    .type jacobi2d, @function
jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* remaining time steps */
    movq    %rsi, %r13              /* n */
    movq    %rdx, %r14              /* A */
    movq    %rcx, %r15              /* B */

    leaq    -1(%r13), %rbp          /* n - 1: exclusive i/j bound */
    leaq    -4(%r13), %rdx          /* vector loop runs while j < n - 4 */
    movq    %r13, %rbx
    shlq    $3, %rbx                /* row stride in bytes */
    vbroadcastsd .LC0(%rip), %ymm7  /* 0.2 in all four lanes */

.Ltime_loop:
    /* First pass: compute B's interior from A. */
    movq    $1, %r8                 /* i = 1 */

.Lb_row_loop:
    movq    %r8, %rax
    imulq   %r13, %rax              /* i * n */
    leaq    (%r14,%rax,8), %r9      /* &A[i][0] */
    leaq    (%r15,%rax,8), %r10     /* &B[i][0] */
    leaq    (%r9,%rbx), %rdi        /* &A[i+1][0] */
    movq    %r9, %rsi
    subq    %rbx, %rsi              /* &A[i-1][0] */
    movq    $1, %rcx                /* j = 1 */

.Lb_vector_loop:
    cmpq    %rdx, %rcx
    jge     .Lb_scalar_loop

    vmovupd (%r9,%rcx,8), %ymm0     /* A[i][j..j+3] */
    vaddpd  -8(%r9,%rcx,8), %ymm0, %ymm0
    vaddpd   8(%r9,%rcx,8), %ymm0, %ymm0
    vaddpd  (%rdi,%rcx,8), %ymm0, %ymm0
    vaddpd  (%rsi,%rcx,8), %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rcx,8)

    addq    $4, %rcx
    jmp     .Lb_vector_loop

.Lb_scalar_loop:
    cmpq    %rbp, %rcx
    jge     .Lb_next_row

    vmovsd  (%r9,%rcx,8), %xmm0
    vaddsd  -8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd   8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  (%rdi,%rcx,8), %xmm0, %xmm0
    vaddsd  (%rsi,%rcx,8), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rcx,8)

    incq    %rcx
    jmp     .Lb_scalar_loop

.Lb_next_row:
    incq    %r8
    cmpq    %rbp, %r8
    jl      .Lb_row_loop

    /* Second pass: compute A's interior from B. */
    movq    $1, %r8                 /* i = 1 */

.La_row_loop:
    movq    %r8, %rax
    imulq   %r13, %rax              /* i * n */
    leaq    (%r15,%rax,8), %r9      /* &B[i][0] */
    leaq    (%r14,%rax,8), %r10     /* &A[i][0] */
    leaq    (%r9,%rbx), %rdi        /* &B[i+1][0] */
    movq    %r9, %rsi
    subq    %rbx, %rsi              /* &B[i-1][0] */
    movq    $1, %rcx                /* j = 1 */

.La_vector_loop:
    cmpq    %rdx, %rcx
    jge     .La_scalar_loop

    vmovupd (%r9,%rcx,8), %ymm0     /* B[i][j..j+3] */
    vaddpd  -8(%r9,%rcx,8), %ymm0, %ymm0
    vaddpd   8(%r9,%rcx,8), %ymm0, %ymm0
    vaddpd  (%rdi,%rcx,8), %ymm0, %ymm0
    vaddpd  (%rsi,%rcx,8), %ymm0, %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rcx,8)

    addq    $4, %rcx
    jmp     .La_vector_loop

.La_scalar_loop:
    cmpq    %rbp, %rcx
    jge     .La_next_row

    vmovsd  (%r9,%rcx,8), %xmm0
    vaddsd  -8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd   8(%r9,%rcx,8), %xmm0, %xmm0
    vaddsd  (%rdi,%rcx,8), %xmm0, %xmm0
    vaddsd  (%rsi,%rcx,8), %xmm0, %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rcx,8)

    incq    %rcx
    jmp     .La_scalar_loop

.La_next_row:
    incq    %r8
    cmpq    %rbp, %r8
    jl      .La_row_loop

    decq    %r12
    jne     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .p2align 3
.LC0:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
