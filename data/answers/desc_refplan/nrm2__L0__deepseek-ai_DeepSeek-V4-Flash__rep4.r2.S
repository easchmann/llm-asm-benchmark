    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    
    # Compute vector loop count
    mov    %rdi, %rax
    and    $-4, %rax             # rax = n & ~3 (number of elements for vector loop)
    
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0
    
    test   %rax, %rax
    jz     .Lscalar              # if n < 4, go straight to scalar
    
    xor    %ecx, %ecx            # i = 0
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1  # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0  # accumulate
    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector_loop
    
    # Horizontal reduction: sum the 4 lanes of ymm0 into low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # now [d3+d1, d2+d0]
    vpermilpd $0b01, %xmm0, %xmm1   # swap: [d2+d0, d3+d1]
    vaddsd  %xmm1, %xmm0, %xmm0     # low = (d3+d1) + (d2+d0)
    
    # Now handle scalar tail
    cmp    %rax, %rdi
    jle    .Lsqrt                  # if no remainder, go to sqrt
    
.Lscalar_loop:
    movsd  (%rsi,%rcx,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    cmp    %rdi, %rcx
    jl     .Lscalar_loop
    jmp    .Lsqrt
    
.Lscalar:
    # n < 4, process all elements with scalar loop
    xor    %ecx, %ecx            # i = 0
.Lscalar_only:
    cmp    %rdi, %rcx
    jge    .Lsqrt
    movsd  (%rsi,%rcx,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    jmp    .Lscalar_only
    
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
