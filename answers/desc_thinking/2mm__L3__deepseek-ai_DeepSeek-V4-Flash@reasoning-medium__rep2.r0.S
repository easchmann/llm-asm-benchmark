    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp

    # store alpha and beta
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)

    # store sizes
    movq %rdi, 16(%rsp)   # ni
    movq %rsi, 24(%rsp)   # nj
    movq %rdx, 32(%rsp)   # nk
    movq %rcx, 40(%rsp)   # nl

    # store pointers
    movq %r8, %rbx        # tmp
    movq %r9, %rbp        # A
    movq 120(%rsp), %r12  # B
    movq 128(%rsp), %r13  # C
    movq 136(%rsp), %r14  # D

    # ---------- tmp = alpha * (A * B) ----------
    movq 16(%rsp), %rax
    testq %rax, %rax
    jle .Lfirst_done
    xorl %r10d, %r10d     # i = 0
.Li_loop:
    movq 24(%rsp), %rax   # nj
    testq %rax, %rax
    jle .Lnext_i
    xorl %r11d, %r11d     # j = 0
.Lj_loop:
    xorpd %xmm0, %xmm0    # sum = 0.0
    movq 32(%rsp), %rax   # nk
    testq %rax, %rax
    jle .Lstore_tmp
    xorl %edx, %edx       # k = 0
.Lk_loop:
    # A[i*nk + k]
    movq 32(%rsp), %rcx
    imulq %r10, %rcx      # i*nk
    addq %rdx, %rcx       # + k
    leaq (%rbp,%rcx,8), %rax
    movsd (%rax), %xmm1   # a_ik
    # B[k*nj + j]
    movq 24(%rsp), %rcx
    imulq %rdx, %rcx      # k*nj
    addq %r11, %rcx       # + j
    leaq (%r12,%rcx,8), %rax
    movsd (%rax), %xmm2   # b_kj
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rdx
    cmpq 32(%rsp), %rdx
    jl .Lk_loop
.Lstore_tmp:
    mulsd 0(%rsp), %xmm0  # * alpha
    # tmp[i*nj + j] = alpha * sum
    movq 24(%rsp), %rcx
    imulq %r10, %rcx      # i*nj
    addq %r11, %rcx       # + j
    leaq (%rbx,%rcx,8), %rax
    movsd %xmm0, (%rax)
    incq %r11
    cmpq 24(%rsp), %r11
    jl .Lj_loop
.Lnext_i:
    incq %r10
    cmpq 16(%rsp), %r10
    jl .Li_loop
.Lfirst_done:

    # ---------- D = beta*D + tmp * C ----------
    movq 16(%rsp), %rax
    testq %rax, %rax
    jle .Lsecond_done
    xorl %r10d, %r10d     # i = 0
.Li2_loop:
    movq 40(%rsp), %rax   # nl
    testq %rax, %rax
    jle .Lnext_i2
    xorl %r11d, %r11d     # l = 0
.Ll2_loop:
    xorpd %xmm0, %xmm0    # sum = 0.0
    movq 24(%rsp), %rax   # nj
    testq %rax, %rax
    jle .Lstore_D
    xorl %edx, %edx       # j = 0
.Lj2_loop:
    # tmp[i*nj + j]
    movq 24(%rsp), %rcx
    imulq %r10, %rcx      # i*nj
    addq %rdx, %rcx       # + j
    leaq (%rbx,%rcx,8), %rax
    movsd (%rax), %xmm1   # t_ij
    # C[j*nl + l]
    movq 40(%rsp), %rcx
    imulq %rdx, %rcx      # j*nl
    addq %r11, %rcx       # + l
    leaq (%r13,%rcx,8), %rax
    movsd (%rax), %xmm2   # c_jl
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rdx
    cmpq 24(%rsp), %rdx
    jl .Lj2_loop
.Lstore_D:
    # D[i*nl + l] = beta * D[i*nl + l] + sum
    movq 40(%rsp), %rcx
    imulq %r10, %rcx      # i*nl
    addq %r11, %rcx       # + l
    leaq (%r14,%rcx,8), %rax
    movsd (%rax), %xmm1   # D_il
    mulsd 8(%rsp), %xmm1  # beta * D_il
    addsd %xmm0, %xmm1    # + sum
    movsd %xmm1, (%rax)
    incq %r11
    cmpq 40(%rsp), %r11
    jl .Ll2_loop
.Lnext_i2:
    incq %r10
    cmpq 16(%rsp), %r10
    jl .Li2_loop
.Lsecond_done:

    # epilogue
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
