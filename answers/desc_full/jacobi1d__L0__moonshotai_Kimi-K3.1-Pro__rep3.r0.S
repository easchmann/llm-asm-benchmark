    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r8              # remaining time steps
    leaq    -1(%rsi), %r9          # scalar loop bound: n - 1
    leaq    -4(%rsi), %r10         # vector loop bound: n - 4
    vbroadcastsd .LC_three(%rip), %ymm1

.Ltime_loop:
    # Compute B[i] for all interior elements.
    movl    $1, %eax
    cmpq    %r10, %rax
    jge     .LB_scalar_test

.LB_vector_loop:
    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .LB_vector_loop

.LB_scalar_test:
    cmpq    %r9, %rax
    jge     .LA_initialize

.LB_scalar_loop:
    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %r9, %rax
    jl      .LB_scalar_loop

.LA_initialize:
    # Compute A[i] from the newly computed B values.
    movl    $1, %eax
    cmpq    %r10, %rax
    jge     .LA_scalar_test

.LA_vector_loop:
    vmovupd -8(%rcx,%rax,8), %ymm0
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jl      .LA_vector_loop

.LA_scalar_test:
    cmpq    %r9, %rax
    jge     .Lstep_done

.LA_scalar_loop:
    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    incq    %rax
    cmpq    %r9, %rax
    jl      .LA_scalar_loop

.Lstep_done:
    decq    %r8
    jne     .Ltime_loop

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
