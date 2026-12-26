    .text
    .p2align 4
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # r9 = 1 + 4*floor((n-2)/4): first index after the vector part.
    movq    %rsi, %r9
    subq    $2, %r9
    andq    $-4, %r9
    incq    %r9

    # r10 = n-1: first index outside the interior.
    leaq    -1(%rsi), %r10

    vbroadcastsd .LCthree(%rip), %ymm3

.Ltime_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movl    $1, %eax

.Lb_vector:
    cmpq    %r9, %rax
    jae     .Lb_scalar

    vmovupd -8(%rdx,%rax,8), %ymm0
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Lb_vector

.Lb_scalar:
    cmpq    %r10, %rax
    jae     .La_initialize

    vmovsd  -8(%rdx,%rax,8), %xmm0
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)

    incq    %rax
    jmp     .Lb_scalar

    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
.La_initialize:
    movl    $1, %eax

.La_vector:
    cmpq    %r9, %rax
    jae     .La_scalar

    vmovupd -8(%rcx,%rax,8), %ymm0
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rcx,%rax,8), %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax,8)

    addq    $4, %rax
    jmp     .La_vector

.La_scalar:
    cmpq    %r10, %rax
    jae     .Ltime_done

    vmovsd  -8(%rcx,%rax,8), %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rcx,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)

    incq    %rax
    jmp     .La_scalar

.Ltime_done:
    decq    %rdi
    jne     .Ltime_loop

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LCthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
