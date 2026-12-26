/* x86-64 assembly implementation of dot product */
.text
.globl dot
dot:
    /* zero accumulator in xmm0/ymm0 */
    vxorpd %xmm0, %xmm0, %xmm0

    /* rcx = 0 (current index) */
    xor %rcx, %rcx

    /* r9 = n/4 (number of 4-element vector iterations) */
    mov %rdi, %r9
    shr $2, %r9
    test %r9, %r9
    jz .Ltail                /* if n < 4, skip vector loop */

.Lvec_loop:
    /* process 4 doubles at a time */
    vmovupd (%rsi,%rcx,8), %ymm1    /* load x[i..i+3] */
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1   /* ymm1 = x * y */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    add $4, %rcx
    dec %r9
    jnz .Lvec_loop

    /* reduce ymm0 to a single scalar in xmm0[0] */
    vextractf128 $1, %ymm0, %xmm1   /* upper 2 doubles */
    vaddpd %xmm1, %xmm0, %xmm0      /* add pairwise */
    vhaddpd %xmm0, %xmm0, %xmm0     /* horizontal add */

    /* compute remaining count and start index */
    mov %rcx, %r8            /* tail_start = i */
    sub %rcx, %rdi           /* rdi = n - i (remaining count) */
    jz .Lend                 /* no tail */

.Ltail:
    /* scalar loop for remaining elements */
    test %rdi, %rdi
    jz .Lend
.Ltail_loop:
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rcx
    dec %rdi
    jnz .Ltail_loop

.Lend:
    vzeroupper
    ret
