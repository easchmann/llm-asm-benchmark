    .text
    .globl mm2
    .p2align 4

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp

    # System V AMD64 ABI:
    # ni -> %rdi, nj -> %rsi, nk -> %rdx, nl -> %rcx
    # alpha -> %xmm0, beta -> %xmm1
    # tmp -> %r8, A -> %r9, B -> %r10, C -> %r11, D -> 8(%rsp)

    # Save sizes in callee-saved registers
    movq %rdi, %r12     # r12 = ni
    movq %rsi, %r13     # r13 = nj
    movq %rdx, %r14     # r14 = nk
    movq %rcx, %r15     # r15 = nl

    # Save pointers in callee-saved registers
    movq %r8, %rbx      # rbx = tmp
    movq %r9, %rbp      # rbp = A

    # Save alpha and beta in XMM registers
    movapd %xmm0, %xmm4  # xmm4 = alpha
    movapd %xmm1, %xmm5  # xmm5 = beta

    # Save B, C, D bases on stack
    # After 6 pushes and subq $32, original rsp is at %rsp + 32 + 48 = %rsp + 80
    # Original stack: [rsp+80] = ret addr, [rsp+88] = D, etc.
    # Actually, let's compute offsets from current rsp:
    # We pushed 6 registers: 48 bytes
    # Then subq $32: another 32 bytes
    # Total offset from original rsp: 80 bytes
    # Original args: D was at 8(%rsp_original)
    # So D is now at 8 + 80 = 88(%rsp)
    # B was in %r10, C in %r11. Let's save them.
    movq %r10, -24(%rsp)  # base_B
    movq %r11, -16(%rsp)  # base_C
    movq 88(%rsp), -8(%rsp)  # base_D

    # Phase 1: tmp = alpha * A * B
    # tmp is ni x nj. A is ni x nk. B is nk x nj.
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    
    xorq %rcx, %rcx       # rcx = i
.L1_i:
    cmpq %r12, %rcx
    jge .L1_i_end

    # Compute row offsets
    imulq %r14, %rcx, %rax   # rax = i * nk
    leaq (%rbp, %rax, 8), %r10  # r10 = A_row (A + i*nk)
    
    imulq %r13, %rcx, %rax   # rax = i * nj
    leaq (%rbx, %rax, 8), %r11  # r11 = tmp_row (tmp + i*nj)

    # Loop over j in steps of 4
    xorq %rax, %rax       # rax = j
.L1_j:
    # Check if 4 more columns available
    leaq -4(%r13), %r8
    cmpq %rax, %r8
    jg .L1_j_end

    vpxorq %ymm0, %ymm0   # ymm0 = 0

    # Inner loop over k
    xorq %rdx, %rdx       # rdx = k
.L1_k:
    cmpq %r14, %rdx
    jge .L1_k_end

    # Load A[i][k]
    movsd (%r10, %rdx, 8), %xmm1  # xmm1 = A[i][k]
    vbroadcastsd %xmm1, %ymm1     # ymm1 = A[i][k]

    # Load B[k][j..j+3]
    # B is base_B + k*nj + j
    movq -24(%rsp), %r8  # r8 = base_B
    imulq %r13, %rdx, %r9  # r9 = k * nj
    addq %rax, %r9        # r9 = k * nj + j
    vmovupd (%r8, %r9, 8), %ymm2  # ymm2 = B[k][j..j+3]

    vmulpd %ymm1, %ymm2, %ymm2  # ymm2 = A[i][k] * B[k][j..j+3]
    vaddpd %ymm2, %ymm0, %ymm0  # ymm0 += ymm2

    addq $1, %rdx
    jmp .L1_k
.L1_k_end:

    # Multiply by alpha
    vmulpd %ymm4, %ymm0, %ymm0  # ymm0 = alpha * sum

    # Store to tmp[i][j..j+3]
    vmovupd %ymm0, (%r11, %rax, 8)

    addq $4, %rax
    jmp .L1_j
.L1_j_end:

    # Scalar tail for j
    cmpq %rax, %r13
    je .L1_i_next

    vpxord %xmm0, %xmm0   # xmm0 = 0
    xorq %rdx, %rdx       # rdx = k
