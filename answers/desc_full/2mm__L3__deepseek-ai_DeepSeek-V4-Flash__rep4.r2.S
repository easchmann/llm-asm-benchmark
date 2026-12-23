.file "mm2.s"
.text
.globl mm2
.type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8  = tmp, r9  = A
#   stack: 8(%rbp)=B, 16(%rbp)=C, 24(%rbp)=D
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r12   # ni
    movq %rsi, %r13   # nj
    movq %rdx, %r14   # nk
    movq %rcx, %r15   # nl
    movsd %xmm0, %xmm14  # alpha
    movsd %xmm1, %xmm15  # beta

    # Load pointers from stack
    movq 8(%rbp), %rbx   # B
    movq 16(%rbp), %rcx  # C
    movq 24(%rbp), %rdx  # D

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * (A * B)
    # ------------------------------------------------------------
    xorq %r10, %r10        # i = 0
.L1_i:
    cmpq %r12, %r10
    jge .L1_i_end

    xorq %r11, %r11        # j = 0
.L1_j:
    cmpq %r13, %r11
    jge .L1_j_end

    xorpd %xmm0, %xmm0     # sum = 0
    xorq %rax, %rax        # k = 0
.L1_k:
    cmpq %r14, %rax
    jge .L1_k_end

    # &A[i][k]
    movq %r10, %rcx
    imulq %r14, %rcx
    addq %rax, %rcx
    leaq (%r9,%rcx,8), %rsi
    movsd (%rsi), %xmm1

    # &B[k][j]
    movq %rax, %rcx
    imulq %r13, %rcx
    addq %r11, %rcx
    leaq (%rbx,%rcx,8), %rdi
    mulsd (%rdi), %xmm1
    addsd %xmm1, %xmm0

    incq %rax
    jmp .L1_k
.L1_k_end:
    mulsd %xmm14, %xmm0

    # &tmp[i][j]
    movq %r10, %rcx
    imulq %r13, %rcx
    addq %r11, %rcx
    leaq (%r8,%rcx,8), %rdi
    movsd %xmm0, (%rdi)

    incq %r11
    jmp .L1_j
.L1_j_end:
    incq %r10
    jmp .L1_i
.L1_i_end:

    # ------------------------------------------------------------
    # Phase 2: D = beta*D + tmp * C
    # Load C into rbx (we are done with B)
    movq 16(%rbp), %rbx    # C

    xorq %r10, %r10        # i = 0
.L2_i:
    cmpq %r12, %r10
    jge .L2_i_end

    xorq %r9, %r9          # l = 0
.L2_l:
    cmpq %r15, %r9
    jge .L2_l_end

    xorpd %xmm0, %xmm0     # sum = 0
    xorq %rax, %rax        # j = 0
.L2_j:
    cmpq %r13, %rax
    jge .L2_j_end

    # &tmp[i][j]
    movq %r10, %rcx
    imulq %r13, %rcx
    addq %rax, %rcx
    leaq (%r8,%rcx,8), %rsi
    movsd (%rsi), %xmm1

    # &C[j][l]
    movq %rax, %rcx
    imulq %r15, %rcx
    addq %r9, %rcx
    leaq (%rbx,%rcx,8), %rdi
    mulsd (%rdi), %xmm1
    addsd %xmm1, %xmm0

    incq %rax
    jmp .L2_j
.L2_j_end:

    # &D[i][l]
    movq %r10, %rcx
    imulq %r15, %rcx
    addq %r9, %rcx
    leaq (%rdx,%rcx,8), %rdi

    # D[i][l] = beta*D[i][l] + sum
    movsd (%rdi), %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdi)

    incq %r9
    jmp .L2_l
.L2_l_end:
    incq %r10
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
.size mm2, .-mm2
