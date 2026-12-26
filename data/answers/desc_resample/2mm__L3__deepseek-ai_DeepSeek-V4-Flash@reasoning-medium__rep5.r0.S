    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %r12         # ni
    movq %rsi, %r13         # nj
    movq %rdx, %r14         # nk
    movq %rcx, %r15         # nl
    movsd %xmm0, %xmm2      # alpha
    movsd %xmm1, %xmm3      # beta
    movq %r8, %rbx          # tmp
    # A is already in r9
    movq 16(%rbp), %r8      # B
    movq 24(%rbp), %rsi     # C
    movq 32(%rbp), %rdi     # D

    # ---- tmp = alpha * (A * B) ----
    xorq %rax, %rax         # i = 0
.L_i_loop_1:
    cmpq %r12, %rax         # i < ni?
    jge .L_end_i_1
    xorq %rcx, %rcx         # j = 0
.L_j_loop_1:
    cmpq %r13, %rcx         # j < nj?
    jge .L_end_j_1
    xorpd %xmm4, %xmm4      # sum = 0.0
    xorq %rdx, %rdx         # k = 0
.L_k_loop_1:
    cmpq %r14, %rdx         # k < nk?
    jge .L_end_k_1

    # offset A[i*nk + k]
    movq %rax, %r10
    imulq %r14, %r10
    addq %rdx, %r10
    movsd (%r9,%r10,8), %xmm5   # load A[i][k]

    # offset B[k*nj + j]
    movq %rdx, %r10
    imulq %r13, %r10
    addq %rcx, %r10
    movsd (%r8,%r10,8), %xmm6   # load B[k][j]

    mulsd %xmm6, %xmm5      # A[i][k] * B[k][j]
    addsd %xmm5, %xmm4      # sum += product
    incq %rdx               # k++
    jmp .L_k_loop_1
.L_end_k_1:
    mulsd %xmm2, %xmm4      # sum *= alpha
    # store tmp[i*nj + j]
    movq %rax, %r10
    imulq %r13, %r10
    addq %rcx, %r10
    movsd %xmm4, (%rbx,%r10,8)
    incq %rcx               # j++
    jmp .L_j_loop_1
.L_end_j_1:
    incq %rax               # i++
    jmp .L_i_loop_1
.L_end_i_1:

    # ---- D = beta * D + tmp * C ----
    xorq %rax, %rax         # i = 0
.L_i_loop_2:
    cmpq %r12, %rax         # i < ni?
    jge .L_end_i_2
    xorq %rcx, %rcx         # l = 0
.L_l_loop_2:
    cmpq %r15, %rcx         # l < nl?
    jge .L_end_l_2

    # offset D[i*nl + l]
    movq %rax, %r10
    imulq %r15, %r10
    addq %rcx, %r10
    movsd (%rdi,%r10,8), %xmm4   # load D[i][l]
    mulsd %xmm3, %xmm4           # sum = beta * D[i][l]

    xorq %rdx, %rdx         # j = 0
.L_j_loop_2:
    cmpq %r13, %rdx         # j < nj?
    jge .L_end_j_2

    # offset tmp[i*nj + j]
    movq %rax, %r10
    imulq %r13, %r10
    addq %rdx, %r10
    movsd (%rbx,%r10,8), %xmm5   # load tmp[i][j]

    # offset C[j*nl + l]
    movq %rdx, %r10
    imulq %r15, %r10
    addq %rcx, %r10
    movsd (%rsi,%r10,8), %xmm6   # load C[j][l]

    mulsd %xmm6, %xmm5      # tmp[i][j] * C[j][l]
    addsd %xmm5, %xmm4      # sum += tmp[i][j] * C[j][l]
    incq %rdx               # j++
    jmp .L_j_loop_2
.L_end_j_2:

    # store sum to D[i*nl + l]
    movq %rax, %r10
    imulq %r15, %r10
    addq %rcx, %r10
    movsd %xmm4, (%rdi,%r10,8)
    incq %rcx               # l++
    jmp .L_l_loop_2
.L_end_l_2:
    incq %rax               # i++
    jmp .L_i_loop_2
.L_end_i_2:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
