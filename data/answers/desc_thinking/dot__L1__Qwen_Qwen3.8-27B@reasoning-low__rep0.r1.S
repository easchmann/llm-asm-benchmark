    .globl dot
    .type dot, @function

dot:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x
    movq    %rdx, %r14      # r14 = y

    # Compute number of full 8-element blocks and remainder
    movq    %r12, %rbx
    andq    $7, %rbx        # rbx = n % 8
    subq    %rbx, %r12      # r12 = n - (n%8)
    shrq    $3, %r12        # r12 = number of AVX iterations (8 doubles each)

    # Initialize two 256-bit accumulators for ILP
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    # Main loop: process 8 doubles per iteration using two accumulators
.Lmain_loop:
    vmovapd (%r13), %ymm2
    vmulpd  (%r14), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovapd 32(%r13), %ymm3
    vmulpd  32(%r14), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $64, %r13
    addq    $64, %r14
    decq    %r12
    jnz     .Lmain_loop

    # Combine the two 256-bit accumulators
    vaddpd  %ymm1, %ymm0, %ymm0

    # Reduce 256-bit result to 128-bit scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Handle the remainder (0 to 7 elements) with scalar VEX instructions
    testq   %rbx, %rbx
    je      .Ldone
.Lrem_loop:
    vmovsd  (%r13), %xmm1
    vmulsd  (%r14), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r13
    addq    $8, %r14
    decq    %rbx
    jnz     .Lrem_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size dot, .-dot
