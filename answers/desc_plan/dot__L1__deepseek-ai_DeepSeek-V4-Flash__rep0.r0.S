    .text
    .globl  dot
    .type   dot, @function
dot:
    # n in %rdi, x in %rsi, y in %rdx
    xorl    %eax, %eax          # clear, use as small temp

    # Number of full 4-element blocks
    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n / 4

    # Initialize accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0

    testq   %rcx, %rcx
    jz      .Lremainder_start

.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lremainder_start:
    # Horizontal reduction of %ymm0 to a single double in %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [sum, sum]

    # Remainder count = n & 3
    movq    %rdi, %r8
    andq    $3, %r8
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot
