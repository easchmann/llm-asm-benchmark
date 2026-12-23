# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# System V AMD64 ABI:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#   r8=tmp, r9=A, 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D  (on entry)
#
# Scalar SSE2 implementation. Floating-point operations follow the
# reference order: (alpha*A)*B accumulated into tmp, then D*=beta,
# then D += tmp*C.

    .text
    .globl mm2
    .type  mm2, @function

mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $80, %rsp

    # Spill integer/pointer arguments to the local frame.
    # Frame: 0=ni 8=nj 16=nk 24=nl 32=tmp 40=A
    # Stack args (after 128 bytes of pushes/frame): B=136, C=144, D=152
    mov %rdi, 0(%rsp)
    mov %rsi, 8(%rsp)
    mov %rdx, 16(%rsp)
    mov %rcx, 24(%rsp)
    mov %r8,  32(%rsp)
    mov %r9,  40(%rsp)

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # ------------------------------------------------------------
    xor %r12, %r12                      # i = 0
.L1_i:
    cmp 0(%rsp), %r12                   # i < ni ?
    jge .L1_i_end

    # r15 = A + i*nk*8   (start of row i of A)
    mov 16(%rsp), %rax
    imul %r12, %rax
    shl $3, %rax
    add 40(%rsp), %rax
    mov %rax, %r15

    # rbp = tmp + i*nj*8 (start of row i of tmp)
    mov 8(%rsp), %rax
    imul %r12, %rax
    shl $3, %rax
    add 32(%rsp), %rax
    mov %rax, %rbp

    xor %r13, %r13                      # j = 0
.L1_j:
    cmp 8(%rsp), %r13                   # j < nj ?
    jge .L1_j_end

    # rbx = B + j*8  (column j of B, walked with stride nj*8)
    mov 136(%rsp), %rbx
    lea (%rbx,%r13,8), %rbx
    # rcx = nj*8 (byte stride between consecutive B[k][j])
    mov 8(%rsp), %rcx
    shl $3, %rcx
    # rdx = pointer into row i of A
    mov %r15, %rdx

    pxor %xmm2, %xmm2                   # acc = 0.0
    xor %r14, %r14                      # k = 0
.L1_k:
    cmp 16(%rsp), %r14                  # k < nk ?
    jge .L1_k_end
    movsd (%rdx), %xmm3                 # A[i][k]
    mulsd %xmm0, %xmm3                  # alpha * A[i][k]
    mulsd (%rbx), %xmm3                 # * B[k][j]
    addsd %xmm3, %xmm2                  # acc += term
    add  $8, %rdx
    add  %rcx, %rbx
    inc  %r14
    jmp  .L1_k
.L1_k_end:
    movsd %xmm2, (%rbp,%r13,8)          # tmp[i*nj + j] = acc
    inc %r13
    jmp .L1_j
.L1_j_end:
    inc %r12
    jmp .L1_i
.L1_i_end:

    # ------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # ------------------------------------------------------------
    xor %r12, %r12                      # i = 0
.L2_i:
    cmp 0(%rsp), %r12                   # i < ni ?
    jge .L2_i_end

    # rbp = tmp + i*nj*8 (row i of tmp)
    mov 8(%rsp), %rax
    imul %r12, %rax
    shl $3, %rax
    add 32(%rsp), %rax
    mov %rax, %rbp

    # r15 = D + i*nl*8 (row i of D)
    mov 24(%rsp), %rax
    imul %r12, %rax
    shl $3, %rax
    add 152(%rsp), %rax
    mov %rax, %r15

    xor %r13, %r13                      # j = 0
.L2_j:
    cmp 24(%rsp), %r13                  # j < nl ?
    jge .L2_j_end

    movsd (%r15,%r13,8), %xmm2          # D[i][j]
    mulsd %xmm1, %xmm2                  # D[i][j] *= beta

    # rbx = C + j*8 (column j of C, stride nl*8)
    mov 144(%rsp), %rbx
    lea (%rbx,%r13,8), %rbx
    mov 24(%rsp), %rcx
    shl $3, %rcx
    # rdx = pointer into row i of tmp
    mov %rbp, %rdx

    xor %r14, %r14                      # k = 0
.L2_k:
    cmp 8(%rsp), %r14                   # k < nj ?
    jge .L2_k_end
    movsd (%rdx), %xmm3                 # tmp[i][k]
    mulsd (%rbx), %xmm3                 # * C[k][j]
    addsd %xmm3, %xmm2                  # D += term
    add  $8, %rdx
    add  %rcx, %rbx
    inc  %r14
    jmp  .L2_k
.L2_k_end:
    movsd %xmm2, (%r15,%r13,8)          # store D[i][j]
    inc %r13
    jmp .L2_j
.L2_j_end:
    inc %r12
    jmp .L2_i
.L2_i_end:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
