.text
.globl dot
.type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0       # vector accumulator

    movq    %rdi, %rcx
    andq    $3, %rdi                  # number of scalar tail elements
    shrq    $2, %rcx                  # number of four-element blocks
    jz      .Lreduce

.p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lreduce:
    # Horizontally sum the four vector lanes.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %rdi, %rdi
    jz      .Ldone

.p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size dot, .-dot

.section .note.GNU-stack,"",@progbits
