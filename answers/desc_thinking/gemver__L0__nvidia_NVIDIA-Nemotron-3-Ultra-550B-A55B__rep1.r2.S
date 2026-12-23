.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp          # allocate space for alpha, beta

    # Save alpha and beta
    vmovsd  %xmm0, 0(%rsp)     # alpha
    vmovsd  %xmm1, 8(%rsp)     # beta

    # Load stack arguments (w, x, y, z) - offsets from current rsp:
    # 0-15: alpha,beta; 16-63: saved regs; 64: ret addr; 72: w; 80: x; 88: y; 96: z
    movq    72(%rsp), %r10      # w
    movq    80(%rsp), %r11      # x
    movq    88(%rsp), %r12      # y
    movq    96(%rsp), %r13      # z

    # Save n and compute row stride
    movq    %rdi, %r14          # n
    movq    %rdi, %r15
    shlq    $3, %r15            # row_stride = n * 8

    # Registers now:
    # %r14 = n, %r15 = row_stride
    # %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    # %r10 = w, %r11 = x, %r12 = y, %r13 = z
    # alpha at 0(%rsp), beta at 8(%rsp)

    # ---------------------------------------------------------
    # Loop 1: A += u1*v1^T + u2*v2^T
    # ---------------------------------------------------------
    movq    %rsi, %rbx          # current row pointer = A
    xorq    %rbp, %rbp          # i = 0
    movq    %r14, %rax
    andq    $-4, %rax           # %rax = vector_limit (n & -4)

.L_loop_i1:
    # Broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%rbp,8), %xmm2
    vmovsd  (%r8,%rbp,8), %xmm3
    vbroadcastsd %xmm2, %ymm2   # ymm2 = u1[i]
    vbroadcastsd %xmm3, %ymm3   # ymm3 = u2[i]

    xorq    %rdi, %rdi          # j = 0
.L_loop_j1_vec:
    cmpq    %rax, %rdi
    jge     .L_loop_j1_scalar

    vmovupd (%rcx,%rdi,8), %ymm4    # v1[j:j+4]
    vmovupd (%r9,%rdi,8), %ymm5     # v2[j:j+4]
    vmovupd (%rbx,%rdi,8), %ymm6    # A[i][j:j+4]

    vmulpd  %ymm2, %ymm4, %ymm4     # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5     # u2[i]*v2
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rbx,%rdi,8)    # store back

    addq    $4, %rdi
    jmp     .L_loop_j1_vec

.L_loop_j1_scalar:
    cmpq    %r14, %rdi
    jge     .L_end_j1

    movsd   (%rcx,%rdi,8), %xmm4
    movsd   (%r9,%rdi,8), %xmm5
    movsd   (%rbx,%rdi,8), %xmm6
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rbx,%rdi,8)
    incq    %rdi
    jmp     .L_loop_j1_scalar

.L_end_j1:
    addq    %r15, %rbx          # next row
    incq    %rbp
    cmpq    %r14, %rbp
    jl      .L_loop_i1

    # ---------------------------------------------------------
    # Loop 2: x += beta * A^T * y
    # ---------------------------------------------------------
    vmovsd  8(%rsp), %xmm0      # beta
    vbroadcastsd %xmm0, %ymm0   # ymm0 = beta (broadcast)
    movq    %rsi, %rbx          # current row pointer = A
    xorq    %rbp, %rbp          # j = 0
    movq    %r14, %rax
    andq    $-4, %rax           # vector_limit

