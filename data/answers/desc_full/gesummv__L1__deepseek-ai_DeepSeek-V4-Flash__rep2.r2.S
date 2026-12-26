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
    push    %r15

    # Save alpha and beta
    movsd   %xmm0, %xmm14
    movsd   %xmm1, %xmm15

    xorl    %r10d, %r10d          # row index i = 0
    movq    %rdi, %r11            # n

.loop_rows:
    # For each row i:
    #   tmp[i] = sum_j A[i][j] * x[j]
    #   y[i]   = sum_j B[i][j] * x[j]
    #   y[i]   = alpha * tmp[i] + beta * y[i]

    movq    %r10, %rax
    imulq   %r11, %rax           # i * n
    leaq    (%rsi,%rax,8), %r12  # &A[i][0]
    leaq    (%rdx,%rax,8), %r13  # &B[i][0]

    vxorpd  %ymm0, %ymm0, %ymm0  # sum_tmp = 0 (vector)
    vxorpd  %ymm1, %ymm1, %ymm1  # sum_y = 0 (vector)

    xorl    %ebx, %ebx           # j = 0
    movq    %r11, %r15
    andq    $-4, %r15            # floor(n/4)*4

    # Process 4 elements at a time
    cmpq    $4, %r11
    jl      .handle_tail

.loop_j_4:
    cmpq    %r15, %rbx
    jge     .reduce_vector

    vmovupd (%r12,%rbx,8), %ymm2  # A[i][j..j+3]
    vmovupd (%r13,%rbx,8), %ymm3  # B[i][j..j+3]
    vmovupd (%r8,%rbx,8), %ymm4   # x[j..j+3]

    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    addq    $4, %rbx
    jmp     .loop_j_4

.reduce_vector:
    # Reduce sum_tmp (ymm0)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # Reduce sum_y (ymm1)
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Store reduced xmm0 as tmp sum, xmm1 as y sum
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)

    # Handle remaining elements (n % 4)
    movq    %r11, %r15
    andq    $3, %r15             # remainder
    jz      .store_result

.handle_tail:
    vzeroupper
    
.loop_j_1:
    vmovsd  (%r12,%rbx,8), %xmm2
    vmovsd  (%r13,%rbx,8), %xmm3
    vmovsd  (%r8,%rbx,8), %xmm4

    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    incq    %rbx
    cmpq    %r11, %rbx
    jl      .loop_j_1

.store_result:
    # Load reduced sums
    movsd   -8(%rsp), %xmm0      # tmp sum
    movsd   -16(%rsp), %xmm1     # y sum

    # Store tmp[i]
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
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
