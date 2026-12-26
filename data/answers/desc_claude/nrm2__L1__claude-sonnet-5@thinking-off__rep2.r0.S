.globl nrm2
.type nrm2,@function

nrm2:
    /* rdi = n, rsi = x */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    xorq %rax, %rax

    cmpq $8, %rdi
    jb .Ltail_setup

    movq %rdi, %rcx
    andq $-8, %rcx          /* rcx = n rounded down to multiple of 8 */

.Lloop8:
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd 32(%rsi,%rax,8), %ymm3
    vmulpd %ymm2, %ymm2, %ymm2
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1
    addq $8, %rax
    cmpq %rcx, %rax
    jb .Lloop8

    vaddpd %ymm1, %ymm0, %ymm0

.Ltail_setup:
    /* horizontal sum of ymm0 into xmm0 scalar accumulator in xmm1 */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* xmm0 low double now holds partial sum */

.Ltail_loop:
    cmpq %rdi, %rax
    jae .Ldone

    vmovsd (%rsi,%rax,8), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0
    incq %rax
    jmp .Ltail_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