.L_loop_j2:
    # Load y[j] and broadcast
    vmovsd  (%r12,%rbp,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = y[j]

    xorq    %rdi, %rdi          # i = 0
.L_loop_i2_vec:
    cmpq    %rax, %rdi
    jge     .L_loop_i2_scalar

    vmovupd (%rbx,%rdi,8), %ymm2    # A[j][i:i+4]
    vmovupd (%r11,%rdi,8), %ymm3    # x[i:i+4]

    vmulpd  %ymm1, %ymm2, %ymm2     # A * y[j]
    vmulpd  %ymm0, %ymm2, %ymm2     # * beta
    vaddpd  %ymm2, %ymm3, %ymm3     # x += ...
    vmovupd %ymm3, (%r11,%rdi,8)    # store x

    addq    $4, %rdi
    jmp     .L_loop_i2_vec

.L_loop_i2_scalar:
    cmpq    %r14, %rdi
    jge     .L_end_i2

    movsd   (%rbx,%rdi,8), %xmm2
    movsd   (%r11,%rdi,8), %xmm3
    mulsd   %xmm1, %xmm2            # A * y[j]
    mulsd   %xmm0, %xmm2            # * beta
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11,%rdi,8)
    incq    %rdi
    jmp     .L_loop_i2_scalar

.L_end_i2:
    addq    %r15, %rbx          # next row
    incq    %rbp
    cmpq    %r14, %rbp
    jl      .L_loop_j2

    # ---------------------------------------------------------
    # Loop 3: x += z
    # ---------------------------------------------------------
    movq    %r14, %rax
    andq    $-4, %rax           # vector_limit
    xorq    %rdi, %rdi          # i = 0
.L_loop_i3_vec:
    cmpq    %rax, %rdi
    jge     .L_loop_i3_scalar

    vmovupd (%r11,%rdi,8), %ymm0    # x
    vmovupd (%r13,%rdi,8), %ymm1    # z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rdi,8)
    addq    $4, %rdi
    jmp     .L_loop_i3_vec

.L_loop_i3_scalar:
    cmpq    %r14, %rdi
    jge     .L_end_i3

    movsd   (%r11,%rdi,8), %xmm0
    addsd   (%r13,%rdi,8), %xmm0
    movsd   %xmm0, (%r11,%rdi,8)
    incq    %rdi
    jmp     .L_loop_i3_scalar

.L_end_i3:

    # ---------------------------------------------------------
    # Loop 4: w += alpha * A * x
    # ---------------------------------------------------------
    vmovsd  0(%rsp), %xmm0      # alpha
    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha (broadcast)

    # Reload w (from stack)
    movq    72(%rsp), %r10
    movq    %rsi, %rbx          # current row pointer = A
    xorq    %rbp, %rbp          # i = 0
    movq    %r14, %rax
    andq    $-4, %rax           # vector_limit

.L_loop_i4:
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator = 0
    vxorpd  %xmm2, %xmm2, %xmm2 # scalar accumulator = 0

    xorq    %rdi, %rdi          # j = 0
.L_loop_j4_vec:
    cmpq    %rax, %rdi
    jge     .L_loop_j4_scalar

    vmovupd (%rbx,%rdi,8), %ymm3    # A[i][j:j+4]
    vmovupd (%r11,%rdi,8), %ymm4    # x[j:j+4]
    vmulpd  %ymm3, %ymm4, %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3     # * alpha
    vaddpd  %ymm3, %ymm1, %ymm1     # accumulate
    addq    $4, %rdi
    jmp     .L_loop_j4_vec

.L_loop_j4_scalar:
    cmpq    %r14, %rdi
    jge     .L_end_j4

    movsd   (%rbx,%rdi,8), %xmm3
    movsd   (%r11,%rdi,8), %xmm4
    mulsd   %xmm4, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2            # scalar accumulate
    incq    %rdi
    jmp     .L_loop_j4_scalar

.L_end_j4:
    # Horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    # Add scalar accumulator
    addsd   %xmm2, %xmm1
    # Add to w[i]
    movsd   (%r10,%rbp,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10,%rbp,8)

    addq    %r15, %rbx          # next row
    incq    %rbp
    cmpq    %r14, %rbp
    jl      .L_loop_i4

    # Epilogue: restore stack and registers
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
