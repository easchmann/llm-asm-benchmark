        .text
        .globl  dot
        .type   dot, @function
dot:
        # Four independent vector accumulators.
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        # Process 16 doubles per iteration.
        movq    %rdi, %rcx
        shrq    $4, %rcx
        jz      .Ltail_vectors

        .p2align 4
.Lloop16:
        vmovupd 0(%rsi), %ymm4
        vmulpd  0(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%rsi), %ymm4
        vmulpd  32(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%rsi), %ymm4
        vmulpd  64(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%rsi), %ymm4
        vmulpd  96(%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %rdx
        decq    %rcx
        jnz     .Lloop16

.Ltail_vectors:
        # Process the remaining complete groups of four doubles.
        movq    %rdi, %rcx
        andq    $15, %rcx
        shrq    $2, %rcx
        jz      .Lreduce

.Lloop4:
        vmovupd (%rsi), %ymm4
        vmulpd  (%rdx), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lloop4

.Lreduce:
        # Combine the accumulators, then horizontally reduce four lanes.
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        # Process the final zero to three doubles.
        andq    $3, %rdi
        jz      .Ldone

.Lscalar_tail:
        vmovsd  (%rsi), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jnz     .Lscalar_tail

.Ldone:
        vzeroupper
        ret
        .size   dot, .-dot

        .section .note.GNU-stack,"",@progbits
