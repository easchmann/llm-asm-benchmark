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

    # Save alpha and beta
    movapd %xmm0, %xmm4  # xmm4 = alpha
    movapd %xmm1, %xmm5  # xmm5 = beta

    # B, C, D are in r10, r11, and stack. 
    # We'll reload D from stack. B and C we'll handle with volatile regs or reload.
    # Since r10 and r11 are volatile, we can use them for indices/pointers if we save the bases.
    # But we need B and C bases. Let's save them on stack to be safe, or use volatile regs carefully.
    # r10 = B, r11 = C. Let's move them to volatile regs that we won't clobber, or just reload.
    # Actually, r10 and r11 are still holding B and C bases now!
    # D is at 8(%rsp) originally. But we have subq $8, %rsp and pushes.
    # Original stack: 
    # [rsp]   : return addr (implicit)
    # [rsp+8] : D
    # ...
    # Current stack after pushes and subq 8:
    # We pushed rbp, rbx, r12, r13, r14, r15 (6 * 8 = 48 bytes)
    # subq $8, %rsp adds 8 bytes.
    # Total offset from original rsp is 48 + 8 = 56.
    # So D is at 8 + 56 = 64(%rsp).
    movq 64(%rsp), %r14  # Wait, r14 is nk. Conflict!
    # Let's use a different register for D base or save it on stack.
    # Let's save D base in %r11? No, r11 is C.
    # Let's save D base in %r10? No, r10 is B.
    # Let's use stack for D base.
    movq 64(%rsp), -8(%rsp)   # -8(%rsp) = base_D
    movq %r10, -16(%rsp)      # -16(%rsp) = base_B
    movq %r11, -24(%rsp)      # -24(%rsp) = base_C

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

    vpxor %ymm0, %ymm0   # ymm0 = 0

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
    movq -16(%rsp), %r8  # r8 = base_B
    imulq %r13, %rdx, %r9  # r9 = k * nj
    addq %rax, %r9        # r9 = k * nj + j
    movupd (%r8, %r9, 8), %ymm2  # ymm2 = B[k][j..j+3]

    vmulpd %ymm1, %ymm2, %ymm2  # ymm2 = A[i][k] * B[k][j..j+3]
    vaddpd %ymm2, %ymm0, %ymm0  # ymm0 += ymm2

    addq $1, %rdx
    jmp .L1_k
.L1_k_end:

    # Multiply by alpha
    vmulpd %xmm4, %ymm0, %ymm0  # ymm0 = alpha * sum

    # Store to tmp[i][j..j+3]
    movupd %ymm0, (%r11, %rax, 8)

    addq $4, %rax
    jmp .L1_j
.L1_j_end:

    # Scalar tail for j
    cmpq %rax, %r13
    je .L1_i_next

    vpxor %xmm0, %xmm0   # xmm0 = 0
    xorq %rdx, %rdx       # rdx = k
.L1_k_scalar:
    cmpq %r14, %rdx
    jge .L1_k_scalar_end

    movsd (%r10, %rdx, 8), %xmm1  # A[i][k]
    movq -16(%rsp), %r8  # base_B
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

    vpxor %ymm0, %ymm0   # ymm0 = 0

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
    movq -24(%rsp), %r8  # r8 = base_C
    imulq %r15, %rdx, %r9  # r9 = j * nl
    addq %rax, %r9        # r9 = j * nl + l
    movupd (%r8, %r9, 8), %ymm2  # ymm2 = C[j][l..l+3]

    vmulpd %ymm1, %ymm2, %ymm2  # ymm2 = tmp[i][j] * C[j][l..l+3]
    vaddpd %ymm2, %ymm0, %ymm0  # ymm0 += ymm2

    addq $1, %rdx
    jmp .L2_j
.L2_j_end:

    # Load D[i][l..l+3] and add beta * D
    movupd (%r11, %rax, 8), %ymm3  # ymm3 = D[i][l..l+3]
    vmulpd %xmm5, %ymm3, %ymm3   # ymm3 = beta * D[i][l..l+3]
    vaddpd %ymm3, %ymm0, %ymm0   # ymm0 = sum + beta * D

    # Store to D[i][l..l+3]
    movupd %ymm0, (%r11, %rax, 8)

    addq $4, %rax
    jmp .L2_l
.L2_l_end:

    # Scalar tail for l
    cmpq %rax, %r15
    je .L2_i_next

    vpxor %xmm0, %xmm0   # xmm0 = 0
    xorq %rdx, %rdx       # rdx = j
.L2_j_scalar:
    cmpq %r13, %rdx
    jge .L2_j_scalar_end

    movsd (%r10, %rdx, 8), %xmm1  # tmp[i][j]
    movq -24(%rsp), %r8  # base_C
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

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
