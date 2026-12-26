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

    # Broadcast alpha and beta to ymm4 and ymm5
    vbroadcastsd %xmm0, %ymm4  # ymm4 = {alpha, alpha, alpha, alpha}
    vbroadcastsd %xmm1, %ymm5  # ymm5 = {beta, beta, beta, beta}

    # Loop over rows of C (i from 0 to ni-1)
    xorl    %edi, %edi        # i = 0
.Lrow_loop:
    cmpq    %r12, %rdi
    jge     .Lend

    # Compute row offset: i * nk for A, i * nj for C
    movq    %rdi, %rax
    imulq   %r14, %rax        # rax = i * nk
    leaq    (%rbx,%rax,8), %r11  # A_row = A + i*nk*8

    movq    %rdi, %rax
    imulq   %r13, %rax        # rax = i * nj
    leaq    (%r15,%rax,8), %rdx  # C_row = C + i*nj*8

    # Loop over columns of C (j from 0 to nj-1)
    xorl    %esi, %esi        # j = 0
.Lcol_loop:
    cmpq    %r13, %rsi
    jge     .Lnext_row

    # Compute B column pointer: B + j*8
    movq    %r10, %rcx
    movq    %rsi, %rax
    shlq    $3, %rax          # rax = j*8
    addq    %rax, %rcx        # rcx = B + j*8

    # Accumulate dot product of A_row and B column
    vxorpd  %ymm0, %ymm0, %ymm0  # sum = 0 (4 doubles)
    xorl    %r9d, %r9d        # k = 0

.Lk_loop:
    cmpq    %r14, %r9
    jge     .Lk_done

    # Load 4 doubles from A_row + k
    vmovupd (%r11,%r9,8), %ymm1    # ymm1 = A[i][k..k+3]

    # Load 4 doubles from B column at B[k*nj + j]
    movq    %r9, %rax
    imulq   %r13, %rax        # rax = k * nj
    shlq    $3, %rax          # rax = k*nj*8
    vmovupd (%rcx,%rax), %ymm2    # ymm2 = B[k*nj + j .. k*nj+j+3]

    vmulpd  %ymm2, %ymm1, %ymm3   # ymm3 = A * B
    vaddpd  %ymm3, %ymm0, %ymm0   # sum += ...

    addq    $4, %r9
    jmp     .Lk_loop

.Lk_done:
    # Reduce ymm0 to scalar sum of 4 doubles
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0   # ymm0[0] = sum of 4 elements

    # Extract sum to xmm0
    vmovq   %xmm0, %xmm0           # xmm0[0] = sum

    # Multiply sum by alpha
    vmulsd  %xmm4, %xmm0, %xmm0    # alpha * sum

    # Load C[i][j]
    movq    %rsi, %rax
    shlq    $3, %rax
    addq    %rdx, %rax            # rax = &C[i][j]
    movsd   (%rax), %xmm1         # xmm1 = C[i][j]

    # beta * C[i][j]
    vmulsd  %xmm5, %xmm1, %xmm1   # beta * C

    # result = alpha*sum + beta*C
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store back
    movsd   %xmm0, (%rax)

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
