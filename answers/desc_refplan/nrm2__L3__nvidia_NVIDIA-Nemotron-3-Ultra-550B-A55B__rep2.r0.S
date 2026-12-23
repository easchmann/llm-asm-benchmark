.globl nrm2
.type nrm2,@function
nrm2:
    # rdi = n, rsi = x
    # Return in xmm0
    vxorpd  %ymm0, %ymm0, %ymm0        # clear vector accumulator

    mov     %rdi, %rax                 # rax = n
    and     $~3, %rax                  # rax = n & -4 (multiple of 4)
    test    %rax, %rax
    je      .Lscalar                   # if n < 4, skip vector loop

    xor     %rcx, %rcx                 # rcx = i = 0

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1       # load 4 doubles from x + i*8
    vmulpd  %ymm1, %ymm1, %ymm1        # square
    vaddpd  %ymm1, %ymm0, %ymm0        # accumulate
    add     $4, %rcx                   # i += 4
    cmp     %rax, %rcx
    jne     .Lvector

.Lscalar:
    # reduce ymm0 to xmm0
    vextractf128 $1, %ymm0, %xmm1      # upper 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0        # add upper to lower
    vhaddpd %xmm0, %xmm0, %xmm0        # horizontal add (xmm0[0] += xmm0[1])

    # scalar tail loop
    cmp     %rdi, %rax
    je      .Lsqrt
    mov     %rax, %rcx                 # rcx = i = rax
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1       # load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1        # square
    vaddsd  %xmm1, %xmm0, %xmm0        # accumulate
    inc     %rcx
    cmp     %rdi, %rcx
    jne     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0        # sqrt of low lane
    vzeroupper                         # clean upper ymm state
    ret
