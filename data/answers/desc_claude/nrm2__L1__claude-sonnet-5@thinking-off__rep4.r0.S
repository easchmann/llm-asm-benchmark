.globl nrm2
.type nrm2,@function

nrm2:
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    xor     %rax, %rax

    mov     %rdi, %rcx
    shr     $3, %rcx          /* number of 8-element chunks */
    test    %rcx, %rcx
    jz      .L_tail_setup

.L_main_loop:
    vmovupd (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1

    add     $8, %rax
    dec     %rcx
    jnz     .L_main_loop

.L_tail_setup:
    /* combine ymm0 and ymm1 into xmm0 sum */
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    /* now xmm0 holds 2 partial sums, reduce further later */

    mov     %rdi, %rcx
    and     $7, %rcx          /* remaining elements */
    test    %rcx, %rcx
    jz      .L_reduce

.L_tail_loop:
    movsd   (%rsi,%rax,8), %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm1       /* reuse xmm1 as scalar accumulator */
    inc     %rax
    dec     %rcx
    jnz     .L_tail_loop

    jmp     .L_reduce2

.L_reduce:
    xorpd   %xmm1, %xmm1

.L_reduce2:
    /* reduce xmm0 (2 doubles) horizontally, add scalar tail in xmm1 */
    movapd  %xmm0, %xmm2
    unpckhpd %xmm0, %xmm2      /* xmm2 = high double of xmm0 broadcasted low */
    addsd   %xmm2, %xmm0
    addsd   %xmm1, %xmm0

    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
