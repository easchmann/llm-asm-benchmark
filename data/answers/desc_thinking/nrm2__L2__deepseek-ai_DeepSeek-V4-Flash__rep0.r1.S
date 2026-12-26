/* nrm2: compute Euclidean norm of a vector */
.globl nrm2
nrm2:
    pushq %rbp
    movq %rsp, %rbp

    vxorpd %ymm0, %ymm0, %ymm0   /* ymm0 = 0.0, accumulator for main loop */
    vxorpd %xmm1, %xmm1, %xmm1   /* scalar accumulator for remainder */

    movq %rsi, %rax              /* pointer to x */
    movq %rdi, %rcx              /* n */
    movq %rcx, %rdx
    shrq $2, %rdx                /* number of full 4-wide chunks */
    testq %rdx, %rdx
    jz .Lremainder

    .Lloop4:
        vmovupd (%rax), %ymm2
        vmulpd %ymm2, %ymm2, %ymm2
        vaddpd %ymm2, %ymm0, %ymm0
        addq $32, %rax
        decq %rdx
        jnz .Lloop4

    /* horizontal sum of ymm0 -> scalar */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovapd %xmm0, %xmm1          /* save the sum in xmm1 */

.Lremainder:
    movq %rdi, %rcx
    andq $3, %rcx                /* remainder count */
    testq %rcx, %rcx
    jz .Ldone

    vxorpd %xmm0, %xmm0, %xmm0   /* scalar sum for remainder */
    .Lloop1:
        movsd (%rax), %xmm2
        vmulsd %xmm2, %xmm2, %xmm2
        vaddsd %xmm2, %xmm0, %xmm0
        addq $8, %rax
        decq %rcx
        jnz .Lloop1

    vaddsd %xmm1, %xmm0, %xmm0   /* combine with main sum */
    jmp .Lsqrt

.Ldone:
    movapd %xmm1, %xmm0

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    leave
    ret
