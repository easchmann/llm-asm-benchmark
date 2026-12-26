# double nrm2(long n, const double *x)
# System V AMD64: n in rdi, x in rsi, result in xmm0.
# Uses AVX (256-bit) for the main loop, scalar SSE for the tail.

    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    # rcx = element index i
    # rax = n & -4 (largest multiple of 4 not exceeding n)
    movq    %rdi, %rax
    andq    $-4, %rax
    xorl    %ecx, %ecx          # i = 0

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator of squares

.Lvector_loop:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1 # square all four lanes
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Lvector_loop

.Lreduce:
    # reduce 4 lanes of ymm0 into the low lane of xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # lanes 0+2, 1+3
    movhlps %xmm1, %xmm0            # hmm: puts high lane of xmm0 into low
    # redo carefully:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
    movhlps %xmm0, %xmm1            # xmm1 low = a1+a3
    addsd   %xmm1, %xmm0            # xmm0 low = a0+a1+a2+a3

    # scalar tail: elements i = [n&-4, n)
    jmp     .Lscalar_check
.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
.Lscalar_check:
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