.L1_k_scalar:
    cmpq %r14, %rdx
    jge .L1_k_scalar_end

    movsd (%r10, %rdx, 8), %xmm1  # A[i][k]
    movq -24(%rsp), %r8  # base_B
    imulq %r13, %rdx, %r9  # r9 = k * nj
    addq %rax, %r9        # r9 = k * nj + j
    movsd (%r8, %r9, 8), %xmm2  # B[k][j]

    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    addq $1, %rdx
    jmp .L1_k_scalar
.L1_k_scalar_end:

    vmulpd %xmm4, %xmm0, %xmm0  # alpha * sum
    movsd %xmm0, (%r11, %rax, 8)

.L1_i_next:
    addq $1, %rcx
    jmp .L1_i
.L1_i_end:

    # Phase 2: D = tmp * C + beta * D
    # D is ni x nl. tmp is ni x nj. C is nj x nl.
    # D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    
    xorq %rcx, %rcx       # rcx = i
.L2_i:
    cmpq %r12, %rcx
    jge .L2_i_end

    # Compute row offsets
    imulq %r13, %rcx, %rax   # rax = i * nj
    leaq (%rbx, %rax, 8), %r10  # r10 = tmp_row

    imulq %r15, %rcx, %rax   # rax = i * nl
    movq -8(%rsp), %r11      # r11 = base_D
    leaq (%r11, %rax, 8), %r11  # r11 = D_row

    # Loop over l in steps of 4
    xorq %rax, %rax       # rax = l
.L2_l:
    leaq -4(%r15), %r8
    cmpq %rax, %r8
    jg .L2_l_end

    vpxorq %ymm0, %ymm0   # ymm0 = 0

    # Inner loop over j
    xorq %rdx, %rdx       # rdx = j
.L2_j:
    cmpq %r13, %rdx
    jge .L2_j_end

    # Load tmp[i][j]
    movsd (%r10, %rdx, 8), %xmm1  # xmm1 = tmp[i][j]
    vbroadcastsd %xmm1, %ymm1     # ymm1 = tmp[i][j]

    # Load C[j][l..l+3]
    # C is base_C + j*nl + l
    movq -16(%rsp), %r8  # r8 = base_C
    imulq %r15, %rdx, %r9  # r9 = j * nl
    addq %rax, %r9        # r9 = j * nl + l
    vmovupd (%r8, %r9, 8), %ymm2  # ymm2 = C[j][l..l+3]

    vmulpd %ymm1, %ymm2, %ymm2  # ymm2 = tmp[i][j] * C[j][l..l+3]
    vaddpd %ymm2, %ymm0, %ymm0  # ymm0 += ymm2

    addq $1, %rdx
    jmp .L2_j
.L2_j_end:

    # Load D[i][l..l+3] and add beta * D
    vmovupd (%r11, %rax, 8), %ymm3  # ymm3 = D[i][l..l+3]
    vmulpd %ymm5, %ymm3, %ymm3   # ymm3 = beta * D[i][l..l+3]
    vaddpd %ymm3, %ymm0, %ymm0   # ymm0 = sum + beta * D

    # Store to D[i][l..l+3]
    vmovupd %ymm0, (%r11, %rax, 8)

    addq $4, %rax
    jmp .L2_l
.L2_l_end:

    # Scalar tail for l
    cmpq %rax, %r15
    je .L2_i_next

    vpxord %xmm0, %xmm0   # xmm0 = 0
    xorq %rdx, %rdx       # rdx = j
.L2_j_scalar:
    cmpq %r13, %rdx
    jge .L2_j_scalar_end

    movsd (%r10, %rdx, 8), %xmm1  # tmp[i][j]
    movq -16(%rsp), %r8  # base_C
    imulq %r15, %rdx, %r9  # r9 = j * nl
    addq %rax, %r9        # r9 = j * nl + l
    movsd (%r8, %r9, 8), %xmm2  # C[j][l]

    vmulpd %xmm1, %xmm2, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0

    addq $1, %rdx
    jmp .L2_j_scalar
.L2_j_scalar_end:

    movsd (%r11, %rax, 8), %xmm3  # D[i][l]
    vmulpd %xmm5, %xmm3, %xmm3   # beta * D[i][l]
    vaddpd %xmm3, %xmm0, %xmm0   # sum + beta * D
    movsd %xmm0, (%r11, %rax, 8)

.L2_i_next:
    addq $1, %rcx
    jmp .L2_i
.L2_i_end:

    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
