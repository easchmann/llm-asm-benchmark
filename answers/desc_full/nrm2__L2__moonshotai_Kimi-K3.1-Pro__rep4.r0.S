    .text
    .globl nrm2
    .type nrm2, @function
    .p2align 4
nrm2:
    # rdi = n, rsi = x
    # Four vector accumulators, processing 16 doubles per iteration.
    vxorpd      %ymm0, %ymm0, %ymm0
    vxorpd      %ymm1, %ymm1, %ymm1
    vxorpd      %ymm2, %ymm2, %ymm2
    vxorpd      %ymm3, %ymm3, %ymm3

    movq        %rdi, %rcx
    cmpq        $16, %rcx
    jb          .Ltry_vectors

    .p2align 4
.Lloop_16:
    vmovupd       0(%rsi), %ymm4
    vmulpd        %ymm4, %ymm4, %ymm4
    vaddpd        %ymm4, %ymm0, %ymm0

    vmovupd      32(%rsi), %ymm4
    vmulpd        %ymm4, %ymm4, %ymm4
    vaddpd        %ymm4, %ymm1, %ymm1

    vmovupd      64(%rsi), %ymm4
    vmulpd        %ymm4, %ymm4, %ymm4
    vaddpd        %ymm4, %ymm2, %ymm2

    vmovupd      96(%rsi), %ymm4
    vmulpd        %ymm4, %ymm4, %ymm4
    vaddpd        %ymm4, %ymm3, %ymm3

    addq        $128, %rsi
    subq        $16, %rcx
    cmpq        $16, %rcx
    jae         .Lloop_16

.Ltry_vectors:
    cmpq        $4, %rcx
    jb          .Lreduce

    .p2align 4
.Lloop_4:
    vmovupd     (%rsi), %ymm4
    vmulpd      %ymm4, %ymm4, %ymm4
    vaddpd      %ymm4, %ymm0, %ymm0

    addq        $32, %rsi
    subq        $4, %rcx
    cmpq        $4, %rcx
    jae         .Lloop_4

.Lreduce:
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm2, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm0, %ymm0

    # Add the upper and lower 128-bit halves.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0

    # Horizontal sum of the remaining two doubles.
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    # At most three scalar elements remain.
    testq       %rcx, %rcx
    jz          .Lfinish

.Lscalar_tail:
    vmovsd      (%rsi), %xmm1
    vmulsd      %xmm1, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    addq        $8, %rsi
    decq        %rcx
    jnz         .Lscalar_tail

.Lfinish:
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
