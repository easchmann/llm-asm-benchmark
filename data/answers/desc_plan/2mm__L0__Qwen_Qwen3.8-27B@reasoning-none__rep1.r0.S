    .globl mm2

.text
    .p2align 4

mm2:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    
    mov    8(%rbp), %rbx       # tmp
    mov    16(%rbp), %r12      # A
    mov    24(%rbp), %r13      # B
    mov    32(%rbp), %r14      # C
    mov    40(%rbp), %r15      # D
    
    mov    %rdi, %r10          # ni
    mov    %rsi, %r11          # nj
    mov    %rdx, %r9           # nk
    # rcx = nl, xmm0 = alpha, xmm1 = beta
    
    # PHASE 1
    xor    %r8, %r8            # i = 0
    cmp    %r10, %r8
    jae    .Lphase2
    
.Lp1_i:
    # rsi = &A[i][0]
    mov    %r8, %rax
    imul   %r9, %rax
    sal    %rax, 3
    lea    (%r12, %rax), %rsi
    
    xor    %rax, %rax          # j = 0
    cmp    %r11, %rax
    jae    .Lp1_next_i
    
.Lp1_j:
    vxorpd %xmm2, %xmm2, %xmm2
    xor    %rdx, %rdx
    cmp    %r9, %rdx
    jae    .Lp1_kdone
    
.Lp1_k:
    movsd  (%rsi, %rdx, 8), %xmm3
    mov    %rdx, %rdi
    imul   %r11, %rdi
    sal    %rdi, 3
    lea    (%r13, %rdi), %rdi
    lea    (%rdi, %rax, 8), %rdi
    movsd  (%rdi), %xmm4
    vmulsd %xmm4, %xmm3, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    inc    %rdx
    cmp    %r9, %rdx
    jl     .Lp1_k
    
.Lp1_kdone:
    vmulsd %xmm0, %xmm2, %xmm2
    mov    %r8, %rdi
    imul   %r11, %rdi
    sal    %rdi, 3
    lea    (%rbx, %rdi), %rdi
    movsd  %xmm2, (%rdi, %rax, 8)
    inc    %rax
    cmp    %r11, %rax
    jl     .Lp1_j
    
.Lp1_next_i:
    inc    %r8
    cmp    %r10, %r8
    jl     .Lp1_i
    
    # PHASE 2
.Lphase2:
    xor    %r8, %r8            # i = 0
    cmp    %r10, %r8
    jae    .Ldone
    
.Lp2_i:
    # rsi = &tmp[i][0]
    mov    %r8, %rax
    imul   %r11, %rax
    sal    %rax, 3
    lea    (%rbx, %rax), %rsi
    
    xor    %rax, %rax          # j = 0
    cmp    %rcx, %rax
    jae    .Lp2_next_i
    
.Lp2_j:
    # D[i][j] = beta * D[i][j]
    mov    %r8, %rdi
    imul   %rcx, %rdi
    sal    %rdi, 3
    lea    (%r15, %rdi), %rdi
    movsd  (%rdi, %rax, 8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    
    xor    %rdx, %rdx
    cmp    %r11, %rdx
    jae    .Lp2_kdone
    
.Lp2_k:
    movsd  (%rsi, %rdx, 8), %xmm3
    mov    %rdx, %rdi
    imul   %rcx, %rdi
    sal    %rdi, 3
    lea    (%r14, %rdi), %rdi
    lea    (%rdi, %rax, 8), %rdi
    movsd  (%rdi), %xmm4
    vmulsd %xmm4, %xmm3, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2
    inc    %rdx
    cmp    %r11, %rdx
    jl     .Lp2_k
    
.Lp2_kdone:
    mov    %r8, %rdi
    imul   %rcx, %rdi
    sal    %rdi, 3
    lea    (%r15, %rdi), %rdi
    movsd  %xmm2, (%rdi, %rax, 8)
    inc    %rax
    cmp    %rcx, %rax
    jl     .Lp2_j
    
.Lp2_next_i:
    inc    %r8
    cmp    %r10, %r8
    jl     .Lp2_i
    
.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
