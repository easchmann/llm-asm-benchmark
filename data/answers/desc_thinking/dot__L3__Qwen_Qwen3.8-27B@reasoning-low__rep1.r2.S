    .text
    .globl dot

dot:
    # %rdi = n, %rsi = x, %rdx = y
    # Return value in %xmm0

    vxorpd    %ymm0, %ymm0, %ymm0

    # Main loop: 4 doubles per iteration
    movq      %rdi, %rcx
    shrq      $2, %rcx

    testq     %rcx, %rcx
    jz        .Ltail_start

.Lmain:
    vmovapd   (%rsi), %ymm1
    vmulpd    (%rdx), %ymm1, %ymm1
    vaddpd    %ymm1, %ymm0, %ymm0
    addq      $32, %rsi
    addq      $32, %rdx
    decq      %rcx
    jnz       .Lmain

.Ltail_start:
    # Handle remaining 0-3 elements
    movq      %rdi, %rcx
    andq      $3, %rcx

    testq     %rcx, %rcx
    jz        .Lreduce

.Ltail:
    vmovsd    (%rsi), %xmm1
    vmulsd    (%rdx), %xmm1, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0
    addq      $8, %rsi
    addq      $8, %rdx
    decq      %rcx
    jnz       .Ltail

.Lreduce:
    # Horizontal sum of ymm0: [a, b, c, d] -> a+b+c+d
    vextractf128  $1, %ymm0, %xmm1    # xmm1 = [c, d]
    vaddpd        %xmm1, %xmm0, %xmm0 # xmm0 = [a+c, b+d]
    movhlps       %xmm0, %xmm1        # xmm1 = b+d
    vaddsd        %xmm1, %xmm0, %xmm0 # xmm0[0] = a+b+c+d
    vzeroupper
    ret
