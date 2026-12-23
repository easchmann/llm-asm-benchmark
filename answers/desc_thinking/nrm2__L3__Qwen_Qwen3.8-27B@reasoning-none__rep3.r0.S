    .globl nrm2
    .type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # Result in %xmm0
    
    movq    %rdi, %r11          # r11 = n
    movq    %rsi, %r12          # r12 = x
    
    # Pass 1: find max |x[i]|
    xorps   %xmm0, %xmm0        # max_val
    xorq    %rcx, %rcx          # i = 0
    movq    %r11, %rax          # limit
    
.Lp1:
    movsd   (%r12,%rcx,8), %xmm1
    movabs  $0x7FFFFFFFFFFFFFFF, %r8
    movq    %r8, %xmm2
    andps   %xmm2, %xmm1
    maxpd   %xmm0, %xmm1
    movaps  %xmm1, %xmm0
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .Lp1
    
    # If max == 0, return 0
    movaps  %xmm0, %xmm1
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jz      .Lret0
    
    # Pass 2: sum += (x[i] / max)^2
    xorps   %xmm1, %xmm1        # sum = 0.0
    xorq    %rcx, %rcx          # i = 0
    movq    %r11, %rax          # limit = n
    
.Lp2:
    movsd   (%r12,%rcx,8), %xmm2
    # xmm2 = x[i] / max
    divsd   %xmm0, %xmm2
    # xmm2 = (x[i]/max)^2
    mulsd   %xmm2, %xmm2
    # sum += xmm2
    addsd   %xmm2, %xmm1
    incq    %rcx
    cmpq    %rax, %rcx
    jl      .Lp2
    
    # result = max * sqrt(sum)
    sqrtsd  %xmm1, %xmm1
    mulsd   %xmm0, %xmm1
    movapd  %xmm1, %xmm0        # return in xmm0
    ret
    
.Lret0:
    xorps   %xmm0, %xmm0
    ret
    
    .size nrm2, .-nrm2
