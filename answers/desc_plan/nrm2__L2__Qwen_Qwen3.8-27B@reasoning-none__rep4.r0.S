/*
 * double nrm2(long n, const double *x)
 *
 * x86-64 Linux, System V calling convention
 * AT&T syntax, GNU assembler
 *
 * Uses AVX (256-bit) for vectorized accumulation of squares,
 * then scalar epilogue for the tail, then sqrt.
 */

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /*
     * Entry:
     *   %rdi = n (long, >= 1)
     *   %rsi = pointer to x[0]
     *
     * Plan:
     *   q = n >> 2  (number of full 4-element chunks)
     *   r = n & 3   (remaining elements)
     *
     * Vector loop processes q chunks of 4 doubles each.
     * Scalar tail processes r remaining doubles.
     *
     * Accumulator: YMM0 (4 doubles) for the vector part.
     * After vector loop, reduce YMM0 to a scalar and add
     * the scalar tail contributions.
     */

    /*
     * Save callee-saved registers we might touch.
     * The plan says we avoid callee-saved, but let's be safe
     * and not use any. We'll work entirely in caller-saved
     * registers and YMM/XMM registers.
     */

    /* Compute q = n >> 2 and r = n & 3 */
    movq    %rdi, %rcx          /* rcx = n */
    shrq    $2, %rcx            /* rcx = q = n / 4 */
    andq    $3, %rdi            /* rdi = r = n % 4 */

    /* Set up pointer to the tail: x + q*4 */
    /* %rsi points to x[0]. Tail starts at x[q*4]. */
    /* We need rsi_tail = rsi + rcx*4*8 = rsi + rcx*32 */
    leaq    0(, %rcx, 8), %r8   /* r8 = 8 * q = 32 * q / 4? No: 8*q = byte offset for q*1 elements? */
    /* Actually: each element is 8 bytes. q*4 elements = q*4*8 = q*32 bytes. */
    /* Let me redo: leaq computes address with scaling. */
    /* I want r8 = rsi + q * 32 bytes. */
    /* Use: leaq (, %rcx, 8), %r8 gives 8*q, then I need to multiply by 4 more? */
    /* Simpler: multiply rcx by 4 to get number of elements, then by 8 for bytes. */
    /* Or: leaq 0(, %rcx, 32), %r8 -- but 32 is not a valid scale factor in x86-64. */
    /* Valid scales are 1, 2, 4, 8. */
    /* So: leaq 0(, %rcx, 8), %r8 gives 8*q. Then add 3*(8*q) to get 32*q? */
    /* Alternative: compute tail pointer as rsi + q*4*8. */
    /* q*4 is the element index of the tail start. */
    /* Let me use a different approach. */

    /* Let's just compute the tail pointer properly: */
    /* tail_ptr = rsi + rcx * 4 * 8 = rsi + rcx * 32 */
    /* Since 32 = 4*8, and we can do: leaq 0(, %rcx, 8), %r8 -> 8*rcx */
    /* Then add 8*rcx three more times? Or use imul? */
    /* Actually, let's use: imulq $32, %rcx, %r8 -> r8 = 32*rcx */
    /* But that overwrites rcx which we still need as the loop count. */
    /* So save q elsewhere. */

    /* Let me restructure: use %rdx for q, keep n in %rcx for r. */

    /* Restart register assignments: */
    /* %rdx = q (loop count for vector part) */
    /* %rcx = r (tail count) */
    /* %rsi = x pointer (will be modified for tail) */
    /* %r8 = tail pointer */
    /* %r9 = scratch for scalar tail */

    /* Reload from entry args if needed. Actually we already modified rdi. */
    /* Let me redo this more carefully. */

    /* Start over with clean register plan: */
    /* Entry: rdi=n, rsi=x */

    /* Save originals? No, we can just work with them. */
    /* Let's use: */
    /*   %rax = n (for computing q and r) */
    /*   %rbx = q (vector loop count) */
    /*   %rcx = r (tail count) */
    /*   %rsi = x pointer */
    /*   %r8 = tail pointer */
    /*   %r9 = scratch */
    /*   YMM0 = vector accumulator */
    /*   XMM0 = final scalar accumulator */

    movq    %rdi, %rax          /* rax = n */
    shrq    $2, %rax            /* rax = q = n / 4 */
    movq    %rax, %rbx          /* rbx = q */
    andq    $3, %rax            /* rax = r = n % 4 */
    movq    %rax, %rcx          /* rcx = r */

    /* Initialize YMM0 to zero */
    vxorps  %xmm0, %xmm0, %ymm0

    /*
     * Vector loop:
     *   for (i = 0; i < rbx; i++) {
     *       YMM4 = *(const double (*)[4]) (x + i*4);
     *       YMM5 = YMM4 * YMM4;
     *       YMM0 += YMM5;
     *   }
     */
    testq   %rbx, %rbx
    je      .Lvector_done

