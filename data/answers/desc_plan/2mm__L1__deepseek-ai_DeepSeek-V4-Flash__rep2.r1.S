.globl mm2

.text

mm2:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # r12 = ni
    movq %rsi, %r13          # r13 = nj
    movq %rdx, %r14          # r14 = nk
    movq %rcx, %r15          # r15 = nl

    # Load B, C, D from stack (after pushing 5 regs + rbp)
    # rbp points to saved rbp, then return address, then B, C, D
    movq 16(%rbp), %r10      # r10 = B
    movq 24(%rbp), %r11      # r11 = C
    movq 32(%rbp), %rbx      # rbx = D

    # Keep alpha in xmm14, beta in xmm15 (using movapd to copy full XMM)
    movapd %xmm0, %xmm14
    movapd %xmm1, %xmm15

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # for i in 0..ni-1:
    #   for j in 0..nj-1:
    #     sum = 0
    #     for k in 0..nk-1:
    #       sum += A[i*nk + k] * B[k*nj + j]
    #     tmp[i*nj + j] = alpha * sum
    # ------------------------------------------------------------

    xorl %edi, %edi          # i = 0
.L_outer_i1:
    cmpq %r12, %rdi
    jge .L_done_tmp

    xorl %esi, %esi          # j = 0
.L_j_loop1:
    cmpq %r13, %rsi
    jge .L_j_done1

    # sum = 0.0
    xorpd %xmm0, %xmm0

    xorl %edx, %edx          # k = 0
.L_k_loop1:
    cmpq %r14, %rdx
    jge .L_end_k1

    # load A[i*nk + k] into xmm1
    movq %rdi, %rax
    imulq %r14, %rax
    addq %rdx, %rax
    movsd (%r9,%rax,8), %xmm1

    # load B[k*nj + j] into xmm2
    movq %rdx, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    movsd (%r10,%rax,8), %xmm2

    # sum += A * B
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L_k_loop1

.L_end_k1:
    # tmp = alpha * sum
    mulsd %xmm14, %xmm0

    # store to tmp[i*nj + j]
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rsi, %rax
    movsd %xmm0, (%r8,%rax,8)

    incq %rsi
    jmp .L_j_loop1

.L_j_done1:
    incq %rdi
    jmp .L_outer_i1

.L_done_tmp:

    # ------------------------------------------------------------
    # Phase 2: D = beta*D + tmp*C
    # for i in 0..ni-1:
    #   for j in 0..nl-1:
    #     sum = 0
    #     for k in 0..nj-1:
    #       sum += tmp[i*nj + k] * C[k*nl + j]
    #     D[i*nl + j] = beta * D[i*nl + j] + sum
    # ------------------------------------------------------------

    xorl %edi, %edi          # i = 0
.L_outer_i2:
    cmpq %r12, %rdi
    jge .L_done_all

    xorl %esi, %esi          # j = 0
.L_j_loop2:
    cmpq %r15, %rsi
    jge .L_j_done2

    # sum = 0.0
    xorpd %xmm0, %xmm0

    xorl %edx, %edx          # k = 0
.L_k_loop2:
    cmpq %r13, %rdx
    jge .L_end_k2

    # load tmp[i*nj + k] into xmm1
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    movsd (%r8,%rax,8), %xmm1

    # load C[k*nl + j] into xmm2
    movq %rdx, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    movsd (%r11,%rax,8), %xmm2

    # sum += tmp * C
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rdx
    jmp .L_k_loop2

.L_end_k2:
    # load D[i*nl + j]
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    movsd (%rbx,%rax,8), %xmm1

    # beta * D
    mulsd %xmm15, %xmm1
    # add sum
    addsd %xmm0, %xmm1
    # store result
    movsd %xmm1, (%rbx,%rax,8)

    incq %rsi
    jmp .L_j_loop2

.L_j_done2:
    incq %rdi
    jmp .L_outer_i2

.L_done_all:

    # Epilogue: restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm2, .-mm2
