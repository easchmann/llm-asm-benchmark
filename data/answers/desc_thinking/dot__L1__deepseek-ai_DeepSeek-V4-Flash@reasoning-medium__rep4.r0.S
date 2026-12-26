/* dot: computes dot product of two double arrays.
   long n in %rdi, const double *x in %rsi, const double *y in %rdx.
   Returns sum_{i=0}^{n-1} x[i]*y[i] in %xmm0. */

    .text
    .globl dot
dot:
    /* initialize vector accumulator */
    vxorpd %ymm0, %ymm0, %ymm0
    /* initialize index i = 0 */
    xor %r8d, %r8d

    /* compute number of 4‑element blocks: n/4 */
    mov %rdi, %rax
    shr $2, %rax
    je .Lremainder              /* if n < 4, skip vector loop */

.Lvector_loop:
    /* load 4 doubles from x and y */
    vmovupd (%rsi,%r8,8), %ymm1
    vmovupd (%rdx,%r8,8), %ymm2
    /* multiply and accumulate */
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    /* advance i by 4 */
    add $4, %r8
    dec %rax
    jnz .Lvector_loop

.Lremainder:
    /* remaining elements = n - i */
    mov %rdi, %rcx
    sub %r8, %rcx
    jle .Lreduce               /* no remainder */

    /* scalar accumulator for remaining elements */
    vxorpd %xmm3, %xmm3, %xmm3
.Lscalar_loop:
    vmovsd (%rsi,%r8,8), %xmm1
    vmovsd (%rdx,%r8,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    inc %r8
    dec %rcx
    jnz .Lscalar_loop

.Lreduce:
    /* reduce vector accumulator (4 doubles) to a scalar */
    vextractf128 $1, %ymm0, %xmm1    /* high 128‑bit lane */
    vaddpd %xmm1, %xmm0, %xmm0       /* low + high element‑wise */
    vhaddpd %xmm0, %xmm0, %xmm0      /* horizontal sum inside low 128 */
    vaddsd %xmm3, %xmm0, %xmm0       /* add scalar remainder sum */

    vzeroupper                       /* clean upper YMM state */
    ret
