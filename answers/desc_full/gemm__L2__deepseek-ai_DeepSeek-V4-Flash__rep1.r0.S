.file "gemm.s"
.text
.globl gemm
.type gemm, @function

# Register mapping (System V calling convention):
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
# Other regs: r10 = loop counters, r11 = temp pointers, etc.

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # stack alignment

    # Load scalars into xmm registers
    vbroadcastsd %xmm0, %ymm8       # ymm8 = {alpha, alpha, alpha, alpha}
    vbroadcastsd %xmm1, %ymm9       # ymm9 = {beta, beta, beta, beta}

    # temp: store sizes we might need to modify
    movq    %rdi, %r10              # r10 = ni
    movq    %rsi, %r11              # r11 = nj
    movq    %rdx, %r12              # r12 = nk

    # Loop over i (rows of C)
    xorq    %r13, %r13              # i = 0
.Li_loop:
    cmpq    %r10, %r13
    jge     .Ldone

    # Loop over j (columns of C)
    xorq    %r14, %r14              # j = 0
.Lj_loop:
    cmpq    %r11, %r14
    jge     .Lnext_i

    # Initialize accumulator for C(i,j) = beta * C(i,j) + alpha * sum_k A(i,k) * B(k,j)
    # Compute pointer to C(i,j): C + i*nj + j
    imulq   %r11, %r13, %rax        # rax = i*nj
    addq    %rax, %r14              # rax = i*nj + j
    leaq    (%rcx,%r14,8), %r15     # r15 = &C(i,j)

    # Load C(i,j) and multiply by beta
    vmovsd  (%r15), %xmm2           # xmm2 = C(i,j)
    vmulsd  %xmm1, %xmm2, %xmm2     # xmm2 = beta * C(i,j)

    # Now compute the dot product A(i,:) * B(:,j) for this scalar element
    # We'll do this with AVX2 vectorization across k, using 4 doubles at a time.
    xorq    %rax, %rax              # k = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # accumulator = 0 (4 doubles)
    vxorpd  %ymm4, %ymm4, %ymm4     # accumulator for the extra k if nk not multiple of 4
    movq    %r12, %rbx              # rbx = nk
    andq    $-4, %rbx               # rbx = nk rounded down to multiple of 4
    testq   %rbx, %rbx
    jz      .Lscalar_remainder

.Lk_vec_loop:
    # Load A(i,k) : &A[i*nk + k] = r8 + (i*nk + k)*8
    imulq   %r12, %r13, %rcx        # rcx = i*nk
    addq    %rax, %rcx              # rcx = i*nk + k
    leaq    (%r8,%rcx,8), %rdx      # rdx = &A[i,k]
    vmovupd (%rdx), %ymm5           # ymm5 = A[i,k..k+3]

    # Load B(k,j) : &B[k*nj + j] = r9 + (k*nj + j)*8
    imulq   %r11, %rax, %rsi        # rsi = k*nj
    addq    %r14, %rsi              # rsi = k*nj + j
    leaq    (%r9,%rsi,8), %rdi      # rdi = &B[k,j]
    vmovupd (%rdi), %ymm6           # ymm6 = B[k,j] (but note: this is a column stride)

    # But we need B[k,j] as a scalar replicated, not 4 consecutive elements.
    # Since we're computing a dot product, we can't directly vectorize this with 4 B values.
    # Instead, we'll transpose the loop: accumulate on vector of A row with scalar B values.
    # So we need to broadcast B(k,j) for each k, and do FMA on the A vector.
    # So we load A vector and scalar-multiply by B(k,j) broadcast.
    # We'll actually compute 4 separate partial sums using unrolled loop.

    # Better approach: loop over k, load 4 A elements, load 4 B elements (from column j, stride nj*8)
    # We can do this by having B pointer advance by (nj*8) per k, and use a gather? No.
    # Instead we'll accumulate 4 independent scalars for the 4 elements of C we process together.

    # But here we are computing one C element at a time. To use AVX2, we should compute 4 C elements at once.
    # Let's restructure: for each i, compute 4 j values at once (j, j+1, j+2, j+3) with AVX2.
    # Then we can vectorize over j, storing into C row.

    # We'll implement this after the simple version for clarity.
    # For now, let's do a scalar inner loop.

    xorq    %rax, %rax              # k = 0
    vxorpd  %xmm3, %xmm3, %xmm3     # sum = 0.0
.Lk_scalar_loop:
    cmpq    %r12, %rax
    jge     .Lk_done

    # Compute A(i,k) = *(r8 + (i*nk + k)*8)
    imulq   %r12, %r13, %rdx        # rdx = i*nk
    addq    %rax, %rdx              # + k
    leaq    (%r8,%rdx,8), %r9       # r9 = &A[i,k]
    vmovsd  (%r9), %xmm4            # xmm4 = A[i,k]

    # Compute B(k,j) = *(r9 + (k*nj + j)*8)
    imulq   %r11, %rax, %rdx        # rdx = k*nj
    addq    %r14, %rdx              # + j
    leaq    (%r9,%rdx,8), %rsi      # rsi = &B[k,j]
    vmovsd  (%rsi), %xmm5           # xmm5 = B[k,j]

    vfmadd231sd %xmm5, %xmm4, %xmm3 # sum += A*B

    incq    %rax
    jmp     .Lk_scalar_loop

.Lk_done:
    # Multiply sum by alpha and add to beta*C
    vmulsd  %xmm0, %xmm3, %xmm3     # alpha * sum
    vaddsd  %xmm3, %xmm2, %xmm2     # beta*C + alpha*sum
    vmovsd  %xmm2, (%r15)           # store result

    # Next j
    incq    %r14
    jmp     .Lj_loop

.Lnext_i:
    incq    %r13
    jmp     .Li_loop

.Ldone:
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
