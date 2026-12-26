.globl nrm2
.section .text

nrm2:
    # rdi = n, rsi = x
    # Initialize accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator for main loop
    
    # Compute number of 4-element blocks
    movq    %rdi, %rax
    andq    $-4, %rax                 # rax = n & ~3, number of elements in vector part
    
    xorl    %ecx, %ecx                # i = 0
    testq   %rax, %rax
    jz      .scalar_loop              # if fewer than 4 elements, skip vector loop
    
.vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .vector_loop
    
    # Horizontal reduction of ymm0 into low lane of xmm0
    # First, extract upper 128 bits and add to lower
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = upper 128 bits of ymm0
    vaddpd  %xmm1, %xmm0, %xmm0       # xmm0 = low + high (128-bit add)
    
    # Now xmm0 has [a0+a2, a1+a3] (two double lanes)
    # Reduce the two lanes into one
    vmovddup %xmm0, %xmm1             # xmm1 = [a, a] where a = xmm0[0]
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0[0] = a0+a2 + a1+a3 = total sum
    
    vzeroupper                        # safe to clear upper bits now
    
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
