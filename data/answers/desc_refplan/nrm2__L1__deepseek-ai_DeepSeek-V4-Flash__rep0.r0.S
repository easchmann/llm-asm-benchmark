/* nrm2: Euclidean norm of a vector (double) */
    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* System V: rdi = n, rsi = x */
    vxorpd %ymm0, %ymm0, %ymm0      /* clear vector accumulator */

    /* Vector loop count: rax = n & ~3 */
    movq    %rdi, %rax
    andq    $-4, %rax               /* rax = number of elements for vector loop (multiple of 4) */

    /* check if vector part is empty */
    testq   %rax, %rax
    jz      .Lscalar_prep

    /* vector loop index */
    xorl    %ecx, %ecx              /* i = 0 */
.Lvector_loop:
    vmovupd (%rsi,%rcx,8), %ymm1    /* load x[i..i+3] */
    vmulpd  %ymm1, %ymm1, %ymm1     /* square */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

    /* Reduce 4 lanes to 1 (stored in xmm0 low) */
    vextractf128 $1, %ymm0, %xmm1   /* upper 128 bits -> xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* low 2 + high 2 */
    vpermilpd $1, %xmm0, %xmm1      /* swap lanes of xmm0 */
    vaddsd  %xmm1, %xmm0, %xmm0     /* add the two remaining doubles */

    /* scalar loop for remainder */
.Lscalar_prep:
    movq    %rdi, %rcx              /* i = n */
    cmpq    %rax, %rcx
    jle     .Lskip_scalar

    /* scalar loop from rax to n-1 */
    movq    %rax, %rcx
.Lscalar_loop:
    movsd   (%rsi,%rcx,8), %xmm1    /* load one double */
    mulsd   %xmm1, %xmm1            /* square */
    addsd   %xmm1, %xmm0            /* add to accumulator */
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

.Lskip_scalar:
    /* compute sqrt */
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
