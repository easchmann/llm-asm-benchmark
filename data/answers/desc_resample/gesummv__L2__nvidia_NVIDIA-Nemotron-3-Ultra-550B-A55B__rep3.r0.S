.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # RDI = n, XMM0 = alpha, XMM1 = beta
    # RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y

    movq    %rdi, %rbp          # rbp = n
    movq    %rsi, %r12          # r12 = A
    movq    %rdx, %r13          # r13 = B
    movq    %rcx, %r14          # r14 = tmp
    movq    %r8,  %r15          # r15 = x
    # y remains in r9

    # stride = n * 8
    movq    %rbp, %r10
    shlq    $3, %r10            # r10 = stride

    # n_vec = n / 4
    movq    %rbp, %r11
    shrq    $2, %r11            # r11 = n_vec

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm4   # ymm4 = alpha
    vbroadcastsd %xmm1, %ymm5   # ymm5 = beta

    # ============================================================
    # First loop: tmp = A * x
    # ============================================================
    xorq    %rbx, %rbx          # i = 0
    movq    %r14, %r8           # r8 = current tmp pointer
    movq    %r12, %rax          # rax = current A row pointer

.loop_i_A:
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    movq    %rax, %rsi          # rsi = A element pointer
    movq    %r15, %rdi          # rdi = x element pointer
    movq    %r11, %rcx          # rcx = n_vec
    testq   %rcx, %rcx
    jz      .scalar_A

.vector_loop_A:
    vmovupd (%rsi), %ymm1       # load 4 doubles from A
    vmovupd (%rdi), %ymm2       # load 4 doubles from x
    vmulpd  %ymm2, %ymm1, %ymm1 # multiply
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .vector_loop_A

.scalar_A:
    # remainder elements
    movq    %r11, %rdx
    shlq    $2, %rdx            # rdx = n_vec * 4
    cmpq    %rbp, %rdx
    jae     .horiz_sum_A

.scalar_loop_A:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0 # add to low lane
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rdx
    cmpq    %rbp, %rdx
    jb      .scalar_loop_A

.horiz_sum_A:
    # horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # store to tmp[i]
    vmovsd  %xmm0, (%r8)

    # next row
    addq    $8, %r8             # tmp++
    addq    %r10, %rax          # A row += stride
    incq    %rbx
    cmpq    %rbp, %rbx
    jb      .loop_i_A

    # ============================================================
    # Second loop: y = beta * B * x + alpha * tmp
    # ============================================================
    xorq    %rbx, %rbx          # i = 0
    movq    %r14, %r8           # r8 = current tmp pointer
    movq    %r13, %rax          # rax = current B row pointer
    # r9 = current y pointer (original y)

.loop_i_B:
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    movq    %rax, %rsi          # rsi = B element pointer
    movq    %r15, %rdi          # rdi = x element pointer
    movq    %r11, %rcx          # rcx = n_vec
    testq   %rcx, %rcx
    jz      .scalar_B

.vector_loop_B:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .vector_loop_B

.scalar_B:
    movq    %r11, %rdx
    shlq    $2, %rdx
    cmpq    %rbp, %rdx
    jae     .horiz_sum_B

.scalar_loop_B:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    incq    %rdx
    cmpq    %rbp, %rdx
    jb      .scalar_loop_B

.horiz_sum_B:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # xmm0 = dot(B[i], x)
    vmulsd  %xmm5, %xmm0, %xmm0     # multiply by beta
    vmovsd  (%r8), %xmm1            # load tmp[i]
    vmulsd  %xmm4, %xmm1, %xmm1     # multiply by alpha
    vaddsd  %xmm1, %xmm0, %xmm0     # add alpha*tmp[i]
    vmovsd  %xmm0, (%r9)            # store y[i]

    # next row
    addq    $8, %r8                 # tmp++
    addq    $8, %r9                 # y++
    addq    %r10, %rax              # B row += stride
    incq    %rbx
    cmpq    %rbp, %rbx
    jb      .loop_i_B

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size gesummv, .-gesummv
