# mm2.s — x86-64 AT&T syntax
.globl mm2
.text

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
# Registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl,
#            xmm0=alpha, xmm1=beta, r8=tmp, r9=A,
#            stack: B, C, D (at rbp+16, rbp+24, rbp+32)
mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          # alignment

    # Save arguments in callee-saved regs
    movq  %rdi, %r12        # ni
    movq  %rsi, %r13        # nj
    movq  %rdx, %r14        # nk
    movq  %rcx, %r15        # nl
    movsd %xmm0, -8(%rbp)   # save alpha
    movsd %xmm1, -16(%rbp)  # save beta
    movq  16(%rbp), %rbx    # B
    movq  24(%rbp), %rcx    # C
    movq  32(%rbp), %rdx    # D
    # r8 = tmp, r9 = A already set

    # --- First loop: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ---
    xorq  %r10, %r10        # i = 0
.L1_outer:
    cmpq  %r12, %r10
    jge   .L1_done
    xorq  %r11, %r11        # j = 0
.L1_inner:
    cmpq  %r13, %r11
    jge   .L1_next_i
    # compute dot product for (i,j)
    xorq  %rax, %rax        # k = 0
    xorpd %xmm2, %xmm2      # sum = 0.0
.L1_kloop:
    cmpq  %r14, %rax
    jge   .L1_kdone
    # A[i][k] * B[k][j]
    movq  %r10, %rdi
    imulq %r14, %rdi
    addq  %rax, %rdi        # index in A = i*nk + k
    movq  (%r9,%rdi,8), %xmm3
    movq  %rax, %rsi
    imulq %r13, %rsi
    addq  %r11, %rsi        # index in B = k*nj + j
    movq  (%rbx,%rsi,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rax
    jmp   .L1_kloop
.L1_kdone:
    # tmp[i][j] = alpha * sum
    mulsd -8(%rbp), %xmm2
    movq  %r10, %rax
    imulq %r13, %rax
    addq  %r11, %rax
    movsd %xmm2, (%r8,%rax,8)
    incq  %r11
    jmp   .L1_inner
.L1_next_i:
    incq  %r10
    jmp   .L1_outer
.L1_done:

    # --- Second loop: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ---
    xorq  %r10, %r10        # i = 0
.L2_outer:
    cmpq  %r12, %r10
    jge   .L2_done
    xorq  %r11, %r11        # j = 0
.L2_inner:
    cmpq  %r15, %r11
    jge   .L2_next_i
    # compute sum over k
    xorq  %rax, %rax        # k = 0
    xorpd %xmm2, %xmm2
.L2_kloop:
    cmpq  %r13, %rax
    jge   .L2_kdone
    # tmp[i][k] * C[k][j]
    movq  %r10, %rdi
    imulq %r13, %rdi
    addq  %rax, %rdi        # tmp index = i*nj + k
    movq  (%r8,%rdi,8), %xmm3
    movq  %rax, %rsi
    imulq %r15, %rsi
    addq  %r11, %rsi        # C index = k*nl + j
    movq  (%rcx,%rsi,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rax
    jmp   .L2_kloop
.L2_kdone:
    # load beta, D[i][j]
    movsd -16(%rbp), %xmm3
    movq  %r10, %rax
    imulq %r15, %rax
    addq  %r11, %rax        # D index = i*nl + j
    movsd (%rdx,%rax,8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, (%rdx,%rax,8)
    incq  %r11
    jmp   .L2_inner
.L2_next_i:
    incq  %r10
    jmp   .L2_outer
.L2_done:

    # epilogue
    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm2, .-mm2
