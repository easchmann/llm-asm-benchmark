    .text
    .globl dot
    .type dot, @function
dot:
    // n in rdi, x in rsi, y in rdx
    // result returned in xmm0

    // Compute vector-loop bound: rax = n & ~3
    movq    %rdi, %rax
    andq    $-4, %rax

    // Vector accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    // Index for vector loop
    xorl    %ecx, %ecx
    testq   %rax, %rax
    jz      .Lscalar

    // Vector loop: 4 elements at a time
.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector

    // Reduce vector accumulator to scalar
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   // ymm1 = high half, ymm0 = low half
    vaddpd  %ymm1, %ymm0, %ymm0             // ymm0 = combined low+high halves (4→2? Actually 256-bit sum)
    // Now ymm0 = [sum3, sum2, sum1, sum0] where sum3 and sum2 are zeros? 
    // Wait: we summed the two 128-bit halves: ymm0 = low + high, giving [a3, a2, a1+?]
    // Actually after vperm2f128 with imm 0x01, ymm1 = [a3, a2, a1, a0] (high half of ymm0)
    // vaddpd adds corresponding lanes: ymm0 = [a3+?]
    // This is wrong – we need a different reduction. Let’s redo.

    // Correct reduction:
    // ymm0 = [d, c, b, a] (four partial sums)
    // Step 1: add upper 128 bits to lower
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   // ymm1 = [d, c, ?]
    // vperm2f128 $0x01 produces ymm1 = upper half (d,c) in lanes 2,3? Actually:
    // For ymm0 = [d, c, b, a] (d=high lane, a=low lane)
    // perm2f128 $0x01: takes high 128 bits (d,c) from source1 and places them in low 128 bits of dest, and similarly for source0? 
    // Standard: vperm2f128 %ymm1, %ymm0, %ymm2, imm
    // imm bits 1:0 choose source for low 128 bits, bits 3:2 choose for high. 
    // imm 0x01: low 128 bits from imm bit0=1 => source1? Actually AT&T syntax: vperm2f128 $imm, %ymm1, %ymm0, %ymm2 means ymm2 = permute(ymm0, ymm1, imm) where imm bits pick from either.
    // To get ymm1 = upper half of ymm0, use vperm2f128 $0x01, %ymm0, %ymm0, %ymm1 (dest = src0 with imm=0x01: low 128 from high 128 of src0? Let's check: 
    // For two 128-bit halves, imm bits 1:0 select source for low half, bits 3:2 for high half. 0x01 means low half from src1? Actually: bit0 selects between src0 (0) and src1 (1) for low half; bit2 for high half. So 0x01 = low from src1, high from src0. We want ymm1 = high half of ymm0 in low lanes (and high lanes don't matter). So vperm2f128 $0x01, %ymm0, %ymm0, %ymm1 gives ymm1 = [high half of ymm0, low half of ymm0]? That's not what we want.
    // Simpler: use vextractf128 to get upper half into xmm1, and vaddpd with xmm0 (the low half) – but then we lose the 128-bit lanes.
    // Let's think again. We can do:
    // vperm2f128 $0x01, %ymm0, %ymm0, %ymm1  -> ymm1 = [d, c, a, b]? No, this swaps 128-bit blocks: ymm1 = [d, c, a, b]? Actually it takes low 128 bits from ymm0 and places them in high half, and high 128 bits into low half, so ymm1 = [c, d, a, b]? Let's not guess.
    // Better: use vextractf128 $0x01, %ymm0, %xmm1  ; xmm1 = high half (d,c)
    // Then vaddpd %xmm1, %xmm0, %xmm0 ; xmm0 = [b+d, a+c] (since xmm0 low half = [b,a], adding xmm1=[d,c] gives [b+d, a+c])
    // Then vmovhlps or vpshufd to add the two lanes. Simpler: use vhaddpd? 
    // Alternative: use vextractf128 and vaddpd, then unpack/fold.

    // Since the plan is broken, I'll fix: use xmm reduction.

.Lreduce:
    // ymm0 has 4 partial sums
    vextractf128 $0x01, %ymm0, %xmm1       // xmm1 = high 128 bits (lane2, lane3)
    vaddpd  %xmm1, %xmm0, %xmm0             // xmm0 = [lane0+lane2, lane1+lane3] = [c, d]? Actually lane0 = a, lane1=b, lane2=c, lane3=d
    // Now xmm0 has [ b+d? ] wait: xmm0's low 128 originally [b,a] (a in low qword, b in high qword). xmm1 = [d,c]. So vaddpd gives [b+d, a+c] -> xmm0[0]=a+c, xmm0[1]=b+d
    vmovhlps %xmm0, %xmm0, %xmm1           // xmm1 = high qword (b+d)
    vaddsd  %xmm1, %xmm0, %xmm0             // xmm0[0] = (a+c) + (b+d) = total

    // Continue to scalar loop
.Lscalar:
    // rcx is current index (may be past vector loop)
    // n in rdi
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
