    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    # rax = nvec = n rounded down to a multiple of four
    movq    %rdi, %rax
    andq    $-4, %rax

    # rdx = end pointer for the four-element vector loop
    leaq    (%rsi,%rax,8), %rdx

    vxorpd  %ymm0, %ymm0, %ymm0

    cmpq    %rdx, %rsi
    je      .Lreduce

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    cmpq    %rdx, %rsi
    jne     .Lvector_loop

.Lreduce:
    # Add the upper two accumulator lanes to the lower two.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    # Add the remaining two doubles, leaving their sum in xmm0[63:0].
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Process the remaining zero to three elements.
    movq    %rdi, %rcx
    subq    %rax, %rcx
    jz      .Lsqrt

.Ltail_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    addq    $8, %rsi
    decq    %rcx
    jnz     .Ltail_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
