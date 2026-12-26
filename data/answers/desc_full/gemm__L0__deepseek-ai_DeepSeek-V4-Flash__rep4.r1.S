    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V ABI: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta
    # rcx=C, r8=A, r9=B
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Save alpha and beta
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    # r10 = nj, r11 = nk
    movq %rsi, %r10
    movq %rdx, %r11

    # Loop over i
    xorl %r12d, %r12d          # i = 0
.L_loop_i:
    cmpq %rdi, %r12
    jge .L_end

    # Compute C offset for row i: i*nj
    movq %r12, %rax
    imulq %r10, %rax
    leaq (%rcx,%rax,8), %r13   # r13 = &C[i][0]

    # First: scale row i of C by beta
    xorl %r14d, %r14d          # j = 0
.L_loop_beta:
    cmpq %r10, %r14
    jge .L_beta_done
    vmovsd (%r13,%r14,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%r14,8)
    incq %r14
    jmp .L_loop_beta
.L_beta_done:

    # Now the k loop
    xorl %r15d, %r15d          # k = 0
.L_loop_k:
    cmpq %r11, %r15
    jge .L_k_done

    # Compute A[i][k]
    movq %r12, %rax
    imulq %r11, %rax
    addq %r15, %rax
    leaq (%r8,%rax,8), %rax
    vmovsd (%rax), %xmm1       # xmm1 = A[i][k]

    # Broadcast alpha * A[i][k]
    vbroadcastsd %xmm14, %ymm2   # ymm2 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm3    # ymm3 = A[i][k] (broadcast)
    vmulpd %ymm2, %ymm3, %ymm3   # ymm3 = alpha * A[i][k] (broadcast)

    # Inner j loop, vectorized over 4 doubles
    xorl %ebx, %ebx            # j = 0
.L_loop_j:
    cmpq %r10, %rbx
    jge .L_j_done

    # Check if we can do 4 at a time
    movq %r10, %rax
    subq %rbx, %rax
    cmpq $4, %rax
    jl .L_j_scalar

    # Vector path: 4 doubles
    movq %r15, %rax
    imulq %r10, %rax
    addq %rbx, %rax
    leaq (%r9,%rax,8), %rax    # &B[k][j]
    vmovupd (%rax), %ymm4

    vmulpd %ymm3, %ymm4, %ymm4 # B[k][j..j+3] * alpha*A[i][k]

    vmovupd (%r13,%rbx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rbx,8)

    addq $4, %rbx
    jmp .L_loop_j

.L_j_scalar:
    movq %r15, %rax
    imulq %r10, %rax
    addq %rbx, %rax
    leaq (%r9,%rax,8), %rax    # &B[k][j]
    vmovsd (%rax), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vmovsd (%r13,%rbx,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rbx,8)
    incq %rbx
    jmp .L_loop_j

.L_j_done:
    incq %r15
    jmp .L_loop_k
.L_k_done:

    incq %r12
    jmp .L_loop_i
.L_end:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemm, .-gemm
