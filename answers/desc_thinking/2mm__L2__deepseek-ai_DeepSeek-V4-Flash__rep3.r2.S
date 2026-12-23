    .text
    .globl mm2
    .type mm2, @function

mm2:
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

    movq  %rdi, %r12          # ni
    movq  %rsi, %r13          # nj
    movq  %rdx, %r14          # nk
    movq  %rcx, %r15          # nl

    movq  %r8, %r10           # save tmp pointer in r10 (callee-saved)
    movq  %r9, %r11           # save A pointer in r11
    movq  16(%rbp), %rbx      # B
    movq  24(%rbp), %rcx      # C
    movq  32(%rbp), %rdx      # D

    # ---- tmp = alpha * A * B ----
    xorq  %r8, %r8            # i = 0 (use r8 as loop counter)
.Li_loop:
    cmpq  %r12, %r8
    jge   .L_done_AB

    # for j from 0 to nj-1
    xorq  %r9, %r9            # j = 0 (use r9 as loop counter)
.Lj_loop:
    cmpq  %r13, %r9
    jge   .L_next_i

    # compute tmp[i*nj + j] = sum over k of A[i*nk+k] * B[k*nj+j]
    vxorpd %xmm2, %xmm2, %xmm2   # accumulator = 0
    xorq  %rax, %rax          # k = 0
.Lk_loop:
    cmpq  %r14, %rax
    jge   .L_end_k

    # load A[i*nk + k]
    movq  %r8, %rdi
    imulq %r14, %rdi
    addq  %rax, %rdi
    leaq  (%r11,%rdi,8), %rdi   # &A[i*nk + k]

    # load B[k*nj + j]
    movq  %rax, %rsi
    imulq %r13, %rsi
    addq  %r9, %rsi
    leaq  (%rbx,%rsi,8), %rsi   # &B[k*nj + j]

    vmovsd (%rdi), %xmm4
    vmovsd (%rsi), %xmm5
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2

    incq  %rax
    jmp   .Lk_loop
.L_end_k:
    # multiply sum by alpha
    vmulsd %xmm0, %xmm2, %xmm2

    # store to tmp[i*nj + j]
    movq  %r8, %rax
    imulq %r13, %rax
    addq  %r9, %rax
    leaq  (%r10,%rax,8), %rax
    vmovsd %xmm2, (%rax)

    incq  %r9
    jmp   .Lj_loop
.L_next_i:
    incq  %r8
    jmp   .Li_loop

.L_done_AB:
    # Now D = tmp * C + beta * D
    xorq  %r8, %r8            # i = 0
.Li2_loop:
    cmpq  %r12, %r8
    jge   .L_finish

    xorq  %r9, %r9            # j = 0
.Lj2_loop:
    cmpq  %r15, %r9
    jge   .L_next_i2

    # D[i*nl + j] = beta * D[i*nl + j] + sum_l tmp[i*nj + l] * C[l*nl + j]
    vxorpd %xmm2, %xmm2, %xmm2   # accumulator = 0
    xorq  %rax, %rax          # l = 0
.Ll_loop:
    cmpq  %r13, %rax
    jge   .L_end_l

    # tmp[i*nj + l]
    movq  %r8, %rdi
    imulq %r13, %rdi
    addq  %rax, %rdi
    leaq  (%r10,%rdi,8), %rdi

    # C[l*nl + j]
    movq  %rax, %rsi
    imulq %r15, %rsi
    addq  %r9, %rsi
    leaq  (%rcx,%rsi,8), %rsi

    vmovsd (%rdi), %xmm4
    vmovsd (%rsi), %xmm5
    vmulsd %xmm4, %xmm5, %xmm6
    vaddsd %xmm6, %xmm2, %xmm2

    incq  %rax
    jmp   .Ll_loop
.L_end_l:
    # D = tmp*C + beta*D
    movq  %r8, %rax
    imulq %r15, %rax
    addq  %r9, %rax
    leaq  (%rdx,%rax,8), %rax
    vmovsd (%rax), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rax)

    incq  %r9
    jmp   .Lj2_loop
.L_next_i2:
    incq  %r8
    jmp   .Li2_loop

.L_finish:
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm2, .-mm2
