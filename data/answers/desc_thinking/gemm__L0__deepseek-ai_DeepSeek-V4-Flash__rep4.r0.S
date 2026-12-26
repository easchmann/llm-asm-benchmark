.globl gemm
.text

gemm:
    # System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
    # rcx=C, r8=A, r9=B
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp           # alignment

    # Compute constants:
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (all lanes)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = beta  (all lanes)

    xorl %r10d, %r10d           # i = 0
.Li_loop:
    cmpq %rdi, %r10
    jge  .Li_done

    # Pointer arithmetic for row i in C:
    movq %r10, %r11
    imulq %rsi, %r11            # i * nj
    leaq (%rcx,%r11,8), %r12    # C_row = C + i*nj*8

    # Scale C row by beta
    xorl %r13d, %r13d           # j = 0
.Lbeta_j:
    cmpq %rsi, %r13
    jge  .Lbeta_done
    vmovupd (%r12,%r13,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%r13,8)
    addq $4, %r13
    jmp .Lbeta_j
.Lbeta_done:
    # handle leftover j (nj % 4) using scalar
    movq %rsi, %r14
    andq $3, %r14
    xorl %r13d, %r13d           # j = 0
.Lbeta_scalar:
    cmpq %r14, %r13
    jge  .Lbeta_scalar_done
    movsd (%r12,%r13,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r12,%r13,8)
    incq %r13
    jmp .Lbeta_scalar
.Lbeta_scalar_done:

    # Now k loop for this i
    xorl %r15d, %r15d           # k = 0
.Lk_loop:
    cmpq %rdx, %r15
    jge  .Lk_done

    # A[i][k] scalar:
    movq %r10, %rax
    imulq %rdx, %rax            # i*nk
    addq %r15, %rax             # + k
    leaq (%r8,%rax,8), %rax     # &A[i][k]
    vbroadcastsd (%rax), %ymm2  # ymm2 = alpha * A[i][k] (we'll multiply by alpha later)

    vmulpd %ymm0, %ymm2, %ymm2  # alpha * A[i][k] broadcast

    # B[k][j] row pointer:
    movq %r15, %rax
    imulq %rsi, %rax            # k*nj
    leaq (%r9,%rax,8), %rbx     # B_row = B + (k*nj)*8

    # j loop (vectorized by 4)
    xorl %r13d, %r13d           # j = 0
.Lj_vec:
    cmpq %rsi, %r13
    jge  .Lj_vec_done
    vmovupd (%rbx,%r13,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3      # alpha*A[i][k] * B[k][j]
    vmovupd (%r12,%r13,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%r13,8)
    addq $4, %r13
    jmp .Lj_vec
.Lj_vec_done:
    # scalar leftover
    movq %rsi, %r14
    andq $3, %r14
    xorl %r13d, %r13d
.Lj_scalar:
    cmpq %r14, %r13
    jge  .Lj_scalar_done
    movsd (%rbx,%r13,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%r12,%r13,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r12,%r13,8)
    incq %r13
    jmp .Lj_scalar
.Lj_scalar_done:

    incq %r15
    jmp .Lk_loop
.Lk_done:

    incq %r10
    jmp .Li_loop
.Li_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
