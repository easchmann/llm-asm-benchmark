# mm2: D = alpha * A * B * C + beta * D
# ni x nk (A) * nk x nj (B) -> tmp (ni x nj), scaled by alpha
# tmp (ni x nj) * nj x nl (C) + beta * D -> D (ni x nl)
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Integer/pointer args: ni, nj, nk, nl, tmp, A  -> rdi, rsi, rdx, rcx, r8, r9
# Double args: alpha, beta -> xmm0, xmm1
# Remaining pointer args on stack at entry: B at [rsp+8], C at [rsp+16], D at [rsp+24]

    .text
    .globl mm2
    .type mm2, @function
mm2:
    # Grab stack-passed args before touching rsp
    movq 8(%rsp), %r10      # B
    movq 16(%rsp), %r11     # C
    movq 24(%rsp), %rax     # D

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    subq $96, %rsp

    # Local frame offsets:
    # 0=ni 8=nj 16=nk 24=nl 32=alpha 40=beta 48=tmp 56=A 64=B 72=C 80=D
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movsd %xmm0, 32(%rsp)
    movsd %xmm1, 40(%rsp)
    movq %r8, 48(%rsp)
    movq %r9, 56(%rsp)
    movq %r10, 64(%rsp)
    movq %r11, 72(%rsp)
    movq %rax, 80(%rsp)

    # ---------- Phase 1: tmp = alpha * A * B ----------
    movq $0, %r12            # i
.L1_i:
    movq 0(%rsp), %rax
    cmp %rax, %r12
    jge .L1_i_end

    movq $0, %r13            # j
.L1_j:
    movq 8(%rsp), %rax
    cmp %rax, %r13
    jge .L1_j_end

    xorpd %xmm2, %xmm2       # sum = 0
    movq $0, %r14            # k
.L1_k:
    movq 16(%rsp), %rax
    cmp %rax, %r14
    jge .L1_k_end

    # A[i*nk + k]
    movq 16(%rsp), %rax
    imulq %r12, %rax
    addq %r14, %rax
    movq 56(%rsp), %rbx
    movsd (%rbx,%rax,8), %xmm3

    # B[k*nj + j]
    movq 8(%rsp), %rax
    imulq %r14, %rax
    addq %r13, %rax
    movq 64(%rsp), %rbx
    movsd (%rbx,%rax,8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %r14
    jmp .L1_k
.L1_k_end:

    movsd 32(%rsp), %xmm5
    mulsd %xmm5, %xmm2

    movq 8(%rsp), %rax
    imulq %r12, %rax
    addq %r13, %rax
    movq 48(%rsp), %rbx
    movsd %xmm2, (%rbx,%rax,8)

    incq %r13
    jmp .L1_j
.L1_j_end:

    incq %r12
    jmp .L1_i
.L1_i_end:

    # ---------- Phase 2: D = tmp * C + beta * D ----------
    movq $0, %r12            # i
.L2_i:
    movq 0(%rsp), %rax
    cmp %rax, %r12
    jge .L2_i_end

    # Scale D row i by beta
    movq $0, %r13            # l
.L2_scale_l:
    movq 24(%rsp), %rax
    cmp %rax, %r13
    jge .L2_scale_l_end

    movq 24(%rsp), %rax
    imulq %r12, %rax
    addq %r13, %rax
    movq 80(%rsp), %rbx
    movsd (%rbx,%rax,8), %xmm2
    movsd 40(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    movsd %xmm2, (%rbx,%rax,8)

    incq %r13
    jmp .L2_scale_l
.L2_scale_l_end:

    movq $0, %r14            # j
.L2_j:
    movq 8(%rsp), %rax
    cmp %rax, %r14
    jge .L2_j_end

    # tmp[i*nj + j]
    movq 8(%rsp), %rax
    imulq %r12, %rax
    addq %r14, %rax
    movq 48(%rsp), %rbx
    movsd (%rbx,%rax,8), %xmm4

    movq $0, %r15            # l
.L2_l:
    movq 24(%rsp), %rax
    cmp %rax, %r15
    jge .L2_l_end

    # C[j*nl + l]
    movq 24(%rsp), %rax
    imulq %r14, %rax
    addq %r15, %rax
    movq 72(%rsp), %rbx
    movsd (%rbx,%rax,8), %xmm5
    mulsd %xmm4, %xmm5

    # D[i*nl + l] += tmp*C
    movq 24(%rsp), %rax
    imulq %r12, %rax
    addq %r15, %rax
    movq 80(%rsp), %rbx
    movsd (%rbx,%rax,8), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, (%rbx,%rax,8)

    incq %r15
    jmp .L2_l
.L2_l_end:

    incq %r14
    jmp .L2_j
.L2_j_end:

    incq %r12
    jmp .L2_i
.L2_i_end:

    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size mm2, .-mm2
