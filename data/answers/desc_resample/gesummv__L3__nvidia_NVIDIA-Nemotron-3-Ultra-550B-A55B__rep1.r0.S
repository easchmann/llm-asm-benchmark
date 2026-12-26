.text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12

    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    # Compute stride = n * 8 (bytes per row)
    movq    %rdi, %r11
    shlq    $3, %r11            # r11 = n * 8

    # Compute number of vector iterations per row (n / 4)
    movq    %rdi, %r12
    shrq    $2, %r12            # r12 = n_vec

    #---------------------------------------------------------
    # First pass: tmp = alpha * (A * x)
    #---------------------------------------------------------
    xorq    %rbx, %rbx          # row index i = 0
    movq    %rsi, %r10          # r10 = current row pointer (starts at A)

.outer_loop_A:
    cmpq    %rdi, %rbx
    jge     .done_A

    xorq    %rax, %rax          # vector index j = 0
    vxorpd  %ymm2, %ymm2, %ymm2 # accumulator = 0

.inner_loop_A:
    cmpq    %r12, %rax
    jge     .inner_done_A

    vmovupd (%r10,%rax,8), %ymm3   # load 4 doubles from A (rax*32 bytes because rax is vector index)
    vmovupd (%r8,%rax,8), %ymm4    # load 4 doubles from x
    vmulpd  %ymm4, %ymm3, %ymm3    # multiply
    vaddpd  %ymm3, %ymm2, %ymm2    # accumulate
    incq    %rax
    jmp     .inner_loop_A

.inner_done_A:
    # Convert vector index to scalar index for remainder
    leaq    (%rax,%rax,2), %rax    # rax = rax * 4 (since each vector iteration processes 4 elements)

    # Horizontal sum of ymm2 (4 doubles) -> xmm2[0]
    vextractf128 $1, %ymm2, %xmm3  # high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2    # add low and high halves
    vhaddpd %xmm2, %xmm2, %xmm2    # sum the two doubles in xmm2 -> total sum in xmm2[0]

.rem_loop_A:
    cmpq    %rdi, %rax
    jge     .store_A

    vmovsd  (%r10,%rax,8), %xmm3   # load A[i, rax]
    vmovsd  (%r8,%rax,8), %xmm4    # load x[rax]
    vmulsd  %xmm4, %xmm3, %xmm3    # multiply
    vaddsd  %xmm3, %xmm2, %xmm2    # accumulate
    incq    %rax
    jmp     .rem_loop_A

.store_A:
    vmulsd  %xmm0, %xmm2, %xmm2    # multiply by alpha
    vmovsd  %xmm2, (%rcx,%rbx,8)   # store to tmp[i]

    incq    %rbx
    addq    %r11, %r10             # advance row pointer by stride
    jmp     .outer_loop_A

.done_A:

    #---------------------------------------------------------
    # Second pass: y = beta * (B * x) + tmp
    #---------------------------------------------------------
    xorq    %rbx, %rbx          # row index i = 0
    movq    %rdx, %r10          # r10 = current row pointer (starts at B)

.outer_loop_B:
    cmpq    %rdi, %rbx
    jge     .done_B

    xorq    %rax, %rax          # vector index j = 0
    vxorpd  %ymm2, %ymm2, %ymm2 # accumulator = 0

.inner_loop_B:
    cmpq    %r12, %rax
    jge     .inner_done_B

    vmovupd (%r10,%rax,8), %ymm3   # load 4 doubles from B
    vmovupd (%r8,%rax,8), %ymm4    # load 4 doubles from x
    vmulpd  %ymm4, %ymm3, %ymm3    # multiply
    vaddpd  %ymm3, %ymm2, %ymm2    # accumulate
    incq    %rax
    jmp     .inner_loop_B

.inner_done_B:
    leaq    (%rax,%rax,2), %rax    # rax = rax * 4

    # Horizontal sum
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.rem_loop_B:
    cmpq    %rdi, %rax
    jge     .store_B

    vmovsd  (%r10,%rax,8), %xmm3
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    incq    %rax
    jmp     .rem_loop_B

.store_B:
    vmulsd  %xmm1, %xmm2, %xmm2    # multiply by beta
    vaddsd  (%rcx,%rbx,8), %xmm2, %xmm2  # add tmp[i]
    vmovsd  %xmm2, (%r9,%rbx,8)    # store to y[i]

    incq    %rbx
    addq    %r11, %r10             # advance row pointer
    jmp     .outer_loop_B

.done_B:
    # Restore callee-saved registers
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
