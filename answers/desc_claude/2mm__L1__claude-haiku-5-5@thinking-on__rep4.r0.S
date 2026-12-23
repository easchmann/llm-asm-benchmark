# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Register assignment on entry (System V AMD64):
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8  = tmp, r9 = A
#   stack: B, C, D (9th..11th integer args)
#
# After pushing 6 callee-saved registers (48 bytes), the stack args are at
#   B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)

    .text
    .globl mm2
    .type  mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 56(%rsp), %r10          # r10 = B
    movq 64(%rsp), %r11          # r11 = C
    movq 72(%rsp), %rbx          # rbx = D

    # ------------------------------------------------------------
    # Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    #   tmp is ni x nj, A is ni x nk, B is nk x nj
    # ------------------------------------------------------------
    xorl %r12d, %r12d            # i = 0
.Li1:
    cmpq %rdi, %r12
    jge  .Lp1_end
    movq %r12, %r15
    imulq %rdx, %r15             # r15 = i*nk (row offset into A)
    xorl %r13d, %r13d            # j = 0
.Lj1:
    cmpq %rsi, %r13
    jge  .Lj1_end
    xorpd %xmm2, %xmm2           # acc = 0
    xorl %r14d, %r14d            # k = 0
    movq %r13, %rbp              # rbp = index of B[k][j] = k*nj + j
.Lk1:
    cmpq %rdx, %r14
    jge  .Lk1_end
    leaq (%r15,%r14), %rax       # rax = i*nk + k
    movsd (%r9,%rax,8), %xmm3    # A[i][k]
    mulsd (%r10,%rbp,8), %xmm3   # * B[k][j]
    addsd %xmm3, %xmm2
    addq %rsi, %rbp              # next row of B: += nj
    incq %r14
    jmp  .Lk1
.Lk1_end:
    mulsd %xmm0, %xmm2           # acc *= alpha
    movq %r12, %rax
    imulq %rsi, %rax
    addq %r13, %rax              # rax = i*nj + j
    movsd %xmm2, (%r8,%rax,8)    # tmp[i][j] = acc
    incq %r13
    jmp  .Lj1
.Lj1_end:
    incq %r12
    jmp  .Li1
.Lp1_end:

    # ------------------------------------------------------------
    # Phase 2: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    #   D is ni x nl, tmp is ni x nj, C is nj x nl
    # ------------------------------------------------------------
    xorl %r12d, %r12d            # i = 0
.Li2:
    cmpq %rdi, %r12
    jge  .Lp2_end
    movq %r12, %r15
    imulq %rsi, %r15             # r15 = i*nj (row offset into tmp)
    xorl %r13d, %r13d            # j = 0
.Lj2:
    cmpq %rcx, %r13
    jge  .Lj2_end
    xorpd %xmm2, %xmm2           # acc = 0
    xorl %r14d, %r14d            # k = 0
    movq %r13, %rbp              # rbp = index of C[k][j] = k*nl + j
.Lk2:
    cmpq %rsi, %r14
    jge  .Lk2_end
    leaq (%r15,%r14), %rax       # rax = i*nj + k
    movsd (%r8,%rax,8), %xmm3    # tmp[i][k]
    mulsd (%r11,%rbp,8), %xmm3   # * C[k][j]
    addsd %xmm3, %xmm2
    addq %rcx, %rbp              # next row of C: += nl
    incq %r14
    jmp  .Lk2
.Lk2_end:
    movq %r12, %rax
    imulq %rcx, %rax
    addq %r13, %rax              # rax = i*nl + j
    movsd (%rbx,%rax,8), %xmm3   # D[i][j]
    mulsd %xmm1, %xmm3           # beta * D[i][j]
    addsd %xmm2, %xmm3           # + sum
    movsd %xmm3, (%rbx,%rax,8)
    incq %r13
    jmp  .Lj2
.Lj2_end:
    incq %r12
    jmp  .Li2
.Lp2_end:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
