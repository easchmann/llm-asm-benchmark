.section .text
.global gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers and set up frame
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into registers
    # RDI = n, RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
    # Stack args: w=16(%rbp), x=24(%rbp), y=32(%rbp), z=40(%rbp)
    movq    %rdi, %rbx                # RBX = n (callee-saved)
    movq    16(%rbp), %r10            # R10 = w
    movq    24(%rbp), %r11            # R11 = x
    movq    32(%rbp), %r12            # R12 = y
    movq    40(%rbp), %r13            # R13 = z
    vmovapd %xmm0, %xmm10             # XMM10 = alpha
    vmovapd %xmm1, %xmm11             # XMM11 = beta

    # Compute vector loop limit (largest multiple of 4 <= n)
    movq    %rbx, %rbp
    andq    $-4, %rbp                 # RBP = n & ~3

    # ============================================================
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]   (rank-2 update)
    # ============================================================
    xorl    %edi, %edi                # i = 0
    movq    %rsi, %r15                # R15 = row_ptr = A

.L1_outer:
    cmpq    %rbx, %rdi
    jge     .L1_outer_end

    # Load u1[i] and u2[i], broadcast to full vectors
    vmovsd  (%rdx,%rdi,8), %xmm0      # u1[i]
    vmovsd  (%r8,%rdi,8), %xmm1       # u2[i]
    vbroadcastsd %xmm0, %ymm0         # YMM0 = u1[i]
    vbroadcastsd %xmm1, %ymm1         # YMM1 = u2[i]

    xorq    %r14, %r14                # j = 0

.L1_inner_vec:
    cmpq    %rbp, %r14
    jge     .L1_inner_scalar

    # Vectorized body (4 doubles per iteration)
    vmovupd (%rcx,%r14,8), %ymm2      # v1[j:j+3]
    vmovupd (%r9,%r14,8), %ymm3       # v2[j:j+3]

    vmulpd  %ymm2, %ymm0, %ymm5       # YMM5 = u1[i] * v1[j:j+3]
    vmulpd  %ymm3, %ymm1, %ymm6       # YMM6 = u2[i] * v2[j:j+3]
    vaddpd  %ymm6, %ymm5, %ymm5       # YMM5 = u1*v1 + u2*v2

    vmovupd (%r15,%r14,8), %ymm4      # Load A[i][j:j+3]
    vaddpd  %ymm5, %ymm4, %ymm4       # A += update
    vmovupd %ymm4, (%r15,%r14,8)      # Store back

    addq    $4, %r14
    jmp     .L1_inner_vec

.L1_inner_scalar:
    cmpq    %rbx, %r14
    jge     .L1_inner_end

    # Scalar remainder
    vmovsd  (%rcx,%r14,8), %xmm2      # v1[j]
    vmovsd  (%r9,%r14,8), %xmm3       # v2[j]

    vmulsd  %xmm2, %xmm0, %xmm5       # u1[i]*v1[j]
    vmulsd  %xmm3, %xmm1, %xmm6       # u2[i]*v2[j]
    vaddsd  %xmm6, %xmm5, %xmm5       # sum

    vmovsd  (%r15,%r14,8), %xmm4      # A[i][j]
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r15,%r14,8)

    incq    %r14
    jmp     .L1_inner_scalar

.L1_inner_end:
    # Advance to next row: row_ptr += n*8
    leaq    (%r15,%rbx,8), %r15
    incq    %rdi
    jmp     .L1_outer

.L1_outer_end:

    # ============================================================
    # Loop 2a: x[i] += z[i]
    # ============================================================
    xorq    %r14, %r14

.L2a_vec:
    cmpq    %rbp, %r14
    jge     .L2a_scalar

    vmovupd (%r11,%r14,8), %ymm0      # x[i:i+3]
    vmovupd (%r13,%r14,8), %ymm1      # z[i:i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r14,8)

    addq    $4, %r14
    jmp     .L2a_vec

.L2a_scalar:
    cmpq    %rbx, %r14
    jge     .L2a_end

    vmovsd  (%r11,%r14,8), %xmm0
    vmovsd  (%r13,%r14,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r14,8)

    incq    %r14
    jmp     .L2a_scalar

