    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Defensive checks; valid inputs have tsteps >= 1 and n >= 3.
    testq   %rdi, %rdi
    jle     .Lreturn
    cmpq    $3, %rsi
    jl      .Lreturn

    # r10 = n - 1 (exclusive scalar-loop bound).
    leaq    -1(%rsi), %r10

    # r9 = 1 + ((n - 2) & ~3) (exclusive vector-loop bound).
    leaq    -2(%rsi), %rax
    andq    $-4, %rax
    leaq    1(%rax), %r9

    vbroadcastsd .LC_three(%rip), %ymm3

.Ltime_step:
    # First sweep: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    movq    $1, %r8

.Lb_vector_loop:
    cmpq    %r9, %r8
    jge     .Lb_scalar_loop

    vmovupd -8(%rdx,%r8,8), %ymm0
    vmovupd (%rdx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r8,8)

    addq    $4, %r8
    jmp     .Lb_vector_loop

.Lb_scalar_loop:
    cmpq    %r10, %r8
    jge     .La_sweep_start

    vmovsd  -8(%rdx,%r8,8), %xmm0
    vmovsd  (%rdx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rdx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    $1, %r8
    jmp     .Lb_scalar_loop

.La_sweep_start:
    # Second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    movq    $1, %r8

.La_vector_loop:
    cmpq    %r9, %r8
    jge     .La_scalar_loop

    vmovupd -8(%rcx,%r8,8), %ymm0
    vmovupd (%rcx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rcx,%r8,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    jmp     .La_vector_loop

.La_scalar_loop:
    cmpq    %r10, %r8
    jge     .Ltime_step_done

    vmovsd  -8(%rcx,%r8,8), %xmm0
    vmovsd  (%rcx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rcx,%r8,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%r8,8)

    addq    $1, %r8
    jmp     .La_scalar_loop

.Ltime_step_done:
    decq    %rdi
    jnz     .Ltime_step

.Lreturn:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
