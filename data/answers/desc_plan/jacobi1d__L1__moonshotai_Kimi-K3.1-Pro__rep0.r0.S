    .section .rodata
    .p2align 3
.LC_three:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Defensive checks for values outside the stated contract.
    testq   %rdi, %rdi
    jle     .Lreturn
    cmpq    $3, %rsi
    jl      .Lreturn

    # RSI = L = n - 2, the last interior index.
    leaq    -2(%rsi), %rsi

    # R8 = S = 1 + 4 * floor((n - 2) / 4), the scalar-tail start.
    movq    %rsi, %r8
    andq    $-4, %r8
    incq    %r8

    # YMM3 contains four copies of 3.0; XMM3 is used by scalar tails.
    vbroadcastsd .LC_three(%rip), %ymm3

.Ltimestep:
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.
    movl    $1, %eax

.Lb_vector_loop:
    cmpq    %r8, %rax
    jge     .Lb_tail_test

    vmovupd -8(%rdx,%rax,8), %ymm0
    vmovupd  (%rdx,%rax,8), %ymm1
    vmovupd 8(%rdx,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lb_vector_loop

.Lb_tail_test:
    cmpq    %rsi, %rax
    jg      .La_setup

    vmovsd  -8(%rdx,%rax,8), %xmm0
    vmovsd   (%rdx,%rax,8), %xmm1
    vmovsd  8(%rdx,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lb_tail_test

.La_setup:
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.
    movl    $1, %eax

.La_vector_loop:
    cmpq    %r8, %rax
    jge     .La_tail_test

    vmovupd -8(%rcx,%rax,8), %ymm0
    vmovupd  (%rcx,%rax,8), %ymm1
    vmovupd 8(%rcx,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .La_vector_loop

.La_tail_test:
    cmpq    %rsi, %rax
    jg      .Ltimestep_done

    vmovsd  -8(%rcx,%rax,8), %xmm0
    vmovsd   (%rcx,%rax,8), %xmm1
    vmovsd  8(%rcx,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)

    incq    %rax
    jmp     .La_tail_test

.Ltimestep_done:
    decq    %rdi
    jne     .Ltimestep

.Lreturn:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .note.GNU-stack,"",@progbits
