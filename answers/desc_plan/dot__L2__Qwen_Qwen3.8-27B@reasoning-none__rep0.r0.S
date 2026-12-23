    .text
    .globl dot
    .type dot, @function

dot:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # %rdi = n, %rsi = x, %rdx = y
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x ptr
    movq    %rdx, %r14      # r14 = y ptr

    # Initialize accumulators
    vpxor   %xmm0, %xmm0, %xmm0

    # Scalar remainder sum in xmm0 initially? No, let's use:
    # ymm1 = vector accumulator (4 doubles)
    # xmm0 = scalar remainder sum
    vpxor   %xmm1, %xmm1, %xmm1
    vmovdqa %xmm1, %ymm1

    # Compute q = n / 4, r = n % 4
    movq    %r12, %rax
    shrq    $2, %rax
    andq    $3, %r12        # r12 = n % 4
    movq    %rax, %rax      # rax = n / 4 (loop count)

    # Vector loop if rax > 0
    testq   %rax, %rax
    je      .Ltail_start

.Lvec_loop:
        # Load 4 doubles from x and y (unaligned)
        vmovupd (%r13), %ymm0
        vmovupd (%r14), %ymm2
        vmulpd  %ymm2, %ymm0
        vaddpd  %ymm0, %ymm1
        addq    $32, %r13
        addq    $32, %r14
        decq    %rax
        jnz     .Lvec_loop

    # Reduce ymm1 (4 doubles) to scalar
    # ymm1 = [a, b, c, d]
    vmovdqu   %ymm1, %xmm0          # xmm0 = [a, b]
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [c, d]
    vaddpd    %xmm0, %xmm2          # xmm2 = [a+c, b+d]
    vextractf64x $0, %xmm2, %xmm0   # xmm0 = a+c
    vextractf64x $1, %xmm2, %xmm1   # xmm1 = b+d
    vaddsd    %xmm0, %xmm1          # xmm1 = a+b+c+d

    # Add scalar remainder
.Ltail_start:
    # r12 = remaining elements (n % 4), r13 = x ptr, r14 = y ptr
    # Accumulate in xmm1 (which has vector sum, or 0 if no vector loop)
    # For each remaining element: xmm1 += x[i] * y[i]
    testq   %r12, %r12
    je      .Lreduce_done

.Lscalar_loop:
        vmovsd  (%r13), %xmm0
        vmovsd  (%r14), %xmm2
        vmulsd  %xmm0, %xmm2
        vaddsd  %xmm2, %xmm1
        addq    $8, %r13
        addq    $8, %r14
        decq    %r12
        jnz     .Lscalar_loop

.Lreduce_done:
    # Result is in xmm1, but ABI requires xmm0
    vmovsd  %xmm1, %xmm0

    # Restore registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size dot, .-dot
