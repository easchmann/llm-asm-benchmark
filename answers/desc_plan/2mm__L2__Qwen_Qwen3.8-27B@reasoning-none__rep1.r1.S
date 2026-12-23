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

    # Argument Mapping (System V AMD64)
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

    # Load alpha and beta into SSE registers first
    # Since r8/r9 contain alpha/beta, load them before overwriting
    movq    %r8, %xmm0   # alpha
    movq    %r9, %xmm1   # beta

    # Save pointers and sizes
    # r12 = A
    # r13 = B
    # r14 = C
    # r15 = D
    # r10 = tmp
    # r11 = nk
    # r8  = nl
    # r9  = nj
    # rax = i
    # rbx = j
    # rcx = k
    # rdx = l

    movq    80(%rsp), %r12
    movq    88(%rsp), %r13
    movq    96(%rsp), %r14
    movq    104(%rsp), %r15
    movq    72(%rsp), %r10

    movq    %rdx, %r11   # nk
    movq    %rsi, %r9    # nj
    movq    %rcx, %r8    # nl
    # rdi remains ni

    # Stage 1: tmp = alpha * A * B
    # tmp[i][j] = alpha * (A[i][0]*B[0][j] + ... + A[i][nk-1]*B[nk-1][j])
    
    xorl    %eax, %eax   # i = 0
.L1_i:
    # Calculate row offset for A: i * nk * 8
    movq    %rax, %r12_row
    imulq   %r11, %r12_row
    shll    $3, %r12_row
    leaq    (%r12, %r12_row), %r12_row

    # Calculate row offset for tmp: i * nj * 8
    movq    %rax, %r10_row
    imulq   %r9, %r10_row
    shll    $3, %r10_row
    leaq    (%r10, %r10_row), %r10_row

    xorl    %ebx, %ebx   # j = 0
.L1_j:
    # Compute sum for tmp[i][j]
    xorl    %ecx, %ecx   # k = 0
    vxorpd  %xmm5, %xmm5, %xmm5  # sum = 0
    
.L1_k:
    # Load A[i][k]
    # Addr: r12_row + k * 8
    leaq    (%r12_row, %rcx, 8), %r14_idx
    vmovsd  (%r14_idx), %xmm2

    # Load B[k][j]
    # Addr: r13 + (k * nj + j) * 8
    movq    %rcx, %r14_idx
    imulq   %r9, %r14_idx
    addq    %rbx, %r14_idx
    shll    $3, %r14_idx
    leaq    (%r13, %r14_idx), %r14_idx
    vmovsd  (%r14_idx), %xmm3

    # Multiply and Add
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5

    incq    %rcx
    cmpq    %r11, %rcx
    jl      .L1_k

    # Multiply by alpha
    vmulsd  %xmm0, %xmm5, %xmm5

    # Store to tmp[i][j]
    # Addr: r10_row + j * 8
    leaq    (%r10_row, %rbx, 8), %r14_idx
    vmovsd  %xmm5, (%r14_idx)

    incq    %rbx
    cmpq    %r9, %rbx
    jl      .L1_j

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1_i

    # Stage 2: D = tmp * C + beta * D
    # D[i][l] = (tmp[i][0]*C[0][l] + ... + tmp[i][nj-1]*C[nj-1][l]) + beta * D[i][l]
    
    xorl    %eax, %eax   # i = 0
.L2_i:
    # Calculate row offset for tmp: i * nj * 8
    movq    %rax, %r10_row
    imulq   %r9, %r10_row
    shll    $3, %r10_row
    leaq    (%r10, %r10_row), %r10_row

    # Calculate row offset for D: i * nl * 8
    movq    %rax, %r15_row
    imulq   %r8, %r15_row
    shll    $3, %r15_row
    leaq    (%r15, %r15_row), %r15_row

    xorl    %edx, %edx   # l = 0
.L2_l:
    # Compute sum for D[i][l]
    xorl    %ebx, %ebx   # j = 0
    vxorpd  %xmm5, %xmm5, %xmm5  # sum = 0
    
.L2_j:
    # Load tmp[i][j]
    # Addr: r10_row + j * 8
    leaq    (%r10_row, %rbx, 8), %r14_idx
    vmovsd  (%r14_idx), %xmm2

    # Load C[j][l]
    # Addr: r14 + (j * nl + l) * 8
    movq    %rbx, %r14_idx
    imulq   %r8, %r14_idx
    addq    %rdx, %r14_idx
    shll    $3, %r14_idx
    leaq    (%r14, %r14_idx), %r14_idx
    vmovsd  (%r14_idx), %xmm3

    # Multiply and Add
    vmulpd  %xmm2, %xmm3, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5

    incq    %rbx
    cmpq    %r9, %rbx
    jl      .L2_j

    # Load D[i][l]
    # Addr: r15_row + l * 8
    leaq    (%r15_row, %rdx, 8), %r14_idx
    vmovsd  (%r14_idx), %xmm6

    # D[i][l] = sum + beta * D[i][l]
    vmulsd  %xmm1, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6

    # Store back to D[i][l]
    vmovsd  %xmm6, (%r14_idx)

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
