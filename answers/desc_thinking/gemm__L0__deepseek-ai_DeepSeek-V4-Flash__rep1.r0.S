    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V calling convention:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # Store dimensions
    movq %rdi, %r10        # r10 = ni
    movq %rsi, %r11        # r11 = nj
    movq %rdx, %r12        # r12 = nk
    movq %rcx, %r13        # r13 = C
    movq %r8, %r14         # r14 = A
    movq %r9, %r15         # r15 = B

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [beta, beta, beta, beta]

    # Loop over i (ni)
    xorq %rbx, %rbx             # i = 0
.Li_loop:
    cmpq %r10, %rbx
    jge .Lend

    # Compute row offset for C: i * nj
    movq %rbx, %rax
    imulq %r11, %rax            # rax = i * nj
    leaq (%r13,%rax,8), %rcx    # rcx = C + i*nj (base for this row)

    # Step 1: Multiply C row by beta
    movq %r11, %rdx             # j vector counter
    xorq %rsi, %rsi             # j = 0
.Lbeta_loop:
    cmpq %rdx, %rsi
    jge .Lbeta_done
    
    # Process 4 doubles at a time
    movq %rdx, %rax
    subq %rsi, %rax
    cmpq $4, %rax
    jl .Lbeta_scalar
    
    vmovupd (%rcx,%rsi,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%rsi,8)
    addq $4, %rsi
    jmp .Lbeta_loop

.Lbeta_scalar:
    cmpq %rdx, %rsi
    jge .Lbeta_done
    movsd (%rcx,%rsi,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%rcx,%rsi,8)
    incq %rsi
    jmp .Lbeta_scalar

.Lbeta_done:

    # Step 2: Compute alpha * A[i][k] * B[k][j] and accumulate
    xorq %r12, %rbp             # k = 0 (use rbp as k counter)
.Lk_loop:
    cmpq %r12, %rbp
    jge .Li_next

    # Compute A[i][k] index: i * nk + k
    movq %rbx, %rax
    imulq %r12, %rax            # rax = i * nk
    addq %rbp, %rax            # rax = i*nk + k
    movsd (%r14,%rax,8), %xmm2  # xmm2 = A[i][k]
    vbroadcastsd %xmm2, %ymm2   # ymm2 = [A[i][k], A[i][k], A[i][k], A[i][k]]
    vmulpd %ymm0, %ymm2, %ymm2  # ymm2 = alpha * A[i][k] (broadcast to all)

    # Compute B row offset: k * nj
    movq %rbp, %rax
    imulq %r11, %rax            # rax = k * nj
    leaq (%r15,%rax,8), %r8     # r8 = B + k*nj

    # Loop over j with vectorization
    xorq %rsi, %rsi             # j = 0
.Lj_loop:
    cmpq %r11, %rsi
    jge .Lk_next

    # Process 4 doubles at a time
    movq %r11, %rax
    subq %rsi, %rax
    cmpq $4, %rax
    jl .Lj_scalar

    vmovupd (%r8,%rsi,8), %ymm3     # B[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3      # alpha * A[i][k] * B[k][j..j+3]
    vmovupd (%rcx,%rsi,8), %ymm4    # C[i][j..j+3]
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rsi,8)
    addq $4, %rsi
    jmp .Lj_loop

.Lj_scalar:
    # Handle remaining elements
    cmpq %r11, %rsi
    jge .Lk_next
    movsd (%r8,%rsi,8), %xmm3
    mulsd %xmm2, %xmm3
    movsd (%rcx,%rsi,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rcx,%rsi,8)
    incq %rsi
    jmp .Lj_scalar

.Lk_next:
    incq %rbp
    jmp .Lk_loop

.Li_next:
    incq %rbx
    jmp .Li_loop

.Lend:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    vzeroupper
    ret
    .size gemm, .-gemm
