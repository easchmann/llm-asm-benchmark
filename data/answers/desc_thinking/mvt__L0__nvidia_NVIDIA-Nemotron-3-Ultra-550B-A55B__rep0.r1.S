.section .text
.global mvt
.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V AMD64 ABI: 
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Copy arguments to callee-saved registers for persistence across loops
    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r12        # r12 = x1
    movq    %rdx, %r13        # r13 = x2
    movq    %rcx, %r14        # r14 = y_1
    movq    %r8,  %r15        # r15 = y_2
    # r9 = A (keep in r9, caller-saved but no calls)

    # Precompute n_vec = n & -4 (largest multiple of 4 <= n)
    movq    %rbx, %rax
    andq    $-4, %rax
    movq    %rax, %r10        # r10 = n_vec

    ##################################################################
    # First loop: x1 += A * y_1
    #   for i = 0..n-1:
    #       sum = 0
    #       for j = 0..n-1 step 4: vectorized
    #       for j = n_vec..n-1: scalar
    #       x1[i] += sum
    ##################################################################
    xorq    %rdi, %rdi        # i = 0
.L_loop_i:
    cmpq    %rbx, %rdi
    jge     .L_done_first_loop

    # Zero vector accumulator (ymm0) and scalar accumulator (xmm3)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm3, %xmm3, %xmm3

    # rowA = A + i * n * 8
    movq    %rdi, %r8
    imulq   %rbx, %r8         # r8 = i * n
    shlq    $3, %r8           # *8
    addq    %r9, %r8          # r8 = A + i*n*8

    xorq    %rsi, %rsi        # j = 0

    # Vectorized inner loop (step 4)
.L_vec_j1:
    cmpq    %r10, %rsi
    jge     .L_scalar_j1

    vmovupd (%r14,%rsi,8), %ymm1      # load y_1[j..j+3]
    vmovupd (%r8,%rsi,8),  %ymm2      # load A[i*n + j .. +3]
    vmulpd  %ymm2, %ymm1, %ymm1       # multiply
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate

    addq    $4, %rsi
    jmp     .L_vec_j1

    # Scalar remainder loop
.L_scalar_j1:
    cmpq    %rbx, %rsi
    jge     .L_horiz_sum1

    vmovsd  (%r14,%rsi,8), %xmm1      # y_1[j]
    vmovsd  (%r8,%rsi,8),  %xmm2      # A[i*n+j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3       # scalar accumulate

    incq    %rsi
    jmp     .L_scalar_j1

    # Horizontal sum of ymm0 (4 doubles) -> xmm0
.L_horiz_sum1:
    vhaddpd %ymm0, %ymm0, %ymm0       # pairwise add in each 128-bit lane
    vextractf128 $1, %ymm0, %xmm1     # extract high lane
    vaddpd  %xmm1, %xmm0, %xmm0       # add high lane to low lane
    vhaddpd %xmm0, %xmm0, %xmm0       # final horizontal add -> xmm0[0] = sum
    vaddsd  %xmm3, %xmm0, %xmm0       # add scalar remainder

    # x1[i] += sum
    vaddsd  (%r12,%rdi,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rdi,8)

    incq    %rdi
    jmp     .L_loop_i

.L_done_first_loop:

    ##################################################################
    # Second loop: x2 += A^T * y_2
    #   for j = 0..n-1:
    #       y2j = y_2[j]
    #       for i = 0..n-1 step 4: vectorized
    #       for i = n_vec..n-1: scalar
    ##################################################################
    xorq    %rdi, %rdi        # j = 0
.L_loop_j2:
    cmpq    %rbx, %rdi
    jge     .L_done_second_loop

    # Broadcast y_2[j] to ymm1
    vmovsd  (%r15,%rdi,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # rowA = A + j * n * 8 (row j of A)
    movq    %rdi, %r8
    imulq   %rbx, %r8         # r8 = j * n
    shlq    $3, %r8           # *8
    addq    %r9, %r8          # r8 = A + j*n*8

    xorq    %rsi, %rsi        # i = 0

    # Vectorized inner loop (step 4)
.L_vec_i2:
    cmpq    %r10, %rsi
    jge     .L_scalar_i2

    vmovupd (%r13,%rsi,8), %ymm0      # load x2[i..i+3]
    vmovupd (%r8,%rsi,8),  %ymm2      # load A[j*n + i .. +3]
    vmulpd  %ymm1, %ymm2, %ymm2       # multiply by y_2[j]
    vaddpd  %ymm2, %ymm0, %ymm0       # accumulate
    vmovupd %ymm0, (%r13,%rsi,8)      # store back

    addq    $4, %rsi
    jmp     .L_vec_i2

    # Scalar remainder loop
.L_scalar_i2:
    cmpq    %rbx, %rsi
    jge     .L_next_j2

    vmovsd  (%r13,%rsi,8), %xmm0      # x2[i]
    vmovsd  (%r8,%rsi,8),  %xmm2      # A[j*n+i]
    vmulsd  %xmm1, %xmm2, %xmm2       # multiply by y_2[j] (low 64 bits of xmm1)
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rsi,8)

    incq    %rsi
    jmp     .L_scalar_i2

.L_next_j2:
    incq    %rdi
    jmp     .L_loop_j2

.L_done_second_loop:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
