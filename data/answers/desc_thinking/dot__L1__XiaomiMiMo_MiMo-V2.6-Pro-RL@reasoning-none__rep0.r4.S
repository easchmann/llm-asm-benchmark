    .text
    .globl dot
    .type dot, @function

dot:
    # %rdi = n
    # %rsi = x
    # %rdx = y

    # tail count = n % 4
    movq %rdi, %r8
    andq $3, %r8

    # vector count = n / 4
    movq %rdi, %rcx
    shrq $2, %rcx

    vpxor %ymm0, %ymm0, %ymm0  # acc

    # Evaluate vector loop condition once (in case n < 4)
    xorl %eax, %eax
    testq %rcx, %rcx
    jz .LTail

    # byte length of vector part = (n/4)*32
    # cl = (n/4) & 7 so we can use rcx as island counter
    leaq (%rcx, %rcx), %r9     # r9 = 2*(n/4)
    shlq $4, %r9               # r9 = (n/4)*32

    leaq (%rsi, %r9), %rax     # x_end
    leaq (%rdx, %r9), %rdi     # y_end

.LVecLoop:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $32, %rsi
    addq $32, %rdx
    cmpq %rax, %rsi
    jb .LVecLoop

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
