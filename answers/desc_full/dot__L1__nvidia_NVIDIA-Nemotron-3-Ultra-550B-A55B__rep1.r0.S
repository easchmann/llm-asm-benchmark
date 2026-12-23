.section .text
.globl dot
.type dot, @function
dot:
    // Arguments:
    //   %rdi = n (long)
    //   %rsi = x (const double *)
    //   %rdx = y (const double *)
    // Returns:
    //   %xmm0 = sum (double)

    testq   %rdi, %rdi
    jle     .Lzero

    // Four accumulators to hide FMA latency (5 cycles on Haswell/Skylake)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rcx
    shrq    $4, %rcx            // n / 16 (each iteration processes 16 doubles)
    je      .Lrem_ymm

.Lloop16:
    // Load 16 doubles (4 YMM registers) from x
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    // Fused Multiply-Add: acc += x * y
    vfmadd231pd (%rdx), %ymm4, %ymm0
    vfmadd231pd 32(%rdx), %ymm5, %ymm1
    vfmadd231pd 64(%rdx), %ymm6, %ymm2
    vfmadd231pd 96(%rdx), %ymm7, %ymm3

    addq    $128, %rsi          // 16 * 8 bytes
    addq    $128, %rdx
    decq    %rcx
    jne     .Lloop16

.Lrem_ymm:
    // Reduce 4 accumulators into ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    // Remainder: process in chunks of 4 doubles (YMM)
    movq    %rdi, %rcx
    andq    $15, %rcx           // n % 16
    shrq    $2, %rcx            // / 4
    je      .Lrem_scalar

.Lloop4:
    vmovupd (%rsi), %ymm4
    vfmadd231pd (%rdx), %ymm4, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jne     .Lloop4

.Lrem_scalar:
    // Remainder: process 0-3 doubles (scalar)
    movq    %rdi, %rcx
    andq    $3, %rcx            // n % 4
    je      .Lhsum

.Lloop1:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0 // xmm0 is low qword of ymm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Lloop1

.Lhsum:
    // Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1   // high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0     // add high to low
    vhaddpd %xmm0, %xmm0, %xmm0     // hadd adjacent pairs
    // Result in low 64 bits of xmm0

    vzeroupper
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size dot, .-dot
