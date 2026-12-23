    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          # align stack

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A
    # stack at 16(%rbp): B, 24(%rbp): C, 32(%rbp): D

    movq  %rdi, %r12        # ni
    movq  %rsi, %r13        # nj
    movq  %rdx, %r14        # nk
    movq  %rcx, %r15        # nl

    # Load beta into xmm15 (float since double)
    vmovsd %xmm1, %xmm15
    # Keep alpha in xmm14
    vmovsd %xmm0, %xmm14

    # rbx = tmp, r10 = A, r11 = B, rcx = C, rdx = D
    movq  %r8, %rbx
    movq  %r9, %r10
    movq  16(%rbp), %r11    # B
    movq  24(%rbp), %rcx    # C
    movq  32(%rbp), %rdx    # D

    # ============================================
    # First part: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================
    xorq  %r8, %r8          # i = 0
.L1_loop_i:
    cmpq  %r12, %r8
    jge   .L1_end_i

    xorq  %r9, %r9          # j = 0
.L1_loop_j:
    cmpq  %r13, %r9
    jge   .L1_end_j

    # compute dot product for tmp[i][j]
    # p = A + i*nk
    movq  %r14, %rax
    imulq %r8, %rax         # rax = i*nk
    leaq  (%r10,%rax,8), %rsi   # rsi = &A[i][0]

    # q = B + j
    leaq  (%r11,%r9,8), %rdi   # rdi = &B[0][j]

    # sum in xmm0
    vxorpd %xmm0, %xmm0, %xmm0
    xorq  %rax, %rax        # k = 0
.L1_loop_k:
    cmpq  %r14, %rax
    jge   .L1_end_k

    # load A[i][k] and B[k][j]
    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdi,%rax,8), %xmm2   # B is nj columns, but k row index? remember B layout: B[k][j] = B[k*nj + j]
    # Actually need to compute address properly. Let's fix: B[k][j] = *(B + k*nj + j)
    # Use imul each time? Better: step by nj each iteration.
    # We'll adjust below.

    # We'll use a different approach for B: keep it simple, compute address each time
    # continue later.

    # For now, we'll fix B addressing:
    # We'll use rdi = B + j, and increment by nj * 8 each k
    # Already have rdi = B + j, we'll increment it by nj*8 each iteration

    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq  $1, %rax
    addq  %r13, %rdi        # B next row, same column j
    jmp .L1_loop_k
.L1_end_k:

    # multiply by alpha
    vmulsd %xmm14, %xmm0, %xmm0
    # store to tmp[i][j]
    movq  %r13, %rax
    imulq %r8, %rax
    addq  %r9, %rax
    leaq  (%rbx,%rax,8), %rsi
    vmovsd %xmm0, (%rsi)

    incq  %r9
    jmp .L1_loop_j
.L1_end_j:
    incq  %r8
    jmp .L1_loop_i
.L1_end_i:

    # ============================================
    # Second part: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
    # ============================================
    xorq  %r8, %r8          # i = 0
.L2_loop_i:
    cmpq  %r12, %r8
    jge   .L2_end_i

    xorq  %r9, %r9          # j = 0
.L2_loop_j:
    cmpq  %r15, %r9
    jge   .L2_end_j

    # compute sum_k tmp[i][k]*C[k][j]
    # tmp[i][k] = *(tmp + i*nj + k)
    # C[k][j] = *(C + k*nl + j)
    movq  %r13, %rax
    imulq %r8, %rax         # i*nj
    leaq  (%rbx,%rax,8), %rsi   # &tmp[i][0]

    leaq  (%rcx,%r9,8), %rdi   # &C[0][j] (but C has nl columns, so step by nl each k)

    vxorpd %xmm0, %xmm0, %xmm0
    xorq  %rax, %rax        # k = 0
.L2_loop_k:
    cmpq  %r13, %rax
    jge   .L2_end_k

    vmovsd (%rsi,%rax,8), %xmm1
    vmovsd (%rdi), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq  $1, %rax
    addq  %r15, %rdi        # next row, same column j
    jmp .L2_loop_k
.L2_end_k:

    # now D[i][j] = beta*D[i][j] + sum
    # compute D index
    movq  %r15, %rax
    imulq %r8, %rax
    addq  %r9, %rax
    leaq  (%rdx,%rax,8), %rsi
    vmovsd (%rsi), %xmm1
    vmulsd %xmm15, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)

    incq  %r9
    jmp .L2_loop_j
.L2_end_j:
    incq  %r8
    jmp .L2_loop_i
.L2_end_i:

    # Epilogue
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size mm2, .-mm2
