.file   "mm2.S"
.globl  mm2
.text
.p2align 4

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %rbp

    # Arguments (System V AMD64):
    # %rdi: ni
    # %rsi: nj
    # %rdx: nk
    # %rcx: nl
    # %r8:  alpha
    # %r9:  beta
    # 72(%rsp): tmp
    # 80(%rsp): A
    # 88(%rsp): B
    # 96(%rsp): C
    # 104(%rsp): D

    # Load alpha and beta into XMM registers
    # Use movq to move 64-bit integer register to 64-bit XMM register
    movq    %r8, %xmm0   # alpha
    movq    %r9, %xmm1   # beta

    # Load pointers from stack
    movq    80(%rsp), %r12   # A
    movq    88(%rsp), %r13   # B
    movq    96(%rsp), %r14   # C
    movq    104(%rsp), %r15  # D
    movq    72(%rsp), %r10   # tmp

    # Load dimensions into appropriate registers
    movq    %rdx, %r11   # nk
    movq    %rsi, %r9    # nj
    movq    %rcx, %r8    # nl
    # %rdi = ni, %rax = i (scratch), %rbx = j, %rcx = k, %rdx = l

    # -------------------------------------------------------------------------
    # Stage 1: Compute T = alpha * A * B
    # T[i][j] = alpha * sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # -------------------------------------------------------------------------

    xorl    %eax, %eax   # i = 0
.L1_i:
    # Compute A_row_ptr = A + i * nk * 8
    movq    %rax, %r14
    imulq   %r11, %r14
    shll    $3, %r14
    leaq    (%r12, %r14), %r14   # r14 = A_row_ptr

    # Compute T_row_ptr = tmp + i * nj * 8
    movq    %rax, %r15
    imulq   %r9, %r15
    shll    $3, %r15
    leaq    (%r10, %r15), %r15   # r15 = T_row_ptr

    xorl    %ebx, %ebx   # j = 0
.L1_j:
    xorl    %ecx, %ecx   # k = 0
    vxorpd  %xmm5, %xmm5, %xmm5  # sum = 0

.L1_k:
    # Load A[i][k] from r14 + k*8
    leaq    (%r14, %rcx, 8), %rbp
    vmovsd  (%rbp), %xmm2

    # Load B[k][j] from B + (k*nj + j)*8
    movq    %rcx, %rbp
    imulq   %r9, %rbp
    addq    %rbx, %rbp
    shll    $3, %rbp
    leaq    (%r13, %rbp), %rbp
    vmovsd  (%rbp), %xmm3

    # sum += A[i][k] * B[k][j]
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5

    incq    %rcx
    cmpq    %r11, %rcx
    jl      .L1_k

    # T[i][j] = alpha * sum
    vmulsd  %xmm0, %xmm5, %xmm5

    # Store to T_row_ptr + j*8
    leaq    (%r15, %rbx, 8), %rbp
    vmovsd  %xmm5, (%rbp)

    incq    %rbx
    cmpq    %r9, %rbx
    jl      .L1_j

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1_i

    # -------------------------------------------------------------------------
    # Stage 2: D = T * C + beta * D
    # D[i][l] = sum_{j=0}^{nj-1} T[i][j] * C[j][l] + beta * D[i][l]
    # -------------------------------------------------------------------------

    # Reload C and D pointers since we overwrote r14 and r15
    movq    96(%rsp), %r12   # C
    movq    104(%rsp), %r15  # D

    xorl    %eax, %eax   # i = 0
.L2_i:
    # Compute T_row_ptr = tmp + i * nj * 8
    movq    %rax, %rbp
    imulq   %r9, %rbp
    shll    $3, %rbp
    leaq    (%r10, %rbp), %rbp   # rbp = T_row_ptr

    # Compute D_row_ptr = D + i * nl * 8
    movq    %rax, %r14
    imulq   %r8, %r14
    shll    $3, %r14
    leaq    (%r15, %r14), %r14   # r14 = D_row_ptr

    xorl    %edx, %edx   # l = 0
.L2_l:
    xorl    %ebx, %ebx   # j = 0
    vxorpd  %xmm5, %xmm5, %xmm5  # sum = 0

.L2_j:
    # Load T[i][j] from rbp + j*8
    leaq    (%rbp, %rbx, 8), %rcx
    vmovsd  (%rcx), %xmm2

    # Load C[j][l] from C + (j*nl + l)*8
    movq    %rbx, %rcx
    imulq   %r8, %rcx
    addq    %rdx, %rcx
    shll    $3, %rcx
    leaq    (%r12, %rcx), %rcx
    vmovsd  (%rcx), %xmm3

    # sum += T[i][j] * C[j][l]
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5

    incq    %rbx
    cmpq    %r9, %rbx
    jl      .L2_j

    # D[i][l] = sum + beta * D[i][l]
    leaq    (%r14, %rdx, 8), %rcx
    vmovsd  (%rcx), %xmm6

    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6

    vmovsd  %xmm6, (%rcx)

    incq    %rdx
    cmpq    %r8, %rdx
    jl      .L2_l

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L2_i

    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
