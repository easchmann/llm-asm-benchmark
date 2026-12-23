/* dot.S - x86-64 AVX implementation of double dot(long n, const double *x, const double *y)
 * Fixed: no callee-saved registers used (r12 removed)
 */

    .text
    .globl dot
    .type dot, @function

dot:
    /* SysV calling convention:
     * rdi = n (long)
     * rsi = x (const double*)
     * rdx = y (const double*)
     * returns in xmm0
     */

    /* Zero the accumulator */
    vxorpd %xmm0, %xmm0, %xmm0

    /* Compute n4 = n & ~3 (number of elements for vector loop) */
    movq %rdi, %rax          /* rax = n */
    andq $-4, %rax           /* rax = n4 (multiple of 4) */

    /* Compute rem = n & 3 */
    movq %rdi, %r10
    andq $3, %r10            /* r10 = remainder */

    /* Vector loop setup */
    xorl %r8d, %r8d          /* x offset = 0 */
    xorl %r9d, %r9d          /* y offset = 0 */
    testq %rax, %rax
    je .Lremainder_skip      /* if n4 == 0, skip vector loop */

.Lvector_loop:
    /* Load 4 doubles from x and y */
    vmovupd (%rsi,%r8), %ymm1
    vmovupd (%rdx,%r9), %ymm2

    /* Multiply and accumulate */
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    /* Advance offsets */
    addq $32, %r8            /* 4 doubles * 8 bytes */
    addq $32, %r9

    /* Loop control */
    subq $4, %rax
    jne .Lvector_loop

    /* Horizontal reduction of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1    /* xmm1 = high 128 bits (elements 2,3) */
    vaddpd %xmm1, %xmm0, %xmm0       /* xmm0 = [a0+a2, a1+a3] */
    vpermilpd $1, %xmm0, %xmm1       /* xmm1 = [a1+a3, a0+a2] */
    vaddsd %xmm0, %xmm1, %xmm0       /* xmm0 = (a0+a2) + (a1+a3) */

.Lremainder_skip:
    /* Scalar remainder loop */
    testq %r10, %r10
    je .Ldone                  /* if rem == 0, done */

    /* Compute starting offsets for remainder. 
       We reuse r8 for x-offset and r9 for y-offset, but they currently
       point past the vector portion. We reset them to n4*8. */
    movq %rdi, %r11            /* r11 = n */
    andq $-4, %r11             /* r11 = n4 */
    shlq $3, %r11              /* r11 = n4 * 8 (byte offset for x) */
    movq %r11, %r8             /* r8 = x offset for remainder */
    movq %r11, %r9             /* r9 = y offset for remainder */

.Lscalar_loop:
    vmovsd (%rsi,%r8), %xmm1   /* load x[i] */
    vmovsd (%rdx,%r9), %xmm2   /* load y[i] */
    vmulsd %xmm1, %xmm2, %xmm1 /* multiply */
    vaddsd %xmm1, %xmm0, %xmm0 /* accumulate */

    addq $8, %r8
    addq $8, %r9
    decq %r10
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
