    .text
    .globl dot
    .type dot, @function
dot:
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = x
    movq %rdx, %r14          # r14 = y

    vpxor %ymm1, %ymm1, %ymm1   # ymm1 = 0 (AVX2 accumulator)
    xorps %xmm0, %xmm0          # xmm0 = 0 (scalar remainder accumulator)

    movq %r12, %rcx
    shrq $2, %rcx               # rcx = n / 4 (main loop iterations)
    andq $3, %r12               # r12 = n % 4 (remainder)

    .align 16
.Lmain_loop:
    vmovupd (%r13), %ymm0
    vmulpd  (%r14), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    addq $32, %r13
    addq $32, %r14
    decq %rcx
    jnz .Lmain_loop

.Lscalar_loop:
    testq %r12, %r12
    jz .Lreduce
    vmovsd (%r13), %xmm2
    vmulsd (%r14), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $8, %r13
    addq $8, %r14
    decq %r12
    jmp .Lscalar_loop

.Lreduce:
    # Reduce ymm1 [e0, e1, e2, e3] to scalar sum
    vextractf128 $1, %ymm1, %xmm2    # xmm2 = [e2, e3]
    vextractf128 $0, %ymm1, %xmm3    # xmm3 = [e0, e1]
    vaddpd       %xmm2, %xmm3, %xmm3  # xmm3 = [e0+e2, e1+e3]
    vshufpd      $5, %xmm3, %xmm3, %xmm2 # xmm2 = [e1+e3, e1+e3, e1+e3, e1+e3]
    vaddpd       %xmm2, %xmm3, %xmm3  # xmm3[0] = total
    vaddsd       %xmm3, %xmm0, %xmm0  # xmm0 = final result

    popq %r14
    popq %r13
    popq %r12
    ret

    .size dot, .-dot
