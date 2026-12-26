.text
.p2align 4
.globl syrk
.type syrk, @function
syrk:
    # Arguments:
    #   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta
    #   rdx = C, rcx = A
    pushq   %rbx
    pushq   %r12

    # Number of elements handled by the four-wide vector loop.
    movq    %rsi, %r12
    andq    $-4, %r12

    xorl    %r8d, %r8d                  # i = 0

.Lsyrk_i_loop:
    # r11 = &A[i,0]
    movq    %r8, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r11

    # rbx = &C[i,0]
    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rdx,%rax,8), %rbx

    xorl    %r9d, %r9d                  # j = 0

.Lsyrk_j_loop:
    # r10 = &A[j,0]
    movq    %r9, %rax
    imulq   %rsi, %rax
    leaq    (%rcx,%rax,8), %r10

    # Accumulate dot(A[i,:], A[j,:]) in four vector lanes.
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax                  # k = 0
    testq   %r12, %r12
    jz      .Lsyrk_reduce

.Lsyrk_vector_loop:
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lsyrk_vector_loop

.Lsyrk_reduce:
    # Reduce the four partial sums to the low scalar of xmm2.
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    # Handle the remaining zero to three elements.
    cmpq    %rsi, %rax
    jae     .Lsyrk_dot_done

.Lsyrk_tail_loop:
    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lsyrk_tail_loop

.Lsyrk_dot_done:
    # C[i,j] = alpha * dot + beta * C[i,j]
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rbx,%r9,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%r9,8)

    # Continue while j <= i, updating only the lower triangle.
    incq    %r9
    cmpq    %r8, %r9
    jbe     .Lsyrk_j_loop

    incq    %r8
    cmpq    %rdi, %r8
    jb      .Lsyrk_i_loop

    vzeroupper
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
