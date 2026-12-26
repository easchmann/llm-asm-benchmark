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

    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %r12          # nk

    vbroadcastsd %xmm0, %ymm10   # alpha broadcast to all lanes
    vbroadcastsd %xmm1, %ymm11   # beta broadcast to all lanes

    xorq %r13, %r13             # i = 0
.Li_loop:
    cmpq %r10, %r13
    jge .Ldone

    # Compute A_row = A + i*nk
    movq %r13, %rax
    imulq %r12, %rax
    leaq (%r8,%rax,8), %rbx     # A_row

    # Compute C_row = C + i*nj
    movq %r13, %rax
    imulq %r11, %rax
    leaq (%rcx,%rax,8), %rbp    # C_row

    xorq %r14, %r14             # j = 0
.Lj_loop:
    cmpq %r11, %r14
    jge .Lnext_i

    # Check if we can process 4 columns at once
    movq %r11, %rax
    subq %r14, %rax
    cmpq $4, %rax
    jl .Lscalar_j

    # ---- Vector path: process 4 columns at once ----
    # Zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0  # sum0
    vxorpd %ymm1, %ymm1, %ymm1  # sum1
    vxorpd %ymm2, %ymm2, %ymm2  # sum2
    vxorpd %ymm3, %ymm3, %ymm3  # sum3

    # For each k, compute A[i][k] * B[k][j..j+3]
    xorq %r15, %r15             # k = 0
.Lk_loop_vec:
    cmpq %r12, %r15
    jge .Lvec_done

    # Load A[i][k]
    movsd (%rbx,%r15,8), %xmm8
    vbroadcastsd %xmm8, %ymm8

    # Load B[k][j..j+3] - need to compute address
    # B is nk x nj, element (k, j) is at B + k*nj + j
    movq %r15, %rax
    imulq %r11, %rax           # k*nj
    addq %r14, %rax            # + j
    leaq (%r9,%rax,8), %rdx    # address of B[k][j]
    vmovupd (%rdx), %ymm9      # B[k][j..j+3]

    vfmadd231pd %ymm8, %ymm9, %ymm0

    incq %r15
    jmp .Lk_loop_vec

.Lvec_done:
    # Compute C pointer
    movq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rdx

    vmovupd (%rdx), %ymm1       # C[j..j+3]

    vmulpd %ymm10, %ymm0, %ymm0 # alpha * sum
    vmulpd %ymm11, %ymm1, %ymm1 # beta * C
    vaddpd %ymm0, %ymm1, %ymm0

    vmovupd %ymm0, (%rdx)

    addq $4, %r14
    jmp .Lj_loop

.Lscalar_j:
    # ---- Scalar path for remaining columns ----
    # Zero sum
    vxorpd %xmm0, %xmm0, %xmm0  # sum in xmm0

    xorq %r15, %r15             # k = 0
.Lk_loop_scalar:
    cmpq %r12, %r15
    jge .Lscalar_done

    # Load A[i][k]
    movsd (%rbx,%r15,8), %xmm8  # A[i][k]

    # Compute address of B[k][j]
    movq %r15, %rax
    imulq %r11, %rax           # k*nj
    addq %r14, %rax            # + j
    leaq (%r9,%rax,8), %rdx    # address of B[k][j]
    movsd (%rdx), %xmm9        # B[k][j]

    vmulsd %xmm8, %xmm9, %xmm7
    vaddsd %xmm7, %xmm0, %xmm0

    incq %r15
    jmp .Lk_loop_scalar

.Lscalar_done:
    # C address
    movq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rdx

    movsd (%rdx), %xmm1         # C[j]
    # Use scalar versions of alpha and beta
    vmovsd %xmm0, %xmm10, %xmm0 # clobber, will fix below
    # Actually, need to extract from ymm10/ymm11
    vmovddup %xmm10, %xmm2     # alpha in xmm2
    vmovddup %xmm11, %xmm3     # beta in xmm3
    vmulsd %xmm2, %xmm0, %xmm0 # alpha * sum
    vmulsd %xmm3, %xmm1, %xmm1 # beta * C
    vaddsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, (%rdx)

    incq %r14
    jmp .Lj_loop

.Lnext_i:
    incq %r13
    jmp .Li_loop

.Ldone:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size gemm, .-gemm
