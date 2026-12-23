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

    # Keep original sizes
    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %r12          # nk

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm10   # alpha
    vbroadcastsd %xmm1, %ymm11   # beta

    # Outer loops over C rows (i)
    xorq %r13, %r13             # i = 0
.Li_loop:
    cmpq %r10, %r13
    jge .Ldone

    # Compute row offsets: A_row = A + i*nk, C_row = C + i*nj
    movq %r13, %rax
    imulq %r12, %rax            # i*nk
    leaq (%r8,%rax,8), %rbx     # A_row
    movq %r13, %rax
    imulq %r11, %rax            # i*nj
    leaq (%rcx,%rax,8), %rbp    # C_row

    # Inner loop over C columns (j)
    xorq %r14, %r14             # j = 0
.Lj_loop:
    cmpq %r11, %r14
    jge .Lnext_i

    # Handle at most 4 columns at a time (AVX2)
    movq %r11, %rax
    subq %r14, %rax             # remaining columns
    cmpq $4, %rax
    jl .Lscalar_j

    # Vectorized path: process 4 columns
    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %ymm4, %ymm4, %ymm4
    vxorpd %ymm5, %ymm5, %ymm5
    vxorpd %ymm6, %ymm6, %ymm6
    vxorpd %ymm7, %ymm7, %ymm7

    # A_row is in %rbx, B column start = B + j*nk
    movq %r14, %rax
    imulq %r12, %rax            # j*nk
    leaq (%r9,%rax,8), %r15     # B_col = B + j*nk

    # Loop over k
    xorq %rsi, %rsi             # k = 0
.Lk_loop_vec:
    cmpq %r12, %rsi
    jge .Lvec_done

    # Load 4 A values (row i, columns k..k+3) - but we only need scalar A[i][k]
    # For each k, load A[i][k] and B[k][j..j+3]
    movsd (%rbx,%rsi,8), %xmm8   # A[i][k]
    vbroadcastsd %xmm8, %ymm8

    # Load 4 B values: B[k][j..j+3]
    vmovupd (%r15,%rsi,8), %ymm9  # B[k][j..j+3]

    # FMA: sum += A[i][k] * B[k][j..j+3]
    vfmadd231pd %ymm8, %ymm9, %ymm0

    # Load 4 more B values if k+1 < nk (but we can just loop)
    # Process k, k+1, k+2, k+3 at once using 4 ymm accumulators
    # Here we process one k at a time for simplicity, but better to unroll

    incq %rsi
    jmp .Lk_loop_vec

.Lvec_done:
    # Now C_row[j..j+3] = alpha*sum + beta*C_row[j..j+3]
    movq %r14, %rax
    shlq $3, %rax               # j*8 (since we already have j*nk for B, but here need j*8)
    leaq (%rbp,%rax), %r12      # C_ptr = C_row + j*8 (but r12 is nk, careful)

    # Actually compute C offset: j*8
    movq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rdx      # C current

    # Load existing C values
    vmovupd (%rdx), %ymm1       # C[j..j+3]

    # alpha*sum
    vmulpd %ymm10, %ymm0, %ymm0 # alpha*sum

    # beta*C
    vmulpd %ymm11, %ymm1, %ymm1 # beta*C

    vaddpd %ymm0, %ymm1, %ymm0  # result

    vmovupd %ymm0, (%rdx)       # store

    addq $4, %r14
    jmp .Lj_loop

.Lscalar_j:
    # Scalar path for remaining columns (1-3)
    movq %r14, %rax
    imulq %r12, %rax            # j*nk
    leaq (%r9,%rax,8), %r15     # B_col = B + j*nk

    # Compute C pointer
    movq %r14, %rax
    shlq $3, %rax
    leaq (%rbp,%rax), %rdx      # C current

    xorq %rsi, %rsi             # k = 0
    vxorpd %ymm0, %ymm0, %ymm0  # sum = 0
.Lk_loop_scalar:
    cmpq %r12, %rsi
    jge .Lscalar_done

    movsd (%rbx,%rsi,8), %xmm8  # A[i][k]
    movsd (%r15,%rsi,8), %xmm9  # B[k][j]
    vmulsd %xmm8, %xmm9, %xmm7
    vaddsd %xmm7, %xmm0, %xmm0  # sum += A*B

    incq %rsi
    jmp .Lk_loop_scalar

.Lscalar_done:
    movsd (%rdx), %xmm1         # C[j]
    vmulsd %xmm10, %xmm0, %xmm0 # alpha*sum
    vmulsd %xmm11, %xmm1, %xmm1 # beta*C
    vaddsd %xmm0, %xmm1, %xmm0
    movsd %xmm0, (%rdx)

    incq %r14
    jmp .Lj_loop

.Lnext_i:
    incq %r13
    jmp .Li_loop

.Ldone:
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