.Lvector_loop:
    /* Load 4 doubles from x + rbx_current * 4 */
    /* Current offset in elements = (rbx - 1) * 4 at end of loop, but let's use a counter. */
    /* Better: use a pointer that advances by 32 bytes each iteration. */

    /* Let me use a pointer-based approach: */
    /* r9 = current pointer into x for vector loads */
    /* rbx = remaining iterations */

    /* Actually, let me restructure the whole thing. */

    /* I'll use a simpler structure: */
    /* r9 = pointer to current vector chunk start */
    /* rbx = number of vector chunks remaining */

    /* Reset: r9 = rsi (start of x), rbx = q */
    movq    %rsi, %r9           /* r9 = x */
    /* rbx already has q */

    testq   %rbx, %rbx
    je      .Lvector_done

.Lvector_loop2:
    vmovupd (%r9), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $32, %r9
    decq    %rbx
    jne     .Lvector_loop2

.Lvector_done:
    /*
     * Now handle the tail: rcx = r remaining elements starting at x + q*4
     * The tail pointer is r9 (which now points past the vector-processed elements).
     */

    /* Initialize XMM0 to zero for scalar accumulator */
    vxorps  %xmm0, %xmm0, %xmm0

    /*
     * Reduce YMM0 to a scalar and add to XMM0.
     * YMM0 has 4 doubles: [lane0, lane1, lane2, lane3]
     * We want sum of all 4.
     *
     * vextractf128 $1, %ymm0, %xmm1  -> xmm1 = [lane2, lane3]
     * xmm0 already has [lane0, lane1] from the low 128 bits? No, we xorped xmm0.
     * Let me extract properly.
     */

    /* Get low 128 bits of YMM0 into XMM1 */
    vextractf128 $0, %ymm0, %xmm1
    /* Get high 128 bits of YMM0 into XMM2 */
    vextractf128 $1, %ymm0, %xmm2

    /*
     * Now we have:
     *   XMM1 = [a, b]  where a = lane0, b = lane1
     *   XMM2 = [c, d]  where c = lane2, d = lane3
     *
     * We want a+b+c+d.
     *
     * Add XMM1 and XMM2: XMM3 = [a+c, b+d]
     * Then sum the two halves of XMM3.
     */
    vaddpd  %xmm2, %xmm1, %xmm3
    /* Now XMM3 = [a+c, b+d]. Sum these two. */
    /* Use vaddsd on the two halves. */
    /* Extract the high 64 bits of XMM3 into XMM4, then add. */
    vextractf128 $0, %ymm0, %xmm0  /* We need XMM0, but let's use a different reg */
    /* Actually, let me use XMM4 for the high scalar. */
    /* To get the high 64 bits of XMM3 (which is [a+c, b+d]), we can use: */
    /* movhpd or vpermilpd, etc. */

    /* Simplest: use vaddsd on two copies. */
    /* Let's put a+c in XMM4 (low) and b+d in XMM5 (high). */
    /* XMM3 low = a+c, high = b+d */
    /* Copy XMM3 to XMM4 */
    vmovupd %xmm3, %xmm4
    /* Permute XMM4 to get [b+d, a+c] (swap halves) */
    vpermilpd $1, %xmm4, %xmm5
    /* Now XMM4 = [a+c, b+d], XMM5 = [b+d, a+c] */
    /* Add them: XMM6 = [a+c+b+d, a+c+b+d] */
    vaddpd  %xmm5, %xmm4, %xmm6
    /* The low 64 bits of XMM6 is the total sum. */
    /* Add this to the scalar accumulator in XMM0 (which is zero). */
    vaddsd  %xmm6, %xmm0, %xmm0

    /*
     * Now process the tail elements.
     * rcx = r (0, 1, 2, or 3)
     * r9 points to the first tail element.
     */
    /* For each tail element: load, square, add to XMM0 */
    /* We can unroll based on r. */

    /* Tail element 0 */
    testq   %rcx, %rcx
    je      .Ltail_done
    vmovsd  (%r9), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0
    addq    $8, %r9
    decq    %rcx
    je      .Ltail_done

    /* Tail element 1 */
    vmovsd  (%r9), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0
    addq    $8, %r9
    decq    %rcx
    je      .Ltail_done

    /* Tail element 2 */
    vmovsd  (%r9), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0
    addq    $8, %r9

.Ltail_done:
    /* Take square root */
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
