    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = C
    movq    %r8,  %rbx          # rbx = A
    movq    %r9,  %rbp          # rbp = B

    vbroadcastsd %xmm0, %ymm6   # ymm6 = alpha
    vbroadcastsd %xmm1, %ymm7   # ymm7 = beta

    xorq    %r8, %r8            # i = 0

.Lrow_loop:
    cmpq    %r12, %r8
    jge     .Ldone

    # rcx = &C[i][0] = C + i*nj
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %rcx

    # Scale row i of C by beta
    xorq    %r9, %r9            # j = 0

.Lbeta_loop:
    movq    %r13, %rax
    subq    %r9, %rax
    testq   %rax, %rax
    jle     .Lbeta_done

    cmpq    $4, %rax
    jl      .Lbeta_scalar

    vmovupd (%rcx,%r9,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%r9,8)
    addq    $4, %r9
    jmp     .Lbeta_loop

.Lbeta_scalar:
    vmovsd  (%rcx,%r9,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%r9,8)
    incq    %r9
    jmp     .Lbeta_loop

.Lbeta_done:

    # rsi = &A[i][0] = A + i*nk
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%rbx,%rax,8), %rsi

    xorq    %r10, %r10          # k = 0

.Lk_loop:
    cmpq    %r14, %r10
    jge     .Lrow_done

    # Load A[i][k] and broadcast
    vmovsd  (%rsi,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = A[i][k] (all lanes)

    # rdx = &B[k][0] = B + k*nj
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbp,%rax,8), %rdx

    xorq    %r11, %r11          # j = 0

.Lj_loop:
    movq    %r13, %rax
    subq    %r11, %rax
    testq   %rax, %rax
    jle     .Lk_inc

    cmpq    $4, %rax
    jl      .Lj_scalar

    # Vector: process 4 doubles
    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  %ymm6, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     .Lj_loop

.Lj_scalar:
    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rcx,%r11,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r11,8)
    incq    %r11
    jmp     .Lj_loop

.Lk_inc:
    incq    %r10
    jmp     .Lk_loop

.Lrow_done:
    incq    %r8
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size   gemm, .-gemm
