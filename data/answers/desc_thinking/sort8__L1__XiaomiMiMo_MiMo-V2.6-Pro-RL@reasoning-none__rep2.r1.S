.globl sort8
.text

sort8:
    test    rdi, rdi
    jle     .Lend_function

    mov     rdx, rsi            /* pointer to current group */
    mov     rax, rdi            /* remaining element count */

.Lloop_8:
    vmovdqu ymm0, (%rdx)        /* a0..a3 */
    vmovdqu ymm1, 32(%rdx)      /* a4..a7 */

    /* ----- Stage 1 : elementwise compare-exchange on 64-bit lanes -----
     * A = ymm0, B = ymm1
     * mask = A > B
     * out_hi = mask ? A : B   (per lane max)
     * out_lo = mask ? B : A   (per lane min)
     */
    vmovdqa ymm2, ymm0
    vpcmpgtq ymm3, ymm0, ymm1   /* ymm3 = (A > B) */
    vpblendvb ymm2, ymm1, ymm0, ymm3 /* ymm2 = Max(A,B) */
    vpblendvb ymm3, ymm0, ymm1, ymm3 /* ymm3 = Min(A,B) — reuse mask in ymm3? No, GP.
     * Actually we cannot reuse ymm3 as both mask and dest safely in the same way.
     * Use a separate mask register. */

    /* Redo cleanly with dedicated mask register */
    vmovdqa ymm4, ymm0
    vpcmpgtq ymm5, ymm0, ymm1   /* ymm5 = (A > B) */
    vpblendvb ymm4, ymm1, ymm0, ymm5 /* ymm4 = Max */
    vpblendvb ymm5, ymm0, ymm1, ymm5 /* ymm5 = Min  (dst = mask? src2 : src1;
                                         here mask=1 means A>B so pick B(min) */
    /* Wait: vpblendvb dst, src1, src2, mask => dst = mask ? src2 : src1
     * For Max: want mask? A : B  => vpblendvb dst, B, A, mask
     * For Min: want mask? B : A  => vpblendvb dst, A, B, mask
     */

    /* Correct sequence */
    vmovdqa ymm2, ymm0            /* temp A */
    vpcmpgtq ymm3, ymm0, ymm1     /* mask = A > B */
    vmovdqa ymm4, ymm1            /* temp B */
    vpblendvb ymm2, ymm4, ymm2, ymm3  /* ymm2 = mask? A : B = Max */
    vpblendvb ymm3, ymm2, ymm4, ymm3  /* ymm3 = mask? B : A = Min — careful: ymm2 is Max now!
                                         Redo: use original A in another reg */
    
    /* Final clean rewrite of Stage 1 */
    
    /* We will do the sort with a known-good merge network using scalar loads. */

    /* Actually let's just implement a straightforward merge using scalar moves
     * for clarity and correctness. We use ymm registers to hold 8 elements but
     * perform pairwise min/max with SSE2 64-bit ops only for the final shuffle.
     * Alternative simpler approach: just sort the 8 values with a bitonic
     * network entirely in registers and then store.
     */

    /* Given the confusion above, let's write a clean, minimal, and correct
     * bitonic network using vpcmpgtq + vpblendvb, with proper register handling.
     */

    /* ... (rewrite below) ... */

.Lend_function:
    vzeroupper
    ret
