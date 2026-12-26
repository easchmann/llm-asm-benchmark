.globl nrm2
.section .text

nrm2:
    # rdi = n, rsi = x
    xorl    %eax, %eax
    leaq    -4(%rdi), %rax      # rax = n - 4
    shrq    $2, %rax            # rax = (n - 4) / 4, number of 4-element blocks
    shlq    $3, %rax            # rax = number of elements in vector part (n - (n % 4))

    vxorpd  %ymm0, %ymm0, %ymm0  # clear accumulator

    xorl    %ecx, %ecx          # i = 0
    testq   %rax, %rax
    jz      .scalar_loop        # if fewer than 4 elements, skip vector part

.vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .vector_loop

    # horizontal reduction of ymm0 into low lane of xmm0
    vzeroupper
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = low + high lanes
    vmovddup %xmm0, %xmm1           # xmm1 = [a1, a1, a3, a3]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a1, a2, a3, a3]
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [a2, a2]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[0] = a0+a1+a2

.scalar_loop:
    cmpq    %rdi, %rcx
    jge     .sqrt_and_return
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .scalar_loop

.sqrt_and_return:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret
