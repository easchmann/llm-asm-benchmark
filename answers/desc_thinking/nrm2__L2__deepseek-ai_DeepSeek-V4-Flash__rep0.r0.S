/* nrm2: compute Euclidean norm of a vector */
.globl nrm2
nrm2:
    pushq %rbp
    movq %rsp, %rbp

    /* xmm0 holds the sum of squares */
    vxorpd %ymm0, %ymm0, %ymm0   /* ymm0 = 0.0 */
    vxorpd %ymm1, %ymm1, %ymm1   /* accumulator for remainder */

    /* Loop over 4 doubles at a time (AVX2) */
    movq %rsi, %rax
    movq %rdi, %rcx
    shrq $2, %rcx                /* n/4 */
    testq %rcx, %rcx
    jz .Lremainder

    .Lloop4:
        vmovupd (%rax), %ymm2
        vmulpd %ymm2, %ymm2, %ymm2
        vaddpd %ymm2, %ymm0, %ymm0
        addq $32, %rax
        decq %rcx
        jnz .Lloop4

    /* Horizontal add of ymm0 to get sum */
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, %xmm3          /* keep scalar sum */

.Lremainder:
    movq %rdi, %rcx
    andq $3, %rcx                /* n mod 4 */
    testq %rcx, %rcx
    jz .Ldone

    /* scalar loop for remainder */
    vxorpd %xmm0, %xmm0, %xmm0
    .Lloop1:
        movsd (%rax), %xmm1
        vmulsd %xmm1, %xmm1, %xmm1
        vaddsd %xmm1, %xmm0, %xmm0
        addq $8, %rax
        decq %rcx
        jnz .Lloop1

    /* combine with previous sum */
    vaddsd %xmm3, %xmm0, %xmm0
    jmp .Lsqrt

.Ldone:
    movsd %xmm3, %xmm0

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    leave
    ret
