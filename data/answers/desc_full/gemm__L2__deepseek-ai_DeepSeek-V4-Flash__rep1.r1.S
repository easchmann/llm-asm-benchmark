.file "gemm.s"
.text
.globl gemm
.type gemm, @function

# SYSTEM V AMD64 CALLING CONVENTION:
# rdi = ni, rsi = nj, rdx = nk
# xmm0 = alpha, xmm1 = beta
# rcx = C, r8 = A, r9 = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # stack alignment (push 5 regs + 8 = 48 bytes, already 8-aligned)

    # Broadcast scalars
    vbroadcastsd %xmm0, %ymm8       # ymm8 = {alpha, alpha, alpha, alpha}
    vbroadcastsd %xmm1, %ymm9       # ymm9 = {beta, beta, beta, beta}

    # Preserve sizes
    movq    %rdi, %r10              # r10 = ni
    movq    %rsi, %r11              # r11 = nj
    movq    %rdx, %r12              # r12 = nk

    # Main loop over i (rows of C)
    xorq    %r13, %r13              # i = 0
.Li_loop:
    cmpq    %r10, %r13
    jge     .Ldone

    # Compute A_row_ptr = A + i*nk
    imulq   %r12, %r13, %rax        # rax = i*nk
    leaq    (%r8,%rax,8), %r14      # r14 = &A[i][0]

    # Compute C_row_ptr = C + i*nj
    imulq   %r11, %r13, %rax        # rax = i*nj
    leaq    (%rcx,%rax,8), %r15     # r15 = &C[i][0]

    # Loop over j in steps of 4 (vectorized)
    xorq    %rbx, %rbx              # j = 0
.Lj_loop:
    cmpq    %r11, %rbx
    jge     .Lnext_i

    # Check if we have at least 4 columns left
    movq    %r11, %rax
    subq    %rbx, %rax              # rax = nj - j
    cmpq    $4, %rax
    jl      .Lscalar_tail

    # Initialize accumulator for 4 C elements: beta * C[i][j..j+3]
    vmovupd (%r15,%rbx,8), %ymm4    # ymm4 = C[i][j..j+3]
    vmulpd  %ymm9, %ymm4, %ymm4     # ymm4 = beta * C[i][j..j+3]

    # Dot product loop: sum_k A[i][k] * B[k][j..j+3]
    xorq    %rax, %rax              # k = 0
    vxorpd  %ymm5, %ymm5, %ymm5     # ymm5 = 0 (accumulator for 4 elements)

.Lk_loop_vec:
    cmpq    %r12, %rax
    jge     .Lk_done_vec

    # Load A[i][k] (scalar)
    vmovsd  (%r14,%rax,8), %xmm6    # xmm6 = A[i][k]
    vbroadcastsd %xmm6, %ymm6       # ymm6 = {A[i][k], A[i][k], A[i][k], A[i][k]}

    # Load B[k][j..j+3] = B + (k*nj + j)
    imulq   %r11, %rax, %rdx        # rdx = k*nj
    addq    %rbx, %rdx              # rdx = k*nj + j
    leaq    (%r9,%rdx,8), %rdi      # rdi = &B[k][j]
    vmovupd (%rdi), %ymm7           # ymm7 = B[k][j..j+3]

    # FMA: ymm5 += ymm6 * ymm7
    vfmadd231pd %ymm6, %ymm7, %ymm5

    incq    %rax
    jmp     .Lk_loop_vec

.Lk_done_vec:
    # Multiply dot product by alpha and add to beta*C
    vmulpd  %ymm8, %ymm5, %ymm5     # ymm5 = alpha * sum
    vaddpd  %ymm5, %ymm4, %ymm4     # ymm4 = beta*C + alpha*sum
    vmovupd %ymm4, (%r15,%rbx,8)    # store to C[i][j..j+3]

    addq    $4, %rbx                # j += 4
    jmp     .Lj_loop

.Lscalar_tail:
    # Handle remaining 1-3 columns scalar
    movq    %rbx, %rdx              # j = rbx
.Ls_tail_loop:
    cmpq    %r11, %rdx
    jge     .Lnext_i

    # Scalar computation: C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
    # Load C[i][j]
    vmovsd  (%r15,%rdx,8), %xmm2    # xmm2 = C[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2     # xmm2 = beta * C[i][j]

    # Dot product scalar
    xorq    %rax, %rax              # k = 0
    vxorpd  %xmm3, %xmm3, %xmm3     # sum = 0
.Lk_loop_scalar:
    cmpq    %r12, %rax
    jge     .Lk_done_scalar

    # A[i][k]
    vmovsd  (%r14,%rax,8), %xmm6    # xmm6 = A[i][k]

    # B[k][j] = B + (k*nj + j)
    imulq   %r11, %rax, %rcx        # rcx = k*nj
    addq    %rdx, %rcx              # rcx = k*nj + j
    vmovsd  (%r9,%rcx,8), %xmm7     # xmm7 = B[k][j]

    vfmadd231sd %xmm6, %xmm7, %xmm3 # sum += A[i][k] * B[k][j]

    incq    %rax
    jmp     .Lk_loop_scalar

.Lk_done_scalar:
    vmulsd  %xmm0, %xmm3, %xmm3     # alpha * sum
    vaddsd  %xmm3, %xmm2, %xmm2     # beta*C + alpha*sum
    vmovsd  %xmm2, (%r15,%rdx,8)    # store to C[i][j]

    incq    %rdx
    jmp     .Ls_tail_loop

.Lnext_i:
    incq    %r13
    jmp     .Li_loop

.Ldone:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
.section .note.GNU-stack,"",@progbits
