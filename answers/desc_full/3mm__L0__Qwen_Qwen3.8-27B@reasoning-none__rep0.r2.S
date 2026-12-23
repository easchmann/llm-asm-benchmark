    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rax
    subq    $32, %rsp

    # Arguments
    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl
    movq    %r8,  %rbx      # rbx = nm
    movq    %r9,  %r10      # r10 = E
    movq    8(%rsp), %r11   # r11 = A
    movq    16(%rsp), %r8   # r8 = B
    movq    24(%rsp), %r9   # r9 = F
    movq    32(%rsp), -8(%rsp)   # Save C to stack
    movq    40(%rsp), -16(%rsp)  # Save D to stack
    movq    48(%rsp), -24(%rsp)  # Save G to stack

    # Part 1: E = A * B
    testq   %r12, %r12
    jz      .Lp2_start

    xorq    %rsi, %rsi
.Lp1_i:
    # i = rsi
    # A_row = A + i*nk*8
    # E_row = E + i*nj*8
    movq    %rsi, %rax
    imulq   %r14, %rax
    leaq    (%r11, %rax, 8), %rax    # rax = &A[i][0]
    
    movq    %rsi, %rcx
    imulq   %r13, %rcx
    leaq    (%r10, %rcx, 8), %rcx    # rcx = &E[i][0]
    
    xorq    %rdx, %rdx
.Lp1_j:
    # j = rdx
    xorpd   %xmm0, %xmm0
    xorq    %rdi, %rdi
.Lp1_k:
    # k = rdi
    movsd   (%rax, %rdi, 8), %xmm1
    
    movq    %rdi, %r8
    imulq   %r13, %r8
    addq    %rdx, %r8
    movsd   (%r8, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdi
    cmpq    %r14, %rdi
    jl      .Lp1_k
    
    movsd   %xmm0, (%rcx, %rdx, 8)
    
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lp1_j
    
    incq    %rsi
    cmpq    %r12, %rsi
    jl      .Lp1_i

.Lp2_start:
    # Part 2: F = C * D
    testq   %r13, %r13
    jz      .Lp3_start

    movq    -8(%rsp), %rax    # rax = C
    movq    -16(%rsp), %rcx   # rcx = D

    xorq    %rsi, %rsi
.Lp2_i:
    # i = rsi (over nj)
    movq    %rsi, %r11
    imulq   %rbx, %r11
    leaq    (%rax, %r11, 8), %r11    # r11 = &C[i][0]
    
    movq    %rsi, %r8
    imulq   %r15, %r8
    leaq    (%r9, %r8, 8), %r8       # r8 = &F[i][0]
    
    xorq    %rdx, %rdx
.Lp2_j:
    # j = rdx (over nl)
    xorpd   %xmm0, %xmm0
    xorq    %rdi, %rdi
.Lp2_k:
    # k = rdi
    movsd   (%r11, %rdi, 8), %xmm1
    
    movq    %rdi, %r12
    imulq   %r15, %r12
    addq    %rdx, %r12
    movsd   (%rcx, %r12, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdi
    cmpq    %rbx, %rdi
    jl      .Lp2_k
    
    movsd   %xmm0, (%r8, %rdx, 8)
    
    incq    %rdx
    cmpq    %r15, %rdx
    jl      .Lp2_j
    
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .Lp2_i

.Lp3_start:
    # Part 3: G = E * F
    # G[i*nl + j] = sum_k E[i*nj + k] * F[k*nl + j]
    testq   %r12, %r12
    jz      .Ldone

    movq    -24(%rsp), %rax    # rax = G

    xorq    %rsi, %rsi
.Lp3_i:
    # i = rsi (over ni)
    # E_row = E + i*nj
    # G_row = G + i*nl
    movq    %rsi, %r11
    imulq   %r13, %r11
    leaq    (%r10, %r11, 8), %r11    # r11 = &E[i][0]
    
    movq    %rsi, %r8
    imulq   %r15, %r8
    leaq    (%rax, %r8, 8), %r8      # r8 = &G[i][0]
    
    xorq    %rdx, %rdx
.Lp3_j:
    # j = rdx (over nl)
    xorpd   %xmm0, %xmm0
    xorq    %rdi, %rdi
.Lp3_k:
    # k = rdi (over nj)
    movsd   (%r11, %rdi, 8), %xmm1
    
    movq    %rdi, %r12
    imulq   %r15, %r12
    addq    %rdx, %r12
    movsd   (%r9, %r12, 8), %xmm2
    
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdi
    cmpq    %r13, %rdi
    jl      .Lp3_k
    
    movsd   %xmm0, (%r8, %rdx, 8)
    
    incq    %rdx
    cmpq    %r15, %rdx
    jl      .Lp3_j
    
    incq    %rsi
    cmpq    %r12, %rsi
    jl      .Lp3_i

.Ldone:
    addq    $32, %rsp
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm3, .-mm3
