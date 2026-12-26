    .text
    .globl dot
dot:
    # rdi = n, rsi = x, rdx = y
    # compute rax = n & -4  (largest multiple of 4 <= n)
    movq    %rdi, %rax
    andq    $-4, %rax

    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 0.0

    xorl    %ecx, %ecx                # i = 0

    cmpq    %rax, %rcx
    jge     2f                        # if i >= rax, skip vector loop

1:  # vector loop
    vmovupd (%rsi,%rcx,8), %ymm1       # load x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 # multiply by y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      1b

2:  # reduce ymm0 to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1      # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        # low + high
    vmovhlps %xmm0, %xmm0, %xmm1       # copy upper 64 bits to lower of xmm1
    vaddsd  %xmm1, %xmm0, %xmm0        # add two lanes

    # scalar tail: for ( ; i < n; i++) result += x[i]*y[i]
    cmpq    %rdi, %rcx
    jge     4f

3:  # scalar loop
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      3b

4:
    vzeroupper
    ret
