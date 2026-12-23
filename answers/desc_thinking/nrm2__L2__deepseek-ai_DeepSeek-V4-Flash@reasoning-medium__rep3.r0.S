/* nrm2: compute Euclidean norm of a vector
   long n (rdi), const double *x (rsi) -> double (xmm0) */

.globl nrm2
.type nrm2, @function

nrm2:
    /* rdi = n, rsi = x */
    movq %rdi, %rax            /* use rax as counter */

    /* zero accumulators: ymm0..ymm3 hold partial sums of 4 lanes each */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    /* check if we can do 16-element chunks */
    cmpq $16, %rax
    jl .Lloop4

    /* process 16 doubles per iteration */
.Lloop16:
    vmovupd (%rsi), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmulpd %ymm5, %ymm5, %ymm5
    vaddpd %ymm1, %ymm5, %ymm1

    vmovupd 64(%rsi), %ymm6
    vmulpd %ymm6, %ymm6, %ymm6
    vaddpd %ymm2, %ymm6, %ymm2

    vmovupd 96(%rsi), %ymm7
    vmulpd %ymm7, %ymm7, %ymm7
    vaddpd %ymm3, %ymm7, %ymm3

    subq $16, %rax
    addq $128, %rsi
    cmpq $16, %rax
    jge .Lloop16

    /* process 4 doubles per iteration if any */
.Lloop4:
    cmpq $4, %rax
    jl .Ltail
.Lloop4_body:
    vmovupd (%rsi), %ymm4
    vmulpd %ymm4, %ymm4, %ymm4
    vaddpd %ymm0, %ymm4, %ymm0

    subq $4, %rax
    addq $32, %rsi
    cmpq $4, %rax
    jge .Lloop4_body

    /* handle remaining 0..3 doubles */
.Ltail:
    testq %rax, %rax
    jz .Lreduce

.Ltail_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rax
    jnz .Ltail_loop

.Lreduce:
    /* combine ymm0..ymm3 into a scalar sum in xmm0 */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    /* reduce ymm0 (4 doubles) to lower 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    /* combine the two doubles in xmm0 */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    /* take square root */
    sqrtsd %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
