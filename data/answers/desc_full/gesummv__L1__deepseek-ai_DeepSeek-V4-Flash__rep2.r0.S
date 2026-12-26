    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # Save alpha and beta
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    # Check if n is small (handle scalar for simplicity, but not needed for correctness)
    cmpq    $1, %rdi
    jl      .done

    # Prepare constants (4 doubles per YMM register)
    vbroadcastsd  %xmm14, %ymm13   # alpha broadcast
    vbroadcastsd  %xmm15, %ymm12   # beta broadcast

    xorl    %r10d, %r10d          # row index i = 0
    movq    %rdi, %r11           # n (for comparisons)

.loop_rows:
    # For each row i:
    #   tmp[i] = sum_j A[i][j] * x[j]
    #   y[i]   = sum_j B[i][j] * x[j]
    #   y[i]   = alpha * tmp[i] + beta * y[i]

    movq    %r10, %rax           # i
    imulq   %r11, %rax           # i * n
    leaq    (%rsi,%rax,8), %r12  # &A[i][0]
    leaq    (%rdx,%rax,8), %r13  # &B[i][0]

    vxorpd  %ymm0, %ymm0, %ymm0  # sum_tmp = 0 (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1  # sum_y = 0

    movq    %r11, %rcx           # j counter
    xorl    %r14d, %r14d         # j = 0

    # Main loop over columns, processing 4 at a time
    movq    %rcx, %r15
    shrq    $2, %r15             # floor(n / 4)
    jz      .handle_tail

.loop_j_4:
    # Load A[i][j..j+3]
    vmovupd (%r12,%r14,8), %ymm2
    # Load B[i][j..j+3]
    vmovupd (%r13,%r14,8), %ymm3
    # Load x[j..j+3]
    vmovupd (%r8,%r14,8), %ymm4

    # Multiply and accumulate
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    addq    $4, %r14
    decq    %r15
    jnz     .loop_j_4

    # Reduce 4-wide sums to scalar
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x08, %ymm0, %ymm0, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmovsd  %xmm0, %xmm0, %xmm0   # low 64-bit of ymm0 in xmm0

    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $0x08, %ymm1, %ymm1, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmovsd  %xmm1, %xmm1, %xmm1

    jmp     .store

.handle_tail:
    # No 4-wide blocks, just use scalar reduction
    vzeroupper
    vxorpd  %xmm0, %xmm0, %xmm0  # sum_tmp
    vxorpd  %xmm1, %xmm1, %xmm1  # sum_y

.loop_j_1:
    cmpq    %r14, %rcx
    jle     .store

    vmovsd  (%r12,%r14,8), %xmm2
    vmovsd  (%r13,%r14,8), %xmm3
    vmovsd  (%r8,%r14,8), %xmm4

    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    incq    %r14
    jmp     .loop_j_1

.store:
    # Store tmp[i]
    movq    %rcx, %rax           # n
    movq    %r10, %rdx            # i
    imulq   %rax, %rdx
    movq    %rdx, %r15            # offset = i*n
    movq    %rcx, %rax            # n
    imulq   %r10, %rax            # i*n
    leaq    (%rcx,%r10,8), %r13   # pointer to tmp[i] = tmp + i*8
    movsd   %xmm0, (%rcx,%r10,8)  # tmp[i] = sum_tmp

    # Compute y[i] = alpha * tmp[i] + beta * sum_y
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0

    # Store y[i]
    movsd   %xmm0, (%r9,%r10,8)

    incq    %r10
    cmpq    %r11, %r10
    jl      .loop_rows

.done:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
