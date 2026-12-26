    .text
    .globl  dot
    .type   dot, @function
dot:
    /* System V ABI: n in %rdi, x in %rsi, y in %rdx, result in %xmm0 */
    vxorpd  %ymm0, %ymm0, %ymm0        /* accumulator A: 4 doubles */
    vxorpd  %ymm1, %ymm1, %ymm1        /* accumulator B: 4 doubles */

    movq    %rdi, %rcx                 /* remaining elements */

    /* ---- 8 elements per iteration ---- */
    cmpq    $8, %rcx
    jl      .Lrest4

.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdx), %ymm5
    vmulpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %rcx
    cmpq    $8, %rcx
    jge     .Lloop8

    /* ---- 4 elements at a time ---- */
.Lrest4:
    cmpq    $4, %rcx
    jl      .Ltail
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx

    /* ---- scalar tail (0..3 elements) ---- */
.Ltail:
    vxorpd  %xmm6, %xmm6, %xmm6
    testq   %rcx, %rcx
    jle     .Lreduce

.Ltailloop:
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm6, %xmm6
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltailloop

    /* ---- horizontal reduction ---- */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2      /* high half of A */
    vaddpd  %xmm2, %xmm0, %xmm0        /* 2 partial sums */
    vextractf128 $1, %ymm1, %xmm3      /* high half of B */
    vaddpd  %xmm3, %xmm1, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0        /* 2 partial sums */
    vunpckhpd %xmm0, %xmm0, %xmm2      /* lane 1 -> lane 0 */
    vaddsd  %xmm2, %xmm0, %xmm0        /* full vector sum */
    vaddsd  %xmm6, %xmm0, %xmm0        /* plus scalar tail */

    vzeroupper
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
