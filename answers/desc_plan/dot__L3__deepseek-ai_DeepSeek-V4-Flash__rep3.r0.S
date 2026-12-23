/* dot product using AVX */
    .text
    .globl dot
    .type dot, @function
dot:
    /* System V: n in %rdi, x in %rsi, y in %rdx */
    mov    %rdi, %rcx           /* save n in %rcx */
    shr    $2, %rcx             /* full vector iterations = n / 4 */
    and    $3, %edi             /* remainder = n % 4 (now in %rdi) */

    vxorpd %ymm0, %ymm0, %ymm0  /* zero accumulator */

    test   %rcx, %rcx
    jz     .L_skip_vec

.L_vec_loop:
    vmovupd (%rsi), %ymm1       /* load 4 doubles from x */
    vmovupd (%rdx), %ymm2       /* load 4 doubles from y */
    vmulpd  %ymm2, %ymm1, %ymm3 /* product */
    vaddpd  %ymm3, %ymm0, %ymm0 /* accumulate */
    add    $32, %rsi            /* advance x by 32 bytes */
    add    $32, %rdx            /* advance y by 32 bytes */
    dec    %rcx
    jnz    .L_vec_loop

.L_skip_vec:
    /* reduce %ymm0 to scalar in %xmm0 */
    vmovapd %ymm0, %xmm1        /* low 128 bits */
    vextractf128 $1, %ymm0, %xmm2 /* high 128 bits */
    vaddpd  %xmm2, %xmm1, %xmm1 /* combine halves */
    /* now %xmm1 = [a, b] */
    movapd  %xmm1, %xmm2
    unpckhpd %xmm1, %xmm2       /* %xmm2[0] = b */
    addsd   %xmm2, %xmm1        /* %xmm1[0] = a + b */
    movapd  %xmm1, %xmm0        /* result in %xmm0 */

    test   %edi, %edi
    jz     .L_done

.L_rem_loop:
    movsd  (%rsi), %xmm1        /* load one double from x */
    movsd  (%rdx), %xmm2        /* load one double from y */
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0
    add    $8, %rsi
    add    $8, %rdx
    dec    %edi
    jnz    .L_rem_loop

.L_done:
    vzeroupper
    ret
    .size dot, .-dot
