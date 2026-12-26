# mm2: tmp = alpha * (A*B);  D = beta*D + tmp*C
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Register use on entry:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
#   r8=tmp  r9=A    stack: B, C, D (7th..9th arguments)
#
# Callee-saved registers are preserved. Only xmm0-xmm3 are used for data.

    .text
    .globl mm2
    .type mm2, @function
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Stack arguments after 6 pushes (48 bytes):
    # B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
    mov 56(%rsp), %r10          # r10 = B
    mov 64(%rsp), %r11          # r11 = C
    mov 72(%rsp), %rbx          # rbx = D

    # ---------------- Phase 0: tmp[0..ni*nj) = 0 ----------------
    mov %rdi, %rax
    imul %rsi, %rax             # rax = ni*nj
    xorpd %xmm3, %xmm3
    xor %r13, %r13
.Lzero:
    cmp %rax, %r13
    jge .Lzero_done
    movsd %xmm3, (%r8,%r13,8)
    inc %r13
    jmp .Lzero
.Lzero_done:

    # ---------------- Phase 1: tmp += A * B ----------------
    # for i, for k: a = A[i][k]; for j: tmp[i][j] += a * B[k][j]
    xor %rax, %rax              # i = 0
.Lp1_i:
    cmp %rdi, %rax
    jge .Lp1_i_done
    mov %rax, %rbp
    imul %rsi, %rbp             # rbp = i*nj
    xor %r12, %r12              # k = 0
.Lp1_k:
    cmp %rdx, %r12
    jge .Lp1_k_done
    mov %rax, %r14
    imul %rdx, %r14             # i*nk
    add %r12, %r14              # i*nk + k
    movsd (%r9,%r14,8), %xmm2   # xmm2 = A[i][k]
    mov %r12, %r15
    imul %rsi, %r15             # r15 = k*nj
    xor %r13, %r13              # j = 0
.Lp1_j:
    cmp %rsi, %r13
    jge .Lp1_j_done
    lea (%r15,%r13,1), %r14     # k*nj + j
    movsd (%r10,%r14,8), %xmm3  # B[k][j]
    mulsd %xmm2, %xmm3          # a * B[k][j]
    lea (%rbp,%r13,1), %r14     # i*nj + j
    addsd (%r8,%r14,8), %xmm3   # + tmp[i][j]
    movsd %xmm3, (%r8,%r14,8)
    inc %r13
    jmp .Lp1_j
.Lp1_j_done:
    inc %r12
    jmp .Lp1_k
.Lp1_k_done:
    inc %rax
    jmp .Lp1_i
.Lp1_i_done:

    # tmp[idx] *= alpha for idx in [0, ni*nj)
    mov %rdi, %rax
    imul %rsi, %rax
    xor %r13, %r13
.Lscale1:
    cmp %rax, %r13
    jge .Lscale1_done
    movsd (%r8,%r13,8), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, (%r8,%r13,8)
    inc %r13
    jmp .Lscale1
.Lscale1_done:

    # ---------------- Phase 2a: D *= beta ----------------
    mov %rdi, %rax
    imul %rcx, %rax             # rax = ni*nl
    xor %r13, %r13
.Lbeta:
    cmp %rax, %r13
    jge .Lbeta_done
    movsd (%rbx,%r13,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rbx,%r13,8)
    inc %r13
    jmp .Lbeta
.Lbeta_done:

    # ---------------- Phase 2b: D += tmp * C ----------------
    # for i, for k: t = tmp[i][k]; for j: D[i][j] += t * C[k][j]
    xor %rax, %rax              # i = 0
.Lp2_i:
    cmp %rdi, %rax
    jge .Lp2_i_done
    mov %rax, %rbp
    imul %rcx, %rbp             # rbp = i*nl
    xor %r12, %r12              # k = 0
.Lp2_k:
    cmp %rsi, %r12
    jge .Lp2_k_done
    mov %rax, %r14
    imul %rsi, %r14             # i*nj
    add %r12, %r14              # i*nj + k
    movsd (%r8,%r14,8), %xmm2   # xmm2 = tmp[i][k]
    mov %r12, %r15
    imul %rcx, %r15             # r15 = k*nl
    xor %r13, %r13              # j = 0
.Lp2_j:
    cmp %rcx, %r13
    jge .Lp2_j_done
    lea (%r15,%r13,1), %r14     # k*nl + j
    movsd (%r11,%r14,8), %xmm3  # C[k][j]
    mulsd %xmm2, %xmm3          # tmp[i][k] * C[k][j]
    lea (%rbp,%r13,1), %r14     # i*nl + j
    addsd (%rbx,%r14,8), %xmm3  # + D[i][j]
    movsd %xmm3, (%rbx,%r14,8)
    inc %r13
    jmp .Lp2_j
.Lp2_j_done:
    inc %r12
    jmp .Lp2_k
.Lp2_k_done:
    inc %rax
    jmp .Lp2_i
.Lp2_i_done:

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
