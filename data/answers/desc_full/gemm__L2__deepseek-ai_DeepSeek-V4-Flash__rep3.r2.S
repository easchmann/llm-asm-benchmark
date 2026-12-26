    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, 
#           double alpha, double beta, 
#           double *C, const double *A, const double *B)
# Arguments:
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
    subq    $8, %rsp

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm14   # ymm14 = alpha repeated
    vbroadcastsd %xmm1, %ymm15   # ymm15 = beta repeated

    # Loop over i (rows of C)
    xorq    %r12, %r12           # r12 = i
.Li_loop:
    cmpq    %rdi, %r12
    jge     .Lend

    # r13 = i*nk*8 (offset for A row)
    movq    %r12, %r13
    imulq   %rdx, %r13
    shlq    $3, %r13             # *8

    # r14 = i*nj*8 (offset for C row)
    movq    %r12, %r14
    imulq   %rsi, %r14
    shlq    $3, %r14             # *8

    # Loop over j (columns of C)
    xorq    %r15, %r15           # r15 = j
.Lj_loop:
    cmpq    %rsi, %r15
    jge     .Lj_done

    # Load C[i][j] and scale by beta
    leaq    (%rcx,%r14), %rax    # C + i*nj*8
    vmovsd  (%rax,%r15,8), %xmm2 # load C[i][j]
    vmulsd  %xmm1, %xmm2, %xmm2  # beta * C[i][j]

    # Accumulate sum for this (i,j)
    vxorpd  %xmm3, %xmm3, %xmm3  # zero accumulator (scalar)

    # Loop over k (dot product)
    xorq    %rbx, %rbx           # rbx = k
.Lk_loop:
    cmpq    %rdx, %rbx
    jge     .Lk_done

    # Load A[i][k]
    leaq    (%r8,%r13), %r10     # A + i*nk*8
    vmovsd  (%r10,%rbx,8), %xmm4 # load A[i][k]

    # Load B[k][j]
    movq    %rbx, %r11
    imulq   %rsi, %r11           # k*nj
    shlq    $3, %r11             # *8
    leaq    (%r9,%r11), %r11     # B + k*nj*8
    vmovsd  (%r11,%r15,8), %xmm5 # load B[k][j]

    # sum += A[i][k] * B[k][j]
    vmulsd  %xmm4, %xmm5, %xmm6  # A[i][k] * B[k][j]
    vaddsd  %xmm6, %xmm3, %xmm3  # accumulate

    incq    %rbx
    jmp     .Lk_loop
.Lk_done:

    # result = alpha*sum + beta*C
    vmulsd  %xmm0, %xmm3, %xmm3  # alpha * sum
    vaddsd  %xmm2, %xmm3, %xmm3  # + beta*C

    # Store result to C[i][j]
    leaq    (%rcx,%r14), %rax    # C + i*nj*8
    vmovsd  %xmm3, (%rax,%r15,8) # store to C[i][j]

    incq    %r15
    jmp     .Lj_loop
.Lj_done:

    incq    %r12
    jmp     .Li_loop

.Lend:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size gemm, .-gemm
