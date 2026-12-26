# mm2.s — x86-64 AT&T syntax
.globl mm2
.text

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp

    # Save arguments
    movq  %rdi, -8(%rbp)    # ni
    movq  %rsi, -16(%rbp)   # nj
    movq  %rdx, -24(%rbp)   # nk
    movq  %rcx, -32(%rbp)   # nl
    movsd %xmm0, -40(%rbp)  # alpha
    movsd %xmm1, -48(%rbp)  # beta
    
    # Set registers for pointers
    movq  %r8, %r12         # tmp
    movq  %r9, %r13         # A
    movq  16(%rbp), %r14    # B
    movq  24(%rbp), %r15    # C
    movq  32(%rbp), %rbx    # D

    # --- First loop: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j] ---
    movq  -8(%rbp), %r10    # i = 0
    xorq  %r10, %r10
.L1_outer:
    cmpq  -8(%rbp), %r10
    jge   .L1_done
    xorq  %r11, %r11        # j = 0
.L1_inner:
    cmpq  -16(%rbp), %r11
    jge   .L1_next_i
    # compute dot product
    xorq  %rax, %rax        # k = 0
    xorpd %xmm2, %xmm2      # sum = 0.0
.L1_kloop:
    cmpq  -24(%rbp), %rax
    jge   .L1_kdone
    # A[i][k] * B[k][j]
    movq  %r10, %rdi
    imulq -24(%rbp), %rdi
    addq  %rax, %rdi
    movsd (%r13,%rdi,8), %xmm3
    movq  %rax, %rsi
    imulq -16(%rbp), %rsi
    addq  %r11, %rsi
    movsd (%r14,%rsi,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rax
    jmp   .L1_kloop
.L1_kdone:
    mulsd -40(%rbp), %xmm2
    movq  %r10, %rax
    imulq -16(%rbp), %rax
    addq  %r11, %rax
    movsd %xmm2, (%r12,%rax,8)
    incq  %r11
    jmp   .L1_inner
.L1_next_i:
    incq  %r10
    jmp   .L1_outer
.L1_done:

    # --- Second loop: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j] ---
    xorq  %r10, %r10        # i = 0
.L2_outer:
    cmpq  -8(%rbp), %r10
    jge   .L2_done
    xorq  %r11, %r11        # j = 0
.L2_inner:
    cmpq  -32(%rbp), %r11
    jge   .L2_next_i
    # compute sum over k
    xorq  %rax, %rax        # k = 0
    xorpd %xmm2, %xmm2
.L2_kloop:
    cmpq  -16(%rbp), %rax
    jge   .L2_kdone
    # tmp[i][k] * C[k][j]
    movq  %r10, %rdi
    imulq -16(%rbp), %rdi
    addq  %rax, %rdi
    movsd (%r12,%rdi,8), %xmm3
    movq  %rax, %rsi
    imulq -32(%rbp), %rsi
    addq  %r11, %rsi
    movsd (%r15,%rsi,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rax
    jmp   .L2_kloop
.L2_kdone:
    movsd -48(%rbp), %xmm3
    movq  %r10, %rax
    imulq -32(%rbp), %rax
    addq  %r11, %rax
    movsd (%rbx,%rax,8), %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    movsd %xmm2, (%rbx,%rax,8)
    incq  %r11
    jmp   .L2_inner
.L2_next_i:
    incq  %r10
    jmp   .L2_outer
.L2_done:

    # epilogue
    addq  $32, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mm2, .-mm2
