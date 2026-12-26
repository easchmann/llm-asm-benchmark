    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    
    # Handle scalar case if n < 4
    mov    $0, %ecx              # i = 0 (also clears upper 32 bits)
    mov    %rdi, %rax
    and    $-4, %rax             # rax = n & ~3
    
    vxorpd %ymm0, %ymm0, %ymm0   # ymm0 = 0.0
    
    test   %rax, %rax
    jz     .Lscalar
    
    xor    %ecx, %ecx            # i = 0
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1  # square
    vaddpd  %ymm1, %ymm0, %ymm0  # accumulate
    add     $4, %rcx
    cmp     %rax, %rcx
    jl      .Lvector_loop
    
    # Horizontal reduction: sum the 4 lanes of ymm0 into low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     # now [d3+d1, d2+d0]
    vpermilpd $0b01, %xmm0, %xmm1   # swap: [d2+d0, d3+d1]
    vaddsd  %xmm1, %xmm0, %xmm0     # low = (d3+d1) + (d2+d0)
    
.Lscalar:
    cmp    %rax, %rdi
    jle    .Lsqrt                  # if i >= n, done
    # rcx is still at last vector index or 0 if no vector part
    # ensure rcx is compared correctly
    cmp    %rax, %rcx
    jge    .Lsqrt                  # safety: don't run scalar if already done
.Lscalar_loop:
    movsd  (%rsi,%rcx,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    cmp    %rdi, %rcx
    jl     .Lscalar_loop
    
.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
