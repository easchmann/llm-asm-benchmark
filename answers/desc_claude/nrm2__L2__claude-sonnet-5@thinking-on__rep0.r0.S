    .text
    .globl nrm2
    .type nrm2,@function
nrm2:
    /* rdi = n, rsi = x
       returns double in xmm0 */

    vxorpd  %ymm0, %ymm0, %ymm0     /* vector sum-of-squares accumulator */
    vxorpd  %xmm1, %xmm1, %xmm1     /* scalar sum-of-squares accumulator */
    xor     %rax, %rax              /* i = 0 */

    mov     %rdi, %rcx
    shr     $2, %rcx                /* number of 4-wide chunks */
    test    %rcx, %rcx
    jz      .Lreduce

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    dec     %rcx
    jnz     .Lvec_loop

.Lreduce:
    /* horizontal-sum ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vzeroupper

.Lscalar_loop:
    cmp     %rdi, %rax
    jge     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
