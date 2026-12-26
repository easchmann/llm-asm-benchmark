    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    vbroadcastsd .LC_three(%rip), %ymm4

    # A vector iteration starting at i is valid while i < n-4.
    # Scalar iterations continue while i < n-1.
    leaq    -4(%rsi), %r9
    leaq    -1(%rsi), %r10

.Ltime_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movq    $1, %r8

.Lb_vector_loop:
    cmpq    %r9, %r8
    jge     .Lb_scalar_entry

    vmovupd -8(%rdx,%r8,8), %ymm0
    vaddpd  (%rdx,%r8,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)

    addq    $4, %r8
    jmp     .Lb_vector_loop

.Lb_scalar_entry:
    cmpq    %r10, %r8
    jge     .La_initialize

.Lb_scalar_loop:
    vmovsd  -8(%rdx,%r8,8), %xmm0
    vaddsd  (%rdx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    incq    %r8
    cmpq    %r10, %r8
    jl      .Lb_scalar_loop

.La_initialize:
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movq    $1, %r8

.La_vector_loop:
    cmpq    %r9, %r8
    jge     .La_scalar_entry

    vmovupd -8(%rcx,%r8,8), %ymm0
    vaddpd  (%rcx,%r8,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%r8,8), %ymm0, %ymm0
    vdivpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    jmp     .La_vector_loop

.La_scalar_entry:
    cmpq    %r10, %r8
    jge     .Ltime_step_done

.La_scalar_loop:
    vmovsd  -8(%rcx,%r8,8), %xmm0
    vaddsd  (%rcx,%r8,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%r8,8), %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)

    incq    %r8
    cmpq    %r10, %r8
    jl      .La_scalar_loop

.Ltime_step_done:
    decq    %rdi
    jne     .Ltime_loop

    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
