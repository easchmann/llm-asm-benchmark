.text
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
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y

    movq    %rdi, %rbx            # n (outer loop counter)
    movq    %rbx, %rbp
    shlq    $3, %rbp              # rbp = stride = n * 8

    movq    %rbx, %r12
    shrq    $2, %r12              # r12 = n_vec = n / 4

    movq    %rbx, %r13
    andq    $3, %r13              # r13 = rem = n % 4

    vmovapd %xmm0, %xmm5          # alpha
    vmovapd %xmm1, %xmm6          # beta

    movq    %rcx, %r14            # current tmp pointer
    movq    %r9, %r15             # current y pointer

.Louter_loop:
    # Zero vector accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator for A*x
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator for B*x

    # Set up inner-loop pointers
    movq    %r8, %rax             # current x pointer
    movq    %rsi, %r10            # current A pointer
    movq    %rdx, %r11            # current B pointer

    # Vectorized loop (4 doubles per iteration)
    movq    %r12, %rcx            # rcx = n_vec
    testq   %rcx, %rcx
    jz      .Lvector_done
.Lvector_loop:
    vmovupd (%rax), %ymm2         # load 4 x
    vmovupd (%r10), %ymm3         # load 4 A
    vmovupd (%r11), %ymm4         # load 4 B
    vmulpd  %ymm2, %ymm3, %ymm3   # ymm3 = x * A
    vaddpd  %ymm3, %ymm0, %ymm0   # accumulate A*x
    vmulpd  %ymm2, %ymm4, %ymm4   # ymm4 = x * B
    vaddpd  %ymm4, %ymm1, %ymm1   # accumulate B*x
    addq    $32, %rax
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .Lvector_loop
.Lvector_done:

    # Remainder loop (0-3 elements)
    movq    %r13, %rcx            # rcx = rem
    testq   %rcx, %rcx
    jz      .Lremainder_done
.Lremainder_loop:
    vmovsd  (%rax), %xmm2
    vmovsd  (%r10), %xmm3
    vmovsd  (%r11), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3   # x * A
    vaddsd  %xmm3, %xmm0, %xmm0   # accumulate into low lane
    vmulsd  %xmm2, %xmm4, %xmm4   # x * B
    vaddsd  %xmm4, %xmm1, %xmm1   # accumulate into low lane
    addq    $8, %rax
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lremainder_loop
.Lremainder_done:

    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[63:0] = sum of all 4 lanes

    # Horizontal sum of ymm1 -> xmm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[63:0] = sum of all 4 lanes

    # Store tmp[i] = sum(A*x)
    vmovsd  %xmm0, (%r14)

    # y[i] = alpha * tmp[i] + beta * sum(B*x)
    vmulsd  %xmm5, %xmm0, %xmm0   # alpha * tmp[i]
    vmulsd  %xmm6, %xmm1, %xmm1   # beta * sum(B*x)
    vaddsd  %xmm0, %xmm1, %xmm1   # y[i]
    vmovsd  %xmm1, (%r15)

    # Advance to next row / element
    addq    %rbp, %rsi            # next row of A
    addq    %rbp, %rdx            # next row of B
    addq    $8, %r14              # next tmp
    addq    $8, %r15              # next y

    # Decrement outer loop counter
    decq    %rbx
    jnz     .Louter_loop

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
