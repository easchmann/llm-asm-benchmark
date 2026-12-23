.section .text
.globl nrm2
.type nrm2, @function

nrm2:
    /* RDI = n (long), RSI = const double *x */
    /* Compute vector loop count: n/4 in RAX, remainder n%4 in RDX */
    mov     rax, rdi
    shr     rax, 2              /* rax = n / 4 */
    and     rdx, 3              /* rdx = n % 4 (but rdx is not set yet) */
    /* Actually need to compute remainder from original n */
    mov     rdx, rdi
    and     rdx, 3              /* rdx = n & 3 */

    /* Zero vector accumulator */
    vxorpd  ymm0, ymm0, ymm0

    /* Vector loop: process 4 doubles per iteration */
    test    rax, rax
    jz      .Lscalar_loop

.Lvector_loop:
    vmovupd ymm1, [rsi]         /* load 4 doubles (32 bytes) */
    vmulpd  ymm1, ymm1, ymm1    /* square each element */
    vaddpd  ymm0, ymm0, ymm1    /* accumulate */
    add     rsi, 32             /* advance pointer by 32 bytes */
    dec     rax
    jnz     .Lvector_loop

.Lscalar_loop:
    /* Scalar remainder loop: rdx = 0..3 */
    vxorpd  xmm1, xmm1, xmm1    /* zero scalar accumulator */
    test    rdx, rdx
    jz      .Lhorizontal_sum

    mov     rcx, rdx
.Lscalar_iter:
    movsd   xmm2, [rsi]         /* load one double */
    mulsd   xmm2, xmm2          /* square */
    addsd   xmm1, xmm2          /* accumulate */
    add     rsi, 8
    dec     rcx
    jnz     .Lscalar_iter

.Lhorizontal_sum:
    /* Horizontal sum of ymm0 (4 doubles) -> xmm0 (low 64 bits) */
    vextractf128 xmm2, ymm0, 1  /* high 128 bits */
    vaddpd  xmm0, xmm0, xmm2    /* xmm0 = low + high (2 doubles) */
    vhaddpd xmm0, xmm0, xmm0    /* horizontal add -> xmm0[0] = sum of 4 */

    /* Add scalar remainder */
    addsd   xmm0, xmm1

    /* Square root */
    vsqrtsd xmm0, xmm0, xmm0

    ret

.size nrm2, .-nrm2
