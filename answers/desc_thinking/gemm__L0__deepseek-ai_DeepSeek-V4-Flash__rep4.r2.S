.globl gemm
.text

gemm:
    # System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
    # rcx=C, r8=A, r9=B
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp           # align stack

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    xorl %r10d, %r10d           # i = 0
.Li_loop:
    cmpq %rdi, %r10
    jge  .Li_done

    # C row pointer for this i: C + i*nj
    movq %r10, %r11
    imulq %rsi, %r11            # i * nj
    leaq (%rcx,%r11,8), %r12    # r12 = ptr to C[i][0]

    # Scale C row by beta
    xorl %r13d, %r13d           # j = 0
.Lbeta_j:
    cmpq %rsi, %r13
    jge  .Lbeta_j_done
    # Check if we can do 4 at a time
    movq %rsi, %r14
    subq %r13, %r14             # remaining = nj - j
    cmpq $4, %r14
    jl   .Lbeta_scalar_loop
    # Vector operation for next 4
    vmovupd (%r12,%r13,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%r13,8)
    addq $4, %r13
    jmp  .Lbeta_j
.Lbeta_scalar_loop:
    # At most 3 left
    movsd (%r12,%r13,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r12,%r13,8)
    incq %r13
    cmpq %rsi, %r13
    jl   .Lbeta_scalar_loop
.Lbeta_j_done:

    # Now do the k loop for this i
    xorl %r15d, %r15d           # k = 0
.Lk_loop:
    cmpq %rdx, %r15
    jge  .Lk_done

    # Load A[i][k] and multiply by alpha
    movq %r10, %rax
    imulq %rdx, %rax            # i*nk
    addq %r15, %rax             # + k
    vbroadcastsd (%r8,%rax,8), %ymm2  # load and broadcast A[i][k]
    vmulpd %ymm0, %ymm2, %ymm2  # alpha * A[i][k] broadcast in ymm2

    # B row pointer for this k: B + k*nj
    movq %r15, %rax
    imulq %rsi, %rax
    leaq (%r9,%rax,8), %rbx     # rbx = ptr to B[k][0]

    # Inner j loop with vector and scalar handling
    xorl %r13d, %r13d           # j = 0
.Lj_loop:
    cmpq %rsi, %r13
    jge  .Lj_done
    # Check remaining
    movq %rsi, %r14
    subq %r13, %r14
    cmpq $4, %r14
    jl   .Lj_scalar_loop
    # 4 at a time
    vmovupd (%rbx,%r13,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vmovupd (%r12,%r13,8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%r13,8)
    addq $4, %r13
    jmp  .Lj_loop
.Lj_scalar_loop:
    # At most 3 left, use scalar operations
    # Extract individual element from ymm2 for scalar multiply
    vmovsd %xmm2, %xmm5         # get low double from ymm2
    movsd (%rbx,%r13,8), %xmm3
    mulsd %xmm5, %xmm3
    movsd (%r12,%r13,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r12,%r13,8)
    incq %r13
    cmpq %rsi, %r13
    jl   .Lj_scalar_loop
.Lj_done:

    incq %r15
    jmp  .Lk_loop
.Lk_done:

    incq %r10
    jmp  .Li_loop
.Li_done:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
