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

    # Save arguments
    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    movq %r8, %rbx     # tmp
    movq %r9, %rbp     # A

    # Load B, C, D from stack (after pushes)
    movq 56(%rsp), %r8 # B
    movq 64(%rsp), %r9 # C
    movq 72(%rsp), %r10# D

    # alpha in xmm0 -> we keep in xmm2 (caller‑saved)
    movsd %xmm0, %xmm2
    # beta  in xmm1 -> keep in xmm3
    movsd %xmm1, %xmm3

    # ===== Compute tmp = alpha*A*B =====
    xorq %r11, %r11        # i = 0
.L1_iloop:
    # tmp_row = tmp + i*nj
    movq %r11, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %rdi # rdi = tmp_row

    # A_row = A + i*nk
    movq %r11, %rax
    imulq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rsi # rsi = A_row

    # zero tmp_row
    xorpd %xmm0, %xmm0
    xorq %rcx, %rcx        # j = 0
.L1_zero:
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    cmpq %r13, %rcx
    jb .L1_zero

    # k loop
    xorq %rdx, %rdx        # k = 0
.L1_kloop:
    # a = alpha * A_row[k]
    movsd (%rsi,%rdx,8), %xmm1
    mulsd %xmm2, %xmm1     # a

    # B_row = B + k*nj
    movq %rdx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %rcx  # rcx = B_row

    # j loop over tmp_row and B_row
    xorq %rax, %rax        # j = 0
.L1_jloop:
    # tmp_row[j] += a * B_row[j]
    movsd (%rcx,%rax,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd (%rdi,%rax,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%rdi,%rax,8)

    incq %rax
    cmpq %r13, %rax
    jb .L1_jloop

    incq %rdx
    cmpq %r14, %rdx
    jb .L1_kloop

    incq %r11
    cmpq %r12, %r11
    jb .L1_iloop

    # ===== Compute D = tmp*C + beta*D =====
    xorq %r11, %r11        # i = 0
.L2_iloop:
    # D_row = D + i*nl
    movq %r11, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r10,%rax), %rdi # rdi = D_row

    # tmp_row = tmp + i*nj
    movq %r11, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %rsi # rsi = tmp_row

    # D_row[l] *= beta
    xorq %rcx, %rcx        # l = 0
.L2_scale:
    movsd (%rdi,%rcx,8), %xmm0
    mulsd %xmm3, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    cmpq %r15, %rcx
    jb .L2_scale

    # j loop
    xorq %rdx, %rdx        # j = 0
.L2_jloop:
    # t = tmp_row[j]
    movsd (%rsi,%rdx,8), %xmm0

    # C_row = C + j*nl
    movq %rdx, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%r9,%rax), %rcx  # rcx = C_row

    # l loop
    xorq %rax, %rax        # l = 0
.L2_lloop:
    # D_row[l] += t * C_row[l]
    movsd (%rcx,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%rdi,%rax,8), %xmm4
    addsd %xmm1, %xmm4
    movsd %xmm4, (%rdi,%rax,8)

    incq %rax
    cmpq %r15, %rax
    jb .L2_lloop

    incq %rdx
    cmpq %r13, %rdx
    jb .L2_jloop

    incq %r11
    cmpq %r12, %r11
    jb .L2_iloop

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size mm2, .-mm2
