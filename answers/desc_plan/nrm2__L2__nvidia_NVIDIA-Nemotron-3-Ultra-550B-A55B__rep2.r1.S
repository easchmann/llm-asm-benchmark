.code64
.section .text
.globl nrm2
.type nrm2, @function

nrm2:
    /* RDI = n (long), RSI = const double *x */
    /* Compute vector loop count: n/4 in RAX, remainder n%4 in RDX */
    movq    %rdi, %rax
    shrq    $2, %rax              /* rax = n / 4 */
    movq    %rdi, %rdx
    andq    $3, %rdx              /* rdx = n % 4 */

    /* Zero vector accumulator */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Vector loop: process 4 doubles per iteration */
    testq   %rax, %rax
    jz      .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1         /* load 4 doubles (32 bytes) */
    vmulpd  %ymm1, %ymm1, %ymm1   /* square each element */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    addq    $32, %rsi             /* advance pointer by 32 bytes */
    decq    %rax
    jnz     .Lvector_loop

.Lscalar_loop:
    /* Scalar remainder loop: rdx = 0..3 */
    vxorpd  %xmm1, %xmm1, %xmm1   /* zero scalar accumulator */
    testq   %rdx, %rdx
    jz      .Lhorizontal_sum

    movq    %rdx, %rcx
.Lscalar_iter:
    movsd   (%rsi), %xmm2         /* load one double */
    mulsd   %xmm2, %xmm2          /* square */
    addsd   %xmm2, %xmm1          /* accumulate */
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lscalar_iter

.Lhorizontal_sum:
    /* Horizontal sum of ymm0 (4 doubles) -> xmm0 (low 64 bits) */
    vextractf128 $1, %ymm0, %xmm2  /* high 128 bits */
    vaddpd  %xmm2, %xmm0, %xmm0    /* xmm0 = low + high (2 doubles) */
    vhaddpd %xmm0, %xmm0, %xmm0    /* horizontal add -> xmm0[0] = sum of 4 */

    /* Add scalar remainder */
    addsd   %xmm1, %xmm0

    /* Square root */
    vsqrtsd %xmm0, %xmm0, %xmm0

    ret

.size nrm2, .-nrm2
