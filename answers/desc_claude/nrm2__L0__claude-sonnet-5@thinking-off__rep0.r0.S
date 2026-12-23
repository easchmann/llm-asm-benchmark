.globl nrm2
.type nrm2,@function

nrm2:
    xorpd %xmm0, %xmm0          /* scalar accumulator */
    vxorpd %ymm1, %ymm1, %ymm1  /* vector accumulator */
    xorq %rax, %rax             /* index i */

    movq %rsi, %r8
    movq %rdi, %rcx
    andq $~3, %rcx               /* n rounded down to multiple of 4 */

.Lvec_loop:
    cmpq %rcx, %rax
    jge .Lvec_done
    vmovupd (%r8,%rax,8), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rax
    jmp .Lvec_loop

.Lvec_done:
    /* horizontal sum of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

.Lscalar_loop:
    cmpq %rdi, %rax
    jge .Ldone
    movsd (%r8,%rax,8), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm0
    incq %rax
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    sqrtsd %xmm0, %xmm0
    ret

.size nrm2,.-nrm2
