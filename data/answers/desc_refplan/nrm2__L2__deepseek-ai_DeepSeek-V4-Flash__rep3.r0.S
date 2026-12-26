/* nrm2: Euclidean norm of a double array */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* Load arguments: n in rdi, x in rsi */
    xor  %eax, %eax              /* clear eax for index / upper part */
    vxorpd %ymm0, %ymm0, %ymm0   /* ymm0 = 0.0 (accumulator) */

    /* Calculate n_aligned = n & ~3 (number of elements for vector loop) */
    mov  %rdi, %rax
    and  $-4, %rax               /* rax = n & ~3 */

    /* Vector loop: process 4 doubles at a time */
    xor  %ecx, %ecx              /* i = 0 */
    test %rax, %rax
    jz   .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1 /* load x[i..i+3] */
    vmulpd  %ymm1, %ymm1, %ymm1  /* square them */
    vaddpd  %ymm1, %ymm0, %ymm0  /* accumulate in ymm0 */
    add  $4, %ecx                /* i += 4 */
    cmp  %rax, %rcx
    jl   .Lvector_loop

    /* Reduce 4 lanes to a single value in xmm0 (lower lane) */
    vextractf128 $1, %ymm0, %xmm1  /* upper 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0    /* add lower and upper parts */
    vmovhlps %xmm0, %xmm0, %xmm1   /* high 64 bits of xmm0 -> xmm1 */
    vaddsd  %xmm1, %xmm0, %xmm0    /* add the two lowest lanes */
    /* Now xmm0 contains the sum of squares for vector part */

.Lscalar_loop:
    /* Handle remaining elements (n % 4) one by one */
    cmp  %rdi, %rcx
    jge  .Lsqrt
    vmovsd (%rsi,%rcx,8), %xmm1    /* load x[i] */
    vmulsd %xmm1, %xmm1, %xmm1    /* square it */
    vaddsd %xmm1, %xmm0, %xmm0    /* add to accumulator */
    inc  %ecx
    jmp  .Lscalar_loop

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0   /* sqrt(sum) */
    vzeroupper                     /* clear upper YMM state */
    ret

    .size nrm2, .-nrm2
