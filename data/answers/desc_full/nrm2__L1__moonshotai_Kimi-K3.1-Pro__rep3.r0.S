.text
.globl nrm2
.type nrm2, @function
nrm2:
    # rdi = n, rsi = x
    vxorpd  %xmm0, %xmm0, %xmm0       # s = 0

    cmpq    $4, %rdi
    jb      .Ltail_test

    # Accumulate four elements at a time.
    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lvector_loop

    # Reduce the four vector lanes to one scalar sum.
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail_test:
    testq   %rdi, %rdi
    jz      .Lsquare_root

    # Handle the remaining one to three elements (or n < 4).
    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lsquare_root:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
