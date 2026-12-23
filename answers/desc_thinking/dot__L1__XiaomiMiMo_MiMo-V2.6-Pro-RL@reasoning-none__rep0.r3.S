    .text
    .globl dot
    .type dot, @function

dot:
    # %rdi = n
    # %rsi = x
    # %rdx = y

    # vector loops count
    movq %rdi, %rcx
    shrq $2, %rcx           # rcx = n / 4

    # Save tail count
    movq %rdi, %r8
    andq $3, %r8            # r8 = n % 4

    # Compute pointer end for vector loop: x_end = x + (n/4)*32
    # We need to advance both x and y pointers by (n/4)*32 bytes.
    movq %rcx, %r9
    shlq $5, %r9            # r9 = (n/4)*32  (bytes to skip for vector part)

    vpxor %ymm0, %ymm0, %ymm0  # acc0
    vpxor %ymm1, %ymm1, %ymm1  # acc1

    testq %rcx, %rcx
    jz .LTail

    leaq (%rsi), %r10       # ptr_x for vector loop
    leaq (%rdx), %r11       # ptr_y for vector loop

    # end pointers
    leaq (%rsi, %r9), %rax  # x_end
    leaq (%rdx, %r9), %rdi  # y_end (reuse rdi)

.LVecLoop:
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $32, %r10
    addq $32, %r11
    cmpq %rax, %r10
    jb .LVecLoop

    # After loop, r10 and r11 point to the tail start. Move them into rsi/rdx.
    movq %r10, %rsi
    movq %r11, %rdx

.LTail:
    testq %r8, %r8
    jz .LReduce

.LTailLoop:
    vmovsd (%rsi), %xmm2
    vmulsd (%rdx), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .LTailLoop

.LReduce:
    # reduce ymm0 into scalar result
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0   # xmm0 = (a0+a2), (a1+a3)

    vpermilpd $1, %xmm0, %xmm1  # swap low two
    vaddsd %xmm1, %xmm0, %xmm0  # add high to low -> scalar sum in low lane

    vzeroupper
    ret

    .size dot, .-dot
