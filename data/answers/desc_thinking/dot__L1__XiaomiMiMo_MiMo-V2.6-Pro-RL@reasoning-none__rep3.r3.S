    .globl dot
    .type dot, @function
    .text
    .p2align 4
dot:
    # rdi = n, rsi = x, rdx = y

    vzeroupper

    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

    cmp     $8, %rdi
    jl      .pre4

    .p2align 4
.mloop:
    vmovupd (%rsi),     %ymm4
    vmovupd 32(%rsi),   %ymm5
    vmovupd (%rdx),     %ymm6
    vmovupd 32(%rdx),   %ymm7
    vfmadd231pd %ymm6, %ymm4, %ymm0
    vfmadd231pd %ymm7, %ymm5, %ymm1
    add     $64, %rsi
    add     $64, %rdx
    sub     $8, %rdi
    cmp     $8, %rdi
    jge     .mloop

    vaddpd  %ymm1, %ymm0, %ymm0

.pre4:
    cmp     $4, %rdi
    jl      .fold_ymmx
    vmovupd (%rsi),     %ymm4
    vmovupd (%rdx),     %ymm5
    vfmadd231pd %ymm5, %ymm4, %ymm0
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi

.fold_ymmx:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0

    test    %rdi, %rdi
    jz      .reduce_xmm
    cmp     $2, %rdi
    jl      .one_left

    vmovupd (%rsi), %xmm2
    vmovupd (%rdx), %xmm3
    vfmadd231pd %xmm3, %xmm2, %xmm0
    add     $16, %rsi
    add     $16, %rdx
    sub     $2, %rdi
    test    %rdi, %rdi
    jz      .reduce_xmm

.one_left:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vfmadd231pd %xmm3, %xmm2, %xmm0

.reduce_xmm:
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
