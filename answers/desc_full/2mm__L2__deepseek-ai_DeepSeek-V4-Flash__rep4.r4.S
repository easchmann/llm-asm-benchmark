    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8  = tmp, r9  = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    movq  %rdi, %r14             # ni
    movq  %rsi, %r15             # nj
    movq  %rdx, %r13             # nk
    movq  %rcx, %r12             # nl
    movq  16(%rbp), %rbx         # B
    movq  24(%rbp), %r11         # C
    movq  32(%rbp), %rdx         # D

    # ---- Step 1: tmp = alpha * A * B (ni x nj) ----
    xorq  %r10, %r10             # i = 0
.L1_i_loop:
    cmpq  %r14, %r10
    jge   .L1_end_i

    xorq  %rsi, %rsi             # j = 0
.L1_j_loop:
    cmpq  %r15, %rsi
    jge   .L1_end_j

    vxorpd %xmm2, %xmm2, %xmm2   # accumulator = 0
    xorq  %rax, %rax             # k = 0
.L1_k_loop:
    cmpq  %r13, %rax
    jge   .L1_end_k

    # Load A[i*nk + k]
    movq  %r10, %rcx
    imulq %r13, %rcx
    addq  %rax, %rcx
    vmovsd (%r9,%rcx,8), %xmm3   # A_val

    # Load B[k*nj + j]
    movq  %rax, %rcx
    imulq %r15, %rcx
    addq  %rsi, %rcx
    vmovsd (%rbx,%rcx,8), %xmm4  # B_val

    vfmadd231sd %xmm3, %xmm4, %xmm2   # acc += A_val * B_val

    incq  %rax
    jmp   .L1_k_loop
.L1_end_k:
    vmulsd %xmm0, %xmm2, %xmm2   # alpha * acc

    movq  %r10, %rcx
    imulq %r15, %rcx
    addq  %rsi, %rcx
    vmovsd %xmm2, (%r8,%rcx,8)   # tmp[i*nj+j] = alpha * sum

    incq  %rsi
    jmp   .L1_j_loop
.L1_end_j:
    incq  %r10
    jmp   .L1_i_loop
.L1_end_i:

    # ---- Step 2: D = tmp * C + beta * D ----
    xorq  %r10, %r10             # i = 0
.L2_i_loop:
    cmpq  %r14, %r10
    jge   .L2_end_i

    xorq  %rdi, %rdi             # l = 0
.L2_l_loop:
    cmpq  %r12, %rdi
    jge   .L2_end_l

    vxorpd %xmm3, %xmm3, %xmm3   # sum = 0
    xorq  %rsi, %rsi             # j = 0
.L2_j_loop:
    cmpq  %r15, %rsi
    jge   .L2_end_j

    # load tmp[i*nj + j]
    movq  %r10, %rcx
    imulq %r15, %rcx
    addq  %rsi, %rcx
    vmovsd (%r8,%rcx,8), %xmm4   # tmp_val

    # load C[j*nl + l]
    movq  %rsi, %rcx
    imulq %r12, %rcx
    addq  %rdi, %rcx
    vmovsd (%r11,%rcx,8), %xmm5  # C_val

    vfmadd231sd %xmm4, %xmm5, %xmm3   # sum += tmp_val * C_val

    incq  %rsi
    jmp   .L2_j_loop
.L2_end_j:
    # sum in xmm3
    movq  %r10, %rcx
    imulq %r12, %rcx
    addq  %rdi, %rcx
    vmovsd (%rdx,%rcx,8), %xmm6   # D_old

    vmulsd %xmm1, %xmm6, %xmm6   # beta * D_old
    vaddsd %xmm3, %xmm6, %xmm6   # + sum

    vmovsd %xmm6, (%rdx,%rcx,8)  # D[i*nl+l] = result

    incq  %rdi
    jmp   .L2_l_loop
.L2_end_l:
    incq  %r10
    jmp   .L2_i_loop
.L2_end_i:

    # Restore
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm2, .-mm2
