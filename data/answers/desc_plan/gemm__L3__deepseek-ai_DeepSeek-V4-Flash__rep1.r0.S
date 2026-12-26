.globl gemm
.type gemm, @function

gemm:
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Copy arguments to callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # C (will keep original)
    movq %r8, %rbx           # A
    movq %r9, %rsi           # B

    # Broadcast alpha and beta to all lanes (for scalar ops, just keep in xmm)
    # We'll use scalar SSE2 for simplicity and correctness.

    # Outer loop over i
    xorq %rax, %rax          # i = 0
.Lloop_i:
    cmpq %r12, %rax
    jge .Lend_i

    # Compute A_row = A + i*nk*8
    movq %rbx, %rcx          # rcx = A
    movq %rax, %rdx
    imulq %r14, %rdx         # i*nk
    shlq $3, %rdx
    addq %rdx, %rcx          # rcx = &A[i][0]

    # Compute C_row = C + i*nj*8
    movq %r15, %rdi          # rdi = C
    movq %rax, %rdx
    imulq %r13, %rdx         # i*nj
    shlq $3, %rdx
    addq %rdx, %rdi          # rdi = &C[i][0]

    # Middle loop over j
    xorq %r8, %r8            # j = 0
.Lloop_j:
    cmpq %r13, %r8
    jge .Lnext_i

    # Compute sum = 0
    vxorps %xmm2, %xmm2, %xmm2   # sum = 0.0

    # Inner loop over k
    xorq %r9, %r9            # k = 0
.Lloop_k:
    cmpq %r14, %r9
    jge .Lend_k

    # Load A[i][k] and B[k][j]
    # A[i][k] = rcx + k*8
    movsd (%rcx, %r9, 8), %xmm3   # xmm3 = A[i][k]

    # B[k][j] = B + k*nj*8 + j*8
    movq %rsi, %rdx               # rdx = B
    imulq %r13, %r9, %r10         # r10 = k*nj
    shlq $3, %r10                 # *8
    addq %r10, %rdx
    movq %r8, %r10
    shlq $3, %r10
    addq %r10, %rdx               # rdx = &B[k][j]
    movsd (%rdx), %xmm4           # xmm4 = B[k][j]

    # sum += A[i][k] * B[k][j]
    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm2, %xmm2

    incq %r9
    jmp .Lloop_k
.Lend_k:

    # Compute result = alpha*sum + beta*C[i][j]
    # Load C[i][j]
    movsd (%rdi, %r8, 8), %xmm6   # xmm6 = C[i][j]

    # alpha*sum
    vmulsd %xmm0, %xmm2, %xmm2     # xmm2 = alpha*sum   (xmm0 holds alpha)
    # beta*C
    vmulsd %xmm1, %xmm6, %xmm6     # xmm6 = beta*C
    # add
    vaddsd %xmm2, %xmm6, %xmm6

    # Store back
    movsd %xmm6, (%rdi, %r8, 8)

    incq %r8
    jmp .Lloop_j
.Lnext_i:
    incq %rax
    jmp .Lloop_i
.Lend_i:

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size gemm, .-gemm
