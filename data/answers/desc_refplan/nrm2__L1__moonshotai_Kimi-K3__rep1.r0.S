    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    # rdi = n, rsi = x ; result returned in xmm0
    vxorpd  %ymm0, %ymm0, %ymm0       # ymm0 = 0.0 (vector accumulator)
    movq    %rdi, %rax
    andq    $-4, %rax                 # rax = n & -4 (highest multiple of 4 <= n)
    xorq    %rcx, %rcx                # i = 0

    # ---- vector loop: 4 doubles per iteration ----
.loop4:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1      # load x[i..i+3] (unaligned ok)
    vmulpd  %ymm1, %ymm1, %ymm1       # square each lane
    vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
    addq    $4, %rcx
    jmp     .loop4

    # ---- reduce 4 lanes of ymm0 into low lane of xmm0 ----
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0       # lane0 += lane2, lane1 += lane3
    vunpckhpd %xmm0, %xmm0, %xmm1     # xmm1 low lane = xmm0 high lane
    vaddsd  %xmm1, %xmm0, %xmm0       # lane0 += lane1 -> total in low lane

    # ---- scalar loop: remaining n & 3 elements ----
.loop1:
    cmpq    %rdi, %rcx
    jge     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1      # load x[i]
    vmulsd  %xmm1, %xmm1, %xmm1       # square
    vaddsd  %xmm1, %xmm0, %xmm0       # accumulate
    addq    $1, %rcx
    jmp     .loop1

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0       # sqrt(s)
    vzeroupper
    ret
    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
