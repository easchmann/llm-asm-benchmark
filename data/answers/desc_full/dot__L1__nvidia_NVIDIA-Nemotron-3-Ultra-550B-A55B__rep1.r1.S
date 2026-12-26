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

    // Single accumulator (YMM0) for 4 doubles
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %rdi, %rcx
    shrq    $2, %rcx            // n / 4 (each iteration processes 4 doubles)
    je      .Lrem_scalar

.Lloop4:
    // Load 4 doubles from x and y
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2

    // Multiply and accumulate: ymm0 += ymm1 * ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi           // 4 * 8 bytes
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
    // ymm0 = [a, b, c, d]
    vextractf128 $1, %ymm0, %xmm1   // xmm1 = [c, d]
    vaddpd  %xmm1, %xmm0, %xmm0     // xmm0 = [a+c, b+d]
    vhaddpd %xmm0, %xmm0, %xmm0     // xmm0 = [a+b+c+d, a+b+c+d]
    // Result in low 64 bits of xmm0

    vzeroupper
    ret

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size dot, .-dot
