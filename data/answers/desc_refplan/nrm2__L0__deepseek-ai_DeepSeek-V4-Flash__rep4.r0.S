    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    # vectorized sum of squares, then scalar tail and sqrt

    xor    %eax, %eax              # clear upper 32 bits of rax
    mov    %edi, %edi              # zero extend n into rdi (n is 64-bit, but safe)
    mov    %rdi, %rax              # rax = n
    and    $-4, %rax               # rax = n & ~3 (multiple of 4)

    vxorpd %ymm0, %ymm0, %ymm0     # ymm0 = 0.0

    test   %rax, %rax
    jz     .Lscalar

    xor    %ecx, %ecx              # i = 0
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1   # load 4 doubles
    vmulpd  %ymm1, %ymm1, %ymm1    # square
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    add     $4, %ecx
    cmp     %rax, %rcx
    jl      .Lvector_loop

    # horizontal reduce ymm0 to xmm0 low lane
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # add lower and upper
    vpermilpd $0b01, %xmm0, %xmm1  # swap lanes
    vaddsd  %xmm1, %xmm0, %xmm0    # low = lane0+lane1+... (one more step)

    # Also need to add the remaining two lanes? The above only did 128+128 reduction,
    # we still have 4 lanes total. Let's redo carefully:
    # Actually the above is correct for 2x128? Wait: ymm0 has 4 doubles: [d3,d2,d1,d0]
    # vextractf128 -> high 128 = [d3,d2]; vaddpd with low 128 [d1,d0] -> [d3+d1, d2+d0] in xmm0
    # vpermilpd swap -> [d2+d0, d3+d1]; vaddsd adds lower 64 only, so we get (d3+d1)+(d2+d0) — that's fine.
    # Actually vaddsd adds only the low 64 bits; that's correct for final scalar.

.Lscalar:
    cmp    %rax, %rdi
    jle    .Lsqrt                 # if i >= n, done
    # keep i in rcx, it's still at the last vector index (or 0 if no vector)
.Lscalar_loop:
    movsd  (%rsi,%rcx,8), %xmm1
    mulsd  %xmm1, %xmm1
    addsd  %xmm1, %xmm0
    inc    %rcx
    cmp    %rdi, %rcx
    jl     .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   # sqrt of low lane
    vzeroupper
    ret
    .size nrm2, .-nrm2
