.globl dot
.text
.p2align 4
dot:
    /* rdi = n, rsi = x, rdx = y */
    xorpd   %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1

    cmp     $4, %rdi
    jl      .Ltail_setup

    mov     %rdi, %rcx
    shr     $2, %rcx          /* rcx = n / 4 */

.Lvec_loop:
    vmovupd (%rsi), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    movapd  %xmm1, %xmm0

    mov     %rdi, %rax
    and     $3, %rax
    mov     %rax, %rdi

.Ltail_setup:
    test    %rdi, %rdi
    jz      .Ldone

.Ltail_loop:
    movsd   (%rsi), %xmm2
    movsd   (%rdx), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .Ltail_loop

.Ldone:
    /* horizontal add within xmm0 (sum of two doubles) */
    haddpd  %xmm0, %xmm0
    vzeroupper
    ret
