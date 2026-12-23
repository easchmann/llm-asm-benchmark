    .globl dot
    .type dot, @function
    .size dot, . - dot

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator = 0

    # Main loop: process 4 doubles at a time
    cmpq    $4, %rdi
    jb      .Ltail

    .align 4
.Lloop:
    vmovupd (%rsi), %ymm1             # ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2             # ymm2 = y[i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1      # ymm1 = x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0      # ymm0 += products
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lloop

.Ltail:
    # Handle remaining 0–3 elements (scalar)
    testq   %rdi, %rdi
    jz      .Lhsum

.Ltail_loop:
    movsd   (%rsi), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

.Lhsum:
    # Horizontal sum: ymm0 = [a, b, c, d] -> a+b+c+d in xmm0
    vpshufd $0x39, %ymm0, %ymm1      # ymm1 = [b, a, d, c]
    vaddpd  %ymm1, %ymm0, %ymm0      # ymm0 = [a+b, a+b, c+d, c+d]
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c+d, c+d]
    vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a+b+c+d, ...]

    vzeroupper
    ret
