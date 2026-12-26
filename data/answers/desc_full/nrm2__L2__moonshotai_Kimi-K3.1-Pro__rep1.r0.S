.text
.globl nrm2
.type nrm2, @function
.p2align 4
nrm2:
    # Arguments: n in %rdi, x in %rsi.
    # Accumulate four independent vector sums, sixteen elements per iteration.
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rdi, %rax              # Preserve n for tail calculations.
    movq    %rdi, %rcx
    shrq    $4, %rcx                # Number of sixteen-element blocks.
    jz      .Lcombine

.p2align 4
.Lloop16:
    vmovupd   0(%rsi), %ymm4
    vmovupd  32(%rsi), %ymm5
    vmovupd  64(%rsi), %ymm6
    vmovupd  96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    decq    %rcx
    jnz     .Lloop16

.Lcombine:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Process complete groups of four elements left after the main loop.
    movl    %eax, %ecx
    andl    $15, %ecx
    shrl    $2, %ecx
    jz      .Lreduce

.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    decl    %ecx
    jnz     .Lloop4

.Lreduce:
    # Reduce four vector lanes to one scalar sum.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Process the final zero to three elements.
    andl    $3, %eax
    jz      .Lsqrt

.Lscalar:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rsi
    decl    %eax
    jnz     .Lscalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
