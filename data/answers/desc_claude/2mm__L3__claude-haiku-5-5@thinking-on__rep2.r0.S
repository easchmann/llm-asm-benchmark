    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# Register use:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#   r8=tmp, r9=A, rbx=B, rbp=C, r12=D
#   r13=i, r14=j/l, r15=k/j, r10=row pointer, rax=index scratch
#   xmm2=accumulator, xmm3/xmm4=temporaries

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack args (after 6 pushes): B at 56, C at 64, D at 72
    movq 56(%rsp), %rbx          # B
    movq 64(%rsp), %rbp          # C
    movq 72(%rsp), %r12          # D

    # ---------------------------------------------------------------
    # Stage 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ---------------------------------------------------------------
    xorq %r13, %r13              # i = 0
s1_i:
    cmpq %rdi, %r13
    jge  s1_done

    movq %r13, %r10
    imulq %rdx, %r10             # i*nk
    leaq (%r9,%r10,8), %r10      # r10 = &A[i][0]

    xorq %r14, %r14              # j = 0
s1_j:
    cmpq %rsi, %r14
    jge  s1_j_done

    xorpd %xmm2, %xmm2           # acc = 0
    xorq %r15, %r15              # k = 0
s1_k:
    cmpq %rdx, %r15
    jge  s1_k_done

    movq %r15, %rax
    imulq %rsi, %rax             # k*nj
    addq %r14, %rax              # k*nj + j
    movsd (%rbx,%rax,8), %xmm3   # B[k][j]
    movsd (%r10,%r15,8), %xmm4   # A[i][k]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq %r15
    jmp  s1_k

s1_k_done:
    mulsd %xmm0, %xmm2           # acc *= alpha
    movq %r13, %rax
    imulq %rsi, %rax             # i*nj
    addq %r14, %rax              # i*nj + j
    movsd %xmm2, (%r8,%rax,8)    # tmp[i][j] = acc
    incq %r14
    jmp  s1_j

s1_j_done:
    incq %r13
    jmp  s1_i

s1_done:

    # ---------------------------------------------------------------
    # Stage 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j] * C[j][l]
    # ---------------------------------------------------------------
    xorq %r13, %r13              # i = 0
s2_i:
    cmpq %rdi, %r13
    jge  s2_done

    movq %r13, %r10
    imulq %rsi, %r10             # i*nj
    leaq (%r8,%r10,8), %r10      # r10 = &tmp[i][0]

    xorq %r14, %r14              # l = 0
s2_l:
    cmpq %rcx, %r14
    jge  s2_l_done

    xorpd %xmm2, %xmm2           # acc = 0
    xorq %r15, %r15              # j = 0
s2_j:
    cmpq %rsi, %r15
    jge  s2_j_done

    movq %r15, %rax
    imulq %rcx, %rax             # j*nl
    addq %r14, %rax              # j*nl + l
    movsd (%rbp,%rax,8), %xmm3   # C[j][l]
    movsd (%r10,%r15,8), %xmm4   # tmp[i][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq %r15
    jmp  s2_j

s2_j_done:
    movq %r13, %rax
    imulq %rcx, %rax             # i*nl
    addq %r14, %rax              # i*nl + l
    movsd (%r12,%rax,8), %xmm3   # D[i][l]
    mulsd %xmm1, %xmm3           # beta * D[i][l]
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r12,%rax,8)
    incq %r14
    jmp  s2_l

s2_l_done:
    incq %r13
    jmp  s2_i

s2_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
