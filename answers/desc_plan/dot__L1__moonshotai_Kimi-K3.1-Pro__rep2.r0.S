    .text
    .globl dot
    .type dot, @function
dot:
    # q = n / 4, r = n % 4
    movq    %rdi, %rax
    shrq    $2, %rax
    movq    %rdi, %rcx
    andq    $3, %rcx

    # Four vector partial sums, initially zero.
    vxorpd  %ymm0, %ymm0, %ymm0

    testq   %rax, %rax
    je      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rax
    jne     .Lvector_loop

.Lreduce:
    # Add the upper two lanes to the lower two, then add those two sums.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    testq   %rcx, %rcx
    je      .Ldone

    .p2align 4
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot

    .section .note.GNU-stack,"",@progbits
