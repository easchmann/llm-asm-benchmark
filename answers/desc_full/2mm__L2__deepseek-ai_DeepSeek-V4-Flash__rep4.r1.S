# mm2.s
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A,
#          const double *B, const double *C,
#          double *D)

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
    subq  $8, %rsp               # align stack

    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8  = tmp, r9  = A
    # 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
    movq  %rdi, %r14             # ni
    movq  %rsi, %r15             # nj
    movq  %rdx, %r13             # nk
    movq  %rcx, %r12             # nl  (keep this safe)
    movq  16(%rbp), %rbx         # B
    movq  24(%rbp), %rcx         # C
    movq  32(%rbp), %rdx         # D
    # tmp already in r8, A in r9

    # ---- Step 1: tmp = alpha * A * B (ni x nj) ----
    # Loop over i in [0, ni)
    xorq  %r10, %r10             # i = 0
.Li_loop:
    cmpq  %r14, %r10
    jge   .Lend_i

    # Loop over j in [0, nj)
    xorq  %r11, %r11             # j = 0
.Lj_loop:
    cmpq  %r15, %r11
    jge   .Lend_j

    # Compute tmp[i*nj + j] = alpha * sum_k A[i*nk + k] * B[k*nj + j]
    vxorpd %xmm2, %xmm2, %xmm2   # accumulator = 0
    xorq  %rax, %rax             # k = 0
.Lk_loop:
    cmpq  %r13, %rax
    jge   .Lend_k

    # Load A[i*nk + k]
    movq  %r10, %rcx
    imulq %r13, %rcx             # i*nk
    addq  %rax, %rcx             # i*nk + k
    vmovsd (%r9,%rcx,8), %xmm3   # A_val

    # Load B[k*nj + j]
    movq  %rax, %rcx
    imulq %r15, %rcx             # k*nj
    addq  %r11, %rcx             # k*nj + j
    vmovsd (%rbx,%rcx,8), %xmm4  # B_val

    vfmadd231sd %xmm3, %xmm4, %xmm2   # acc += A_val * B_val

    incq  %rax
    jmp   .Lk_loop
.Lend_k:
    # Multiply by alpha
    vmulsd %xmm0, %xmm2, %xmm2

    # Store to tmp[i*nj + j]
    movq  %r10, %rcx
    imulq %r15, %rcx             # i*nj
    addq  %r11, %rcx             # i*nj + j
    vmovsd %xmm2, (%r8,%rcx,8)

    incq  %r11
    jmp   .Lj_loop
.Lend_j:
    incq  %r10
    jmp   .Li_loop
.Lend_i:

    # ---- Step 2: D = tmp * C + beta * D ----
    # D is ni x nl, C is nj x nl
    # Loop over i in [0, ni)
    xorq  %r10, %r10             # i = 0
.Li2_loop:
    cmpq  %r14, %r10
    jge   .Lend_i2

    # Loop over l in [0, nl)
    xorq  %r11, %r11             # l = 0
.Ll_loop:
    cmpq  %r12, %r11
    jge   .Lend_l

    # Compute sum = tmp[i*nj + j] * C[j*nl + l]  for j in [0,nj)
    vxorpd %xmm3, %xmm3, %xmm3   # sum = 0
    xorq  %rax, %rax             # j = 0
.Lj2_loop:
    cmpq  %r15, %rax
    jge   .Lend_j2

    # load tmp[i*nj + j]
    movq  %r10, %rcx
    imulq %r15, %rcx
    addq  %rax, %rcx
    vmovsd (%r8,%rcx,8), %xmm4   # tmp_val

    # load C[j*nl + l]
    movq  %rax, %rcx
    imulq %r12, %rcx
    addq  %r11, %rcx
    vmovsd (%rcx2,%rcx,8), %xmm5  # C_val

    vfmadd231sd %xmm4, %xmm5, %xmm3   # sum += tmp_val * C_val

    incq  %rax
    jmp   .Lj2_loop
.Lend_j2:
    # sum is in xmm3
    # Load D[i*nl + l]
    movq  %r10, %rcx
    imulq %r12, %rcx
    addq  %r11, %rcx
    vmovsd (%rdx,%rcx,8), %xmm6   # D_old

    # result = beta * D_old + sum
    vmulsd %xmm1, %xmm6, %xmm6   # beta * D_old
    vaddsd %xmm3, %xmm6, %xmm6   # + sum

    # store back to D
    vmovsd %xmm6, (%rdx,%rcx,8)

    incq  %r11
    jmp   .Ll_loop
.Lend_l:
    incq  %r10
    jmp   .Li2_loop
.Lend_i2:

    # Restore callee-saved and return
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm2, .-mm2
