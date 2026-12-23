    .text
    .globl dot
    .type dot, @function
dot:
    # n in rdi, x in rsi, y in rdx
    # result returned in xmm0

    # Compute vector-loop bound: rax = n & ~3
    movq    %rdi, %rax
    andq    $-4, %rax

    # Vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # Index for vector loop
    xorl    %ecx, %ecx
    testq   %rax, %rax
    jz      .Lscalar

    # Vector loop: 4 elements at a time
.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector

    # Reduce vector accumulator to scalar
    # ymm0 = [ymm0[3], ymm0[2], ymm0[1], ymm0[0]]
    # Step 1: upper half into xmm1, add to lower
    vextractf128 $0x01, %ymm0, %xmm1      # xmm1 = high 128 bits = [ymm0[3], ymm0[2]]
    vaddpd  %xmm1, %xmm0, %xmm0           # xmm0 = [ymm0[0]+ymm0[2], ymm0[1]+ymm0[3]]
    # Now xmm0 = [sum_even, sum_odd]
    # Step 2: add the two remaining lanes
    vmovhlps %xmm0, %xmm0, %xmm1          # xmm1 = high qword = sum_odd
    vaddsd  %xmm1, %xmm0, %xmm0           # xmm0[0] = sum_even + sum_odd

    # Scalar loop for remaining elements
.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
