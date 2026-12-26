/* nrm2: compute Euclidean norm of a vector
   long n (rdi), const double *x (rsi) -> double (xmm0) */

.globl nrm2
.type nrm2, @function

nrm2:
    movq %rdi, %rax            /* rax = n, counter */
    vxorpd %ymm0, %ymm0, %ymm0 /* ymm0 = 0.0 accumulator */

    /* process 4 doubles at a time while enough remain */
    cmpq $4, %rax
    jl  .Ltail

.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0

    subq $4, %rax
    addq $32, %rsi
    cmpq $4, %rax
    jge .Lloop4

    /* scalar tail: handle the remaining 0..3 elements */
.Ltail:
    testq %rax, %rax
    jz   .Lreduce
.Ltail_loop:
    movsd (%rsi), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    decq %rax
    jnz  .Ltail_loop

.Lreduce:
    /* combine the four lanes in ymm0 into a single scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    sqrtsd %xmm0, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
.section .note.GNU-stack,"",@progbits
