    .text
    .globl nrm2
    .type  nrm2, @function
nrm2:
    /* rdi = n, rsi = x */
    vpxor      %xmm0, %xmm0, %xmm0        /* clear accumulator */

    movq       %rdi, %rax
    andq       $-4, %rax                  /* rax = n & -4 (largest multiple of 4 <= n) */

    /* Vector loop: process 4 doubles at a time */
    xorq       %rcx, %rcx                 /* i = 0 */
.Lvec:
    cmpq       %rax, %rcx
    jae        .Lreduce
    vmovupd    (%rsi,%rcx,8), %ymm1
    vmulpd     %ymm1, %ymm1, %ymm1
    vaddpd     %ymm1, %ymm0, %ymm0
    addq       $4, %rcx
    jmp        .Lvec

.Lreduce:
    /* reduce ymm0 (4 lanes) into xmm0 low lane */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd     %xmm1, %xmm0, %xmm0
    vunpckhpd  %xmm0, %xmm0, %xmm1
    vaddsd     %xmm1, %xmm0, %xmm0

    /* scalar tail loop */
    movq       %rdi, %rcx                 /* not needed; recompute i = rax */
    movq       %rax, %rcx
.Lscal:
    cmpq       %rdi, %rcx
    jae        .Ldone
    vmovsd     (%rsi,%rcx,8), %xmm1
    vmulsd     %xmm1, %xmm1, %xmm1
    vaddsd     %xmm1, %xmm0, %xmm0
    incq       %rcx
    jmp        .Lscal

.Ldone:
    vsqrt      %xmm0, %xmm0
    vzeroupper
    ret
    .size nrm2, .-nrm2
