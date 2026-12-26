/* 
 * axpy: y = a*x + y
 * 
 * Implementation uses AVX2 for 4 double per iteration,
 * with a scalar loop for any remaining elements.
 */

    .text
    .globl axpy
    .type axpy, @function

axpy:
    /* 
     * System V AMD64 calling convention:
     *   rdi = n (long)
     *   xmm0 = a (double)
     *   rsi = x (const double*)
     *   rdx = y (double*)
     *
     * We will use:
     *   %rax = counter for vector loop
     *   %rcx = address offset (in bytes)
     *   %r8  = copy of y pointer for vector loop
     *   %ymm1 = broadcast of a
     *   %ymm2 = temporary for x loads
     *   %ymm3 = temporary for y loads and result
     */

    /* Broadcast a into all 4 doubles of ymm1 */
    vbroadcastsd %xmm0, %ymm1

    /* Compute number of vector iterations: n / 4 */
    movq    %rdi, %rax
    shrq    $2, %rax           /* rax = n/4 */
    je      .Lscalar_loop      /* if zero, skip vector loop */

    /* Save original y pointer for scalar tail */
    movq    %rdx, %r8

    /* Vector loop: process 4 doubles at a time */
    xorl    %ecx, %ecx         /* offset = 0 */
.Lvector_loop:
    /* Load 4 doubles from x[offset/8 .. offset/8+3] */
    vmovupd (%rsi,%rcx,8), %ymm2

    /* Load 4 doubles from y[offset/8 .. offset/8+3] */
    vmovupd (%r8,%rcx,8), %ymm3

    /* Compute y = a*x + y */
    vfmadd213pd %ymm3, %ymm1, %ymm2   /* ymm2 = a*x + y */

    /* Store result back to y */
    vmovupd %ymm2, (%r8,%rcx,8)

    /* Increment offset by 4 (in elements) */
    addq    $4, %rcx

    /* Decrement vector loop counter and loop if needed */
    decq    %rax
    jne     .Lvector_loop

    /* Calculate remaining elements: n % 4 */
    movq    %rdi, %rax
    andq    $3, %rax           /* rax = n mod 4 */
    je      .Ldone

.Lscalar_loop:
    /* Process remaining one element at a time */
    movq    %rdi, %rax
    subq    %rcx, %rax         /* remaining = n - offset (elements) */
    je      .Ldone

    /* Offset in bytes: rcx is number of processed elements */
    leaq    (%rsi,%rcx,8), %rsi   /* x + offset */
    leaq    (%rdx,%rcx,8), %rdx   /* y + offset */

.Lscalar_iter:
    movsd   (%rsi), %xmm2      /* load x[i] */
    movsd   (%rdx), %xmm3      /* load y[i] */
    mulsd   %xmm0, %xmm2       /* x[i] * a */
    addsd   %xmm2, %xmm3       /* y[i] + x[i]*a */
    movsd   %xmm3, (%rdx)      /* store result */

    addq    $8, %rsi           /* advance x */
    addq    $8, %rdx           /* advance y */
    decq    %rax
    jne     .Lscalar_iter

.Ldone:
    vzeroupper                 /* clear upper AVX state (optional but safe) */
    ret

.size axpy, .-axpy