.L2a_end:

    # ============================================================
    # Loop 2b: x += beta * A^T * y
    # ============================================================
    xorl    %edi, %edi                # j = 0
    movq    %rsi, %r15                # row_ptr = A (row j)

.L2b_outer:
    cmpq    %rbx, %rdi
    jge     .L2b_outer_end

    # Load y[j], compute beta*y[j], broadcast
    vmovsd  (%r12,%rdi,8), %xmm0      # y[j]
    vmulsd  %xmm11, %xmm0, %xmm0      # beta * y[j]
    vbroadcastsd %xmm0, %ymm0         # YMM0 = beta*y[j]

    xorq    %r14, %r14                # i = 0

.L2b_inner_vec:
    cmpq    %rbp, %r14
    jge     .L2b_inner_scalar

    # Vectorized: x[i:i+3] += beta*y[j] * A[j][i:i+3]
    vmovupd (%r15,%r14,8), %ymm1      # A[j][i:i+3]
    vmovupd (%r11,%r14,8), %ymm2      # x[i:i+3]
    vmulpd  %ymm0, %ymm1, %ymm1       # YMM1 *= beta*y[j]
    vaddpd  %ymm1, %ymm2, %ymm2       # x +=
    vmovupd %ymm2, (%r11,%r14,8)

    addq    $4, %r14
    jmp     .L2b_inner_vec

.L2b_inner_scalar:
    cmpq    %rbx, %r14
    jge     .L2b_inner_end

    # Scalar: x[i] += beta*y[j] * A[j][i]
    vmovsd  (%r15,%r14,8), %xmm1      # A[j][i]
    vmovsd  (%r11,%r14,8), %xmm2      # x[i]
    vmulsd  %xmm0, %xmm1, %xmm1       # * beta*y[j]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r14,8)

    incq    %r14
    jmp     .L2b_inner_scalar

.L2b_inner_end:
    leaq    (%r15,%rbx,8), %r15       # next row
    incq    %rdi
    jmp     .L2b_outer

.L2b_outer_end:

    # ============================================================
    # Loop 3: w += alpha * A * x
    # ============================================================
    xorl    %edi, %edi                # i = 0
    movq    %rsi, %r15                # row_ptr = A (row i)

.L3_outer:
    cmpq    %rbx, %rdi
    jge     .L3_outer_end

    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator = 0
    vxorpd  %xmm3, %xmm3, %xmm3       # scalar accumulator = 0

    xorq    %r14, %r14                # j = 0

.L3_inner_vec:
    cmpq    %rbp, %r14
    jge     .L3_inner_scalar

    # Vector dot product chunk
    vmovupd (%r15,%r14,8), %ymm1      # A[i][j:j+3]
    vmovupd (%r11,%r14,8), %ymm2      # x[j:j+3]
    vmulpd  %ymm2, %ymm1, %ymm1       # A*x
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate

    addq    $4, %r14
    jmp     .L3_inner_vec

.L3_inner_scalar:
    cmpq    %rbx, %r14
    jge     .L3_inner_end

    # Scalar dot product
    vmovsd  (%r15,%r14,8), %xmm1      # A[i][j]
    vmovsd  (%r11,%r14,8), %xmm2      # x[j]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3

    incq    %r14
    jmp     .L3_inner_scalar

.L3_inner_end:
    # Horizontal reduction of YMM0 (4 doubles -> 1 double)
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # add low + high (2 doubles)
    vhaddpd %xmm0, %xmm0, %xmm0       # horizontal add -> both lanes = sum
    vaddsd  %xmm3, %xmm0, %xmm0       # add scalar remainder
    vmulsd  %xmm10, %xmm0, %xmm0      # multiply by alpha

    # w[i] += result
    vmovsd  (%r10,%rdi,8), %xmm1      # w[i]
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rdi,8)

    leaq    (%r15,%rbx,8), %r15       # next row
    incq    %rdi
    jmp     .L3_outer

.L3_outer_end:

    # Epilogue: restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
