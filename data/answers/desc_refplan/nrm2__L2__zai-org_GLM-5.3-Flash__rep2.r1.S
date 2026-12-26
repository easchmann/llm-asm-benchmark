    .text
    .globl  nrm2
    .type   nrm2, @function
    .p2align 4
nrm2:
    # n in %rdi, x in %rsi; result in xmm0
    movq    %rdi, %rax              # rax = n
    andq    $-4, %rax               # rax = n & -4 (largest multiple of 4 <= n)
    vpxor   %ymm0, %ymm0, %ymm0     # vector accumulator of squares = 0
    xorl    %ecx, %ecx              # rcx = i = 0

    testq   %rax, %rax
    jz      .Lreduce                # n < 4: skip vector loop

.Lvec_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    # load x[i..i+3] (unaligned)
    vmulpd  %ymm1, %ymm1, %ymm1     # square the four elements
    vaddpd  %ymm1, %ymm0, %ymm0     # ymm0 += squares
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvec_loop              # while (i < n & -4)

.Lreduce:
    # Reduce the four lanes of ymm0 into the low lane of xmm0.
    # Done with explicit adds (no vhaddpd lane-order ambiguity).
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = (a2, a3)
    vaddpd  %xmm0, %xmm2, %xmm2     # xmm2 = (a0+a2, a1+a3)
    vpermilpd $1, %xmm2, %xmm1      # xmm1 = (a1+a3, _) ; low = high of xmm2
    vaddsd  %xmm1, %xmm2, %xmm2     # xmm2 low = (a0+a2)+(a1+a3) = total
    vmovapd %xmm2, %xmm0            # accumulator into xmm0

    # Scalar tail: while (i < n) acc += x[i]*x[i]
    xorl    %ecx, %ecx
.Ltail_loop:
    cmpq    %rdi, %rcx
    jae     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1    # x[i]
    vmulsd  %xmm1, %xmm1, %xmm1     # x[i]*x[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # acc += square
    incq    %rcx
    jmp     .Ltail_loop

.Ldone:
    vsqrtss %xmm0, %xmm0, %xmm0     # result = sqrt(acc)
    vzeroupper
    ret

    .size   nrm2, .-nrm2
