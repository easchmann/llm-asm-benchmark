/* nrm2 - compute Euclidean norm of a double vector */
.section .text
.globl nrm2
.type nrm2, @function

nrm2:
    /* rdi = n, rsi = x */
    /* Use AVX to compute sum of squares in blocks */

    vxorpd %ymm0, %ymm0, %ymm0   /* accumulator 0 */
    vxorpd %ymm1, %ymm1, %ymm1   /* accumulator 1 */

    movq %rdi, %rcx              /* n */
    movq %rsi, %rdx              /* x */

    /* Process 8 doubles per iteration using two accumulators */
.Lloop8:
    cmp $8, %rcx
    jl .Lprocess4

    vmovupd (%rdx), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm2, %ymm2, %ymm2
    vmulpd %ymm3, %ymm3, %ymm3
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm1, %ymm1
    add $64, %rdx
    sub $8, %rcx
    jmp .Lloop8

.Lprocess4:
    cmp $4, %rcx
    jl .Lscalar

    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add $32, %rdx
    sub $4, %rcx

.Lscalar:
    /* Combine accumulators and reduce to scalar */
    vaddpd %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vmovhlps %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    /* Process remaining scalar elements (rcx) */
.Lscalar_loop:
    test %rcx, %rcx
    jle .Ldone
    vmovsd (%rdx), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rdx
    dec %rcx
    jmp .Lscalar_loop

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
