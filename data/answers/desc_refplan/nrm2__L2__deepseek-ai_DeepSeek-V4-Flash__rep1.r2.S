.globl nrm2
.section .text

nrm2:
    # rdi = n, rsi = x
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator
    
    movq    %rdi, %rax
    andq    $-4, %rax                 # rax = n & ~3
    
    xorl    %ecx, %ecx                # i = 0
    testq   %rax, %rax
    jz      .scalar_loop
    
.vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .vector_loop
    
    # Horizontal reduce ymm0 to low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = [low+high] = [b0, b1]
    
    # Now b0 = xmm0[0], b1 = xmm0[1]; we want b0+b1
    vshufpd $0x1, %xmm0, %xmm0, %xmm1 # xmm1 = [b1, b0]
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0[0] = b0 + b1
    
    vzeroupper
    jmp     .sqrt_and_return
    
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
    ret
