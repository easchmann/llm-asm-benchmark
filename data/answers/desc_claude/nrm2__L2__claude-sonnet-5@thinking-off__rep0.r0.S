.globl nrm2
.type nrm2,@function

nrm2:
    /* rdi = n, rsi = x */
    vxorpd  %ymm0, %ymm0, %ymm0      /* accumulator 0 */
    vxorpd  %ymm1, %ymm1, %ymm1      /* accumulator 1 */

    xorq    %rcx, %rcx               /* index */
    movq    %rdi, %rax
    cmpq    $8, %rax
    jl      .Ltail_setup

    /* process 8 doubles per iteration */
    movq    %rax, %rdx
    andq    $-8, %rdx                /* rdx = n rounded down to multiple of 8 */

.Lloop8:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd 32(%rsi,%rcx,8), %ymm3
    vfmadd231pd %ymm2, %ymm2, %ymm0
    vfmadd231pd %ymm3, %ymm3, %ymm1
    addq    $8, %rcx
    cmpq    %rdx, %rcx
    jl      .Lloop8

.Ltail_setup:
    /* combine ymm0 and ymm1 */
    vaddpd  %ymm1, %ymm0, %ymm0

.Ltail_loop:
    cmpq    %rax, %rcx
    jge     .Lreduce
    vmovsd  (%rsi,%rcx,8), %xmm2
    vfmadd231sd %xmm2, %xmm2, %xmm0
    incq    %rcx
    jmp     .Ltail_loop

.Lreduce:
    /* horizontal sum of ymm0 (4 doubles) into xmm0 scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

.size nrm2, .-nrm2
