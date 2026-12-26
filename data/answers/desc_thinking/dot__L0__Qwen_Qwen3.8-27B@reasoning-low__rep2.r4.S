.text
.globl dot
.type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Return in xmm0

    vxorpd %ymm0, %ymm0, %ymm0  # 4-double accumulator

    # r8 = n / 4 (number of 4-element groups)
    movq %rdi, %r8
    shrq $2, %r8

    # Main loop: process 4 doubles per iteration
    jz .Ltail
.Lmain:
    vmovupd 0(%rsi), %ymm1
    vmulpd  0(%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decq %r8
    jnz .Lmain

.Ltail:
    # Process remaining 0-3 elements scalarly
    # Use SSE2 (non-VEX) instructions so upper ymm0 bits are not zeroed
    movq %rdi, %r8
    andq $3, %r8
    jz .Lreduce
.Ltail_loop:
    movsd  0(%rsi), %xmm1
    mulsd  0(%rdx), %xmm1, %xmm1
    addsd  %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Ltail_loop

.Lreduce:
    # Horizontal sum: ymm0 = [a, b, c, d] -> a+b+c+d
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = [c, d]
    vaddpd %xmm1, %xmm0, %xmm0       # xmm0 = [a+c, b+d]
    vshufpd $1, %xmm0, %xmm0, %xmm1  # xmm1 = [b+d, a+c]
    vaddsd %xmm1, %xmm0, %xmm0       # xmm0[0] = a+b+c+d

    ret

.size dot, .-dot
