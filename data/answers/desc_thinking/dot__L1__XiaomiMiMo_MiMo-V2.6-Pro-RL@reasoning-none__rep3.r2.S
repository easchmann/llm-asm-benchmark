    .globl dot
    .type dot, @function
    .text
    .p2align 4
dot:
    # Arguments:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)

    vzeroupper

    vpxor   %ymm0, %ymm0, %ymm0        # Accumulator A
    vpxor   %ymm1, %ymm1, %ymm1        # Accumulator B

    cmp     $8, %rdi
    jl      .less_than_8

.p2align 4
main_loop:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmovupd (%rdx), %ymm4
    vmovupd 32(%rdx), %ymm5

    vfmadd231pd %ymm4, %ymm2, %ymm0
    vfmadd231pd %ymm5, %ymm3, %ymm1

    add     $64, %rsi
    add     $64, %rdx
    sub     $8, %rdi
    cmp     $8, %rdi
    jge     main_loop

.less_than_8:
    test    %rdi, %rdi
    jz      .reduce

    cmp     $4, %rdi
    jl      .less_than_4
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rdi

.less_than_4:
    test    %rdi, %rdi
    jz      .reduce

.tail:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vfmadd231pd %xmm3, %xmm2, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rdi
    jnz     .tail

.reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    vunpcklpd %xmm1, %xmm1, %xmm2
    vunpckhpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm0

    vzeroupper
    ret
