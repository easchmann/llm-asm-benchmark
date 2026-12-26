    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    testq   %rdi, %rdi
    jle     .Lreturn

    leaq    -1(%rsi), %r8          /* Exclusive scalar-loop bound: n - 1. */
    leaq    -4(%rsi), %r9          /* Vector-loop cutoff. */
    vbroadcastsd .LC_three(%rip), %ymm3

.Ltime_loop:
    /* B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 */
    movl    $1, %eax
    cmpq    %r9, %rax
    jge     .LB_scalar_test

    .p2align 4
.LB_vector_loop:
    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .LB_vector_loop

.LB_scalar_test:
    cmpq    %r8, %rax
    jge     .LB_done

    .p2align 4
.LB_scalar_loop:
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    cmpq    %r8, %rax
    jl      .LB_scalar_loop

.LB_done:
    /* A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 */
    movl    $1, %eax
    cmpq    %r9, %rax
    jge     .LA_scalar_test

    .p2align 4
.LA_vector_loop:
    vmovupd -8(%rcx,%rax,8), %ymm0
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .LA_vector_loop

.LA_scalar_test:
    cmpq    %r8, %rax
    jge     .LA_done

    .p2align 4
.LA_scalar_loop:
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)

    incq    %rax
    cmpq    %r8, %rax
    jl      .LA_scalar_loop

.LA_done:
    decq    %rdi
    jne     .Ltime_loop

.Lreturn:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
