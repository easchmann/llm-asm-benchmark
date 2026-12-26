.globl nrm2
.type nrm2,@function

nrm2:
    /* rdi = n, rsi = x */
    vxorpd  %ymm0, %ymm0, %ymm0    /* accumulator 0 */
    vxorpd  %ymm1, %ymm1, %ymm1    /* accumulator 1 */

    xor     %rax, %rax             /* index */
    mov     %rdi, %rcx
    shr     $3, %rcx                /* number of 8-element chunks */
    test    %rcx, %rcx
    jz      .Ltail_setup

.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vfmadd231pd %ymm2, %ymm2, %ymm0
    vfmadd231pd %ymm3, %ymm3, %ymm1
    add     $8, %rax
    dec     %rcx
    jnz     .Lloop8

.Ltail_setup:
    vaddpd  %ymm1, %ymm0, %ymm0
    /* horizontal sum of ymm0 -> scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Lscalar_loop:
    cmp     %rax, %rdi
    je      .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vfmadd231sd %xmm2, %xmm2, %xmm0
    inc     %rax
    jmp     .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2,.-nrm2
