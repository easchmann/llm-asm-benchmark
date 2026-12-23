    .text
    .globl gemm
    .type gemm, @function

gemm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %rbx          # rbx = C
    movq    %r8, %r15           # r15 = A
    movq    %r9, %rbp           # rbp = B

    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm14  # ymm14 = alpha
    vbroadcastsd %xmm1, %ymm15  # ymm15 = beta

    # Loop over rows i = 0 .. ni-1
    xorl    %r10d, %r10d        # r10 = i (row index)
.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Ldone

    # Compute row pointers
    # C_row = C + i*nj
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %r8  # r8 = C_row

    # A_row = A + i*nk
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%r15,%rax,8), %r9  # r9 = A_row

    # First, scale C row by beta
    xorl    %r11d, %r11d        # j = 0
.Lbeta_col:
    cmpq    %r13, %r11
    jge     .Lbeta_done

    # Process 4 doubles at a time if possible
    movq    %r13, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jl      .Lbeta_scalar

    vmovupd (%r8,%r11,8), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .Lbeta_col

.Lbeta_scalar:
    cmpq    %r13, %r11
    jge     .Lbeta_done

    vmovsd  (%r8,%r11,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r11,8)
    incq    %r11
    jmp     .Lbeta_scalar

.Lbeta_done:

    # Now compute C[i][j] += alpha * A[i][k] * B[k][j]
    xorl    %r11d, %r11d        # k = 0
.Lk_loop:
    cmpq    %r14, %r11
    jge     .Lnext_row

    # Load A[i][k] and broadcast
    movsd   (%r9,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm13  # ymm13 = A[i][k]

    # Inner loop over j
    xorl    %r9d, %r9d          # j = 0 (use r9 as j counter)
    # Save A_row pointer since we're using r9
    pushq   %r9
    movq    %rax, %r9           # r9 = j = 0

.Lj_loop:
    cmpq    %r13, %r9
    jge     .Lnext_k_pop

    # Vectorized: 4 doubles per iteration
    movq    %r13, %rax
    subq    %r9, %rax
    cmpq    $4, %rax
    jl      .Lj_scalar

    # Load B[k][j..j+3]
    # B_row = B + k*nj + j
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    vmovupd (%rbp,%rax,8), %ymm0

    vmulpd  %ymm13, %ymm0, %ymm0  # A[i][k] * B[k][j..]
    vmulpd  %ymm14, %ymm0, %ymm0  # alpha * that

    vmovupd (%r8,%r9,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r9,8)

    addq    $4, %r9
    jmp     .Lj_loop

.Lj_scalar:
    cmpq    %r13, %r9
    jge     .Lnext_k_pop

    # Scalar computation
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r9, %rax
    vmovsd  (%rbp,%rax,8), %xmm0   # B[k][j]
    vmulsd  %xmm13, %xmm0, %xmm0  # A[i][k] * B[k][j]
    vmulsd  %xmm14, %xmm0, %xmm0  # alpha * that
    vmovsd  (%r8,%r9,8), %xmm1   # C[i][j]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r9,8)

    incq    %r9
    jmp     .Lj_scalar

.Lnext_k_pop:
    popq    %r9               # restore A_row pointer
    incq    %r11
    jmp     .Lk_loop

.Lnext_row:
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
