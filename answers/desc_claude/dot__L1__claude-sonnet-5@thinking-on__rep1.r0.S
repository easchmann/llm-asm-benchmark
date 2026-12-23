    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    xorq    %rax, %rax          # index = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    movq    %rdi, %rcx
    andq    $-4, %rcx           # rcx = n rounded down to multiple of 4

.vec_loop:
    cmpq    %rcx, %rax
    jge     .vec_done

    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rax
    jmp     .vec_loop

.vec_done:
    # horizontal-sum ymm0 into xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.tail_loop:
    cmpq    %rdi, %rax
    jge     .tail_done

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .tail_loop

.tail_done:
    vzeroupper
    ret

    .size dot, .-dot
