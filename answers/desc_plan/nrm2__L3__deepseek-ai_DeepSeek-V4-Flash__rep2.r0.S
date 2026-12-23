.globl nrm2
.text

nrm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12

    # rdi = n, rsi = x
    # rbx = remaining elements counter
    movq %rdi, %rbx

    # r12 = n / 4 (number of 4-element blocks)
    movq %rdi, %r12
    shrq $2, %r12

    # Initialize vector accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # Main loop for 4-element blocks
    testq %r12, %r12
    jz L_tail

L_loop4:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $32, %rsi
    decq %r12
    jnz L_loop4

L_tail:
    # rbx = n % 4 (remaining elements)
    andq $3, %rbx
    jz L_done_main

    # Scalar accumulator in xmm2
    vxorpd %xmm2, %xmm2, %xmm2

L_tail_loop:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm2, %xmm2

    addq $8, %rsi
    decq %rbx
    jnz L_tail_loop

L_done_main:
    # Horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    # Add tail scalar sum (if any)
    vaddsd %xmm2, %xmm0, %xmm0

    # Square root
    vsqrtsd %xmm0, %xmm0, %xmm0

    # Restore callee-saved registers
    popq %r12
    popq %rbp
    popq %rbx

    ret
