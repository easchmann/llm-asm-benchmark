.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq    %rdi, %r15          # r15 = n
    movq    %r8,  %r14          # r14 = x
    movq    %rcx, %r13          # r13 = tmp
    movq    %r9,  %r12          # r12 = y

    # Broadcast alpha, beta to xmm5, xmm6 (scalar)
    vmovsd  %xmm0, %xmm5        # alpha
    vmovsd  %xmm1, %xmm6        # beta

    # Row pointers for A and B
    movq    %rsi, %r10          # r10 = current row of A
    movq    %rdx, %r11          # r11 = current row of B

    # Row stride in bytes = n * 8
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %r8           # r8 = row_stride

    # Vector loop limit (multiple of 4)
    movq    %r15, %rdi
    andq    $-4, %rdi           # rdi = n & ~3

    # Row index
    xorq    %rbx, %rbx

.row_loop:
    cmpq    %r15, %rbx
    jge     .row_loop_end

    # Zero vector accumulators (4 partial sums each)
    vxorpd  %ymm0, %ymm0, %ymm0     # tmp_acc
    vxorpd  %ymm1, %ymm1, %ymm1     # y_acc
    # Scalar remainder accumulators
    vxorpd  %xmm7, %xmm7, %xmm7     # tmp_rem
    vxorpd  %xmm8, %xmm8, %xmm8     # y_rem

    # Vectorized column loop (step 4)
    xorq    %rax, %rax          # j = 0
.vec_loop:
    cmpq    %rdi, %rax
    jge     .vec_loop_end

    vmovupd (%r14,%rax,8), %ymm2        # x[j..j+3]
    vmovupd (%r10,%rax,8), %ymm3        # A[i][j..j+3]
    vmovupd (%r11,%rax,8), %ymm4        # B[i][j..j+3]

    vmulpd  %ymm2, %ymm3, %ymm3         # A * x
    vmulpd  %ymm2, %ymm4, %ymm4         # B * x
    vaddpd  %ymm3, %ymm0, %ymm0         # tmp_acc +=
    vaddpd  %ymm4, %ymm1, %ymm1         # y_acc +=

    addq    $4, %rax
    jmp     .vec_loop

.vec_loop_end:
    # Scalar remainder loop
.rem_loop:
    cmpq    %r15, %rax
    jge     .rem_loop_end

    vmovsd  (%r14,%rax,8), %xmm2        # x[j]
    vmovsd  (%r10,%rax,8), %xmm3        # A[i][j]
    vmovsd  (%r11,%rax,8), %xmm4        # B[i][j]

    vmulsd  %xmm2, %xmm3, %xmm3
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm7, %xmm7         # tmp_rem +=
    vaddsd  %xmm4, %xmm8, %xmm8         # y_rem +=

    addq    $1, %rax
    jmp     .rem_loop

.rem_loop_end:
    # Horizontal sum of vector accumulators (ymm0 -> xmm0, ymm1 -> xmm1)
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0         # xmm0[0] = sum of 4 lanes

    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1         # xmm1[0] = sum of 4 lanes

    # Add scalar remainders
    vaddsd  %xmm7, %xmm0, %xmm0         # tmp_i
    vaddsd  %xmm8, %xmm1, %xmm1         # y_i

    # Store tmp[i]
    vmovsd  %xmm0, (%r13,%rbx,8)

    # y[i] = alpha * tmp[i] + beta * y[i]
    vmulsd  %xmm5, %xmm0, %xmm2         # alpha * tmp_i
    vmulsd  %xmm6, %xmm1, %xmm1         # beta * y_i
    vaddsd  %xmm1, %xmm2, %xmm2         # y_i
    vmovsd  %xmm2, (%r12,%rbx,8)

    # Next row
    incq    %rbx
    addq    %r8, %r10                   # advance A row pointer
    addq    %r8, %r11                   # advance B row pointer
    jmp     .row_loop

.row_loop_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
