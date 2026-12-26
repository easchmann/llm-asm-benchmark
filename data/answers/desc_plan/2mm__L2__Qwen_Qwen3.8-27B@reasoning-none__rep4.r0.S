    .text
    .globl mm2
    .p2align 4

mm2:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp

    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %r8 = alpha, %r9 = beta
    # 8(%rsp) = tmp, 16(%rsp) = A, 24(%rsp) = B, 32(%rsp) = C, 40(%rsp) = D

    movq %rdi, %r12     # r12 = ni
    movq %rsi, %r13     # r13 = nj
    movq %rdx, %r14     # r14 = nk
    movq %rcx, %r15     # r15 = nl

    movq 8(%rsp),  %rbx   # rbx = tmp
    movq 16(%rsp), %r11   # r11 = A
    movq 24(%rsp), %r10   # r10 = B
    movq 32(%rsp), %r9    # r9  = C
    movq 40(%rsp), %r8    # r8  = D (but r8 was alpha!)

    # Save alpha and beta
    movsd 8(%rsp), %xmm0  # Wait, r8 is alpha, not a memory location
    # Let's load alpha and beta before overwriting r8
    movsd %r8, %xmm2     # xmm2 = alpha
    movsd %r9, %xmm3     # xmm3 = beta

    # Now load pointers
    movq 32(%rsp), %r9    # r9 = C
    movq 40(%rsp), %r8    # r8 = D

    # Phase 1: tmp = alpha * A * B
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     tmp[i,j] = alpha * sum_{k=0}^{nk-1} A[i,k] * B[k,j]

    # i loop
    xorq %rcx, %rcx       # rcx = i
.L1_i:
    cmpq %r12, %rcx
    jge .L1_i_end

    # j loop
    xorq %rax, %rax       # rax = j
.L1_j:
    cmpq %r13, %rax
    jge .L1_j_end

    # k loop for this (i,j)
    vpxordq %xmm0, %xmm0  # xmm0 = 0 (accumulator)
    xorq %rdx, %rdx       # rdx = k
.L1_k:
    cmpq %r14, %rdx
    jge .L1_k_end

    # A[i,k] = A + i*nk*8 + k*8
    # r12=i, r14=nk, r11=A
    imulq %r14, %rcx, %rsi   # rsi = i*nk
    leaq (%r11, %rsi, 8), %rsi  # rsi = A + i*nk*8
    addq %rdx, %rsi
    imulq $8, %rsi, %rsi      # rsi = A[i,k] address
    movsd (%r11, %rsi), %xmm4  # Load A[i,k]

    # B[k,j] = B + k*nj*8 + j*8
    # r13=nj, r10=B, rax=j
    imulq %r13, %rdx, %rsi   # rsi = k*nj
    leaq (%r10, %rsi, 8), %rsi  # rsi = B + k*nj*8
    addq %rax, %rsi
    imulq $8, %rsi, %rsi      # rsi = B[k,j] address
    movsd (%r10, %rsi), %xmm5  # Load B[k,j]

    vmulpd %xmm4, %xmm5, %xmm5
    vaddpd %xmm5, %xmm0, %xmm0

    addq $1, %rdx
    jmp .L1_k
.L1_k_end:

    # Multiply by alpha
    vmulpd %xmm2, %xmm0, %xmm0

    # Store to tmp[i,j]
    # tmp[i,j] = tmp + i*nj*8 + j*8
    # r12=i, r13=nj, rbx=tmp
    imulq %r13, %rcx, %rsi   # rsi = i*nj
    leaq (%rbx, %rsi, 8), %rsi  # rsi = tmp + i*nj*8
    addq %rax, %rsi
    imulq $8, %rsi, %rsi      # rsi = tmp[i,j] address
    movsd %xmm0, (%rbx, %rsi)  # Store

    addq $1, %rax
    jmp .L1_j
.L1_j_end:

    addq $1, %rcx
    jmp .L1_i
.L1_i_end:

    # Phase 2: D = tmp * C + beta * D
    # D[i,l] = sum_{j=0}^{nj-1} tmp[i,j] * C[j,l] + beta * D[i,l]

    xorq %rcx, %rcx       # rcx = i
.L2_i:
    cmpq %r12, %rcx
    jge .L2_i_end

    xorq %rax, %rax       # rax = l
.L2_l:
    cmpq %r15, %rax
    jge .L2_l_end

    vpxordq %xmm0, %xmm0  # xmm0 = 0 (accumulator for sum)
    xorq %rdx, %rdx       # rdx = j
.L2_j:
    cmpq %r13, %rdx
    jge .L2_j_end

    # tmp[i,j] = tmp + i*nj*8 + j*8
    # r12=i, r13=nj, rbx=tmp
    imulq %r13, %rcx, %rsi   # rsi = i*nj
    leaq (%rbx, %rsi, 8), %rsi
    addq %rdx, %rsi
    imulq $8, %rsi, %rsi
    movsd (%rbx, %rsi), %xmm4

    # C[j,l] = C + j*nl*8 + l*8
    # r15=nl, r9=C, rax=l
    imulq %r15, %rdx, %rsi   # rsi = j*nl
    leaq (%r9, %rsi, 8), %rsi
    addq %rax, %rsi
    imulq $8, %rsi, %rsi
    movsd (%r9, %rsi), %xmm5

    vmulpd %xmm4, %xmm5, %xmm5
    vaddpd %xmm5, %xmm0, %xmm0

    addq $1, %rdx
    jmp .L2_j
.L2_j_end:

    # Add beta * D[i,l]
    # D[i,l] = D + i*nl*8 + l*8
    # r12=i, r15=nl, r8=D
    imulq %r15, %rcx, %rsi
    leaq (%r8, %rsi, 8), %rsi
    addq %rax, %rsi
    imulq $8, %rsi, %rsi
    movsd (%r8, %rsi), %xmm1  # Load D[i,l]
    vmulpd %xmm3, %xmm1, %xmm1  # beta * D[i,l]
    vaddpd %xmm1, %xmm0, %xmm0  # Add to sum

    # Store back to D[i,l]
    movsd %xmm0, (%r8, %rsi)

    addq $1, %rax
    jmp .L2_l
.L2_l_end:

    addq $1, %rcx
    jmp .L2_i
.L2_i_end:

    # Restore stack
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
