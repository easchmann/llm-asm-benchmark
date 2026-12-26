    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
# Parameters:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes

    # Move parameters to callee-saved registers
    movq    %rdi, %r12        # r12 = ni
    movq    %rsi, %r13        # r13 = nj
    movq    %rdx, %r14        # r14 = nk
    movq    %rcx, %r15        # r15 = C
    movq    %r8, %rbx         # rbx = A
    movq    %r9, %r10         # r10 = B

    # Broadcast alpha and beta to xmm4 and xmm5 (scalar doubles)
    # Use vmovddup to duplicate the low 64 bits within the register
    vmovddup %xmm0, %xmm4      # xmm4 = {alpha, alpha}
    vmovddup %xmm1, %xmm5      # xmm5 = {beta, beta}

    # Loop over rows of C (i from 0 to ni-1)
    xorl    %edi, %edi        # i = 0
.Lrow_loop:
    cmpq    %r12, %rdi
    jge     .Lend

    # Compute row offset for A: i * nk
    movq    %rdi, %rax
    imulq   %r14, %rax        # rax = i * nk
    leaq    (%rbx,%rax,8), %r11  # A_row = A + i*nk*8

    # Compute row offset for C: i * nj
    movq    %rdi, %rax
    imulq   %r13, %rax        # rax = i * nj
    leaq    (%r15,%rax,8), %rdx  # C_row = C + i*nj*8

    # Loop over columns of C (j from 0 to nj-1)
    xorl    %esi, %esi        # j = 0
.Lcol_loop:
    cmpq    %r13, %rsi
    jge     .Lnext_row

    # Accumulate dot product of A_row and B column
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0 (scalar)
    xorl    %r9d, %r9d        # k = 0

.Lk_loop:
    cmpq    %r14, %r9
    jge     .Lk_done

    # Load A[i][k] (scalar)
    movq    %r9, %rax
    movsd   (%r11,%rax,8), %xmm1    # xmm1 = A[i][k]

    # Load B[k][j] (scalar) - B is row-major, so element [k][j] = B + k*nj + j
    movq    %r9, %rax
    imulq   %r13, %rax        # rax = k * nj
    addq    %rsi, %rax        # rax = k*nj + j
    movsd   (%r10,%rax,8), %xmm2    # xmm2 = B[k][j]

    # Multiply and accumulate
    vmulsd  %xmm2, %xmm1, %xmm3   # xmm3 = A[i][k] * B[k][j]
    vaddsd  %xmm3, %xmm0, %xmm0   # sum += A[i][k] * B[k][j]

    incq    %r9                 # k++
    jmp     .Lk_loop

.Lk_done:
    # Multiply sum by alpha
    vmulsd  %xmm4, %xmm0, %xmm0    # alpha * sum

    # Load C[i][j] (scalar)
    movq    %rsi, %rax
    movsd   (%rdx,%rax,8), %xmm1   # xmm1 = C[i][j]

    # beta * C[i][j]
    vmulsd  %xmm5, %xmm1, %xmm1   # beta * C

    # result = alpha*sum + beta*C
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store back to C[i][j]
    movq    %rsi, %rax
    movsd   %xmm0, (%rdx,%rax,8)

    incq    %rsi                 # j++
    jmp     .Lcol_loop

.Lnext_row:
    incq    %rdi                 # i++
    jmp     .Lrow_loop

.Lend:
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
