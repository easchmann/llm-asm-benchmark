    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Replicate a throughout YMM0 while retaining a in the low lane
    # of XMM0 for scalar cleanup.
    vunpcklpd   %xmm0, %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    cmpq        $4, %rdi
    jb          .Lcleanup

    .p2align 4
.Lvector_loop:
    vmovupd     (%rsi), %ymm1
    vmovupd     (%rdx), %ymm2
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      %ymm2, %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx)

    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %rdi
    cmpq        $4, %rdi
    jae         .Lvector_loop

.Lcleanup:
    testq       %rdi, %rdi
    je          .Ldone

.Lscalar_loop:
    vmovsd      (%rsi), %xmm1
    vmovsd      (%rdx), %xmm2
    vmulsd      %xmm0, %xmm1, %xmm1
    vaddsd      %xmm2, %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx)

    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi
    jne         .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy

    .section .note.GNU-stack,"",@progbits
