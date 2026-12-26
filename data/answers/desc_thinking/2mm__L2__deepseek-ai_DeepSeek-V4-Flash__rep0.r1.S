    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Registers:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = tmp
#   r9  = A
#   8(%rbp) = B
#   16(%rbp) = C
#   24(%rbp) = D

mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          # align stack

    # Save arguments to callee-saved registers
    movq  %rdi, %r12        # ni
    movq  %rsi, %r13        # nj
    movq  %rdx, %r14        # nk
    movq  %rcx, %r15        # nl
    movsd %xmm0, %xmm6      # alpha
    movsd %xmm1, %xmm7      # beta

    movq  %r8, %rbx         # tmp
    movq  %r9, %r8          # A
    movq  8(%rbp), %r9      # B
    movq  16(%rbp), %r10    # C
    movq  24(%rbp), %r11    # D

    # 1) tmp = alpha * A * B   (ni x nj)
    xorq %rcx, %rcx         # i for tmp, A rows
.Ltmp_i_loop:
    cmpq %r12, %rcx
    jge  .Ltmp_i_done
    xorq %rsi, %rsi        # j for tmp cols
.Ltmp_j_loop:
    cmpq %r13, %rsi
    jge  .Ltmp_j_done
    # compute dot product: sum over k of A[i][k]*B[k][j]
    xorpd %xmm2, %xmm2     # sum = 0.0
    xorq %rdx, %rdx        # k
.Ltmp_k_loop:
    cmpq %r14, %rdx
    jge  .Ltmp_k_done
    # load A[i][k] and B[k][j]
    movq  %rcx, %rax
    imulq %r14, %rax
    addq  %rdx, %rax
    movsd (%r8,%rax,8), %xmm3
    movq  %rdx, %rax
    imulq %r13, %rax
    addq  %rsi, %rax
    movsd (%r9,%rax,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rdx
    jmp  .Ltmp_k_loop
.Ltmp_k_done:
    # tmp[i][j] = alpha * sum
    mulsd %xmm6, %xmm2
    movq  %rcx, %rax
    imulq %r13, %rax
    addq  %rsi, %rax
    movsd %xmm2, (%rbx,%rax,8)
    incq  %rsi
    jmp  .Ltmp_j_loop
.Ltmp_j_done:
    incq  %rcx
    jmp  .Ltmp_i_loop
.Ltmp_i_done:

    # 2) D = tmp * C + beta*D   (ni x nl)
    xorq %rcx, %rcx         # i for D
.Ld_i_loop:
    cmpq %r12, %rcx
    jge  .Ld_i_done
    xorq %rdx, %rdx         # l for D cols
.Ld_l_loop:
    cmpq %r15, %rdx
    jge  .Ld_l_done
    xorpd %xmm2, %xmm2     # sum = 0.0
    xorq %rsi, %rsi        # j
.Ld_j_loop:
    cmpq %r13, %rsi
    jge  .Ld_j_done
    # load tmp[i][j] and C[j][l]
    movq  %rcx, %rax
    imulq %r13, %rax
    addq  %rsi, %rax
    movsd (%rbx,%rax,8), %xmm3
    movq  %rsi, %rax
    imulq %r15, %rax
    addq  %rdx, %rax
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rsi
    jmp  .Ld_j_loop
.Ld_j_done:
    # D[i][l] = sum + beta * oldD[i][l]
    movq  %rcx, %rax
    imulq %r15, %rax
    addq  %rdx, %rax
    movsd (%r11,%rax,8), %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%rax,8)
    incq  %rdx
    jmp  .Ld_l_loop
.Ld_l_done:
    incq  %rcx
    jmp  .Ld_i_loop
.Ld_i_done:

    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size mm2, .-mm2
