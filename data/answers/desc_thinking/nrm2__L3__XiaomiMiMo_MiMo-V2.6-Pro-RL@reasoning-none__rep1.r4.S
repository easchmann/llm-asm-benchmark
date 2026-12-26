        .text
        .globl  nrm2
        .type   nrm2, @function
nrm2:
        movabs  $0x7fffffffffffffff, %rax
        movq    %rax, %xmm8         /* sign mask */
        xorpd   %xmm9, %xmm9        /* zero */
        movsd   .Lone(%rip), %xmm7  /* one */

        xorpd   %xmm0, %xmm0        /* scale = 0 */
        xorpd   %xmm1, %xmm1        /* ssq = 0 */

        movq    %rdi, %rcx          /* counter = n */
        movq    %rsi, %rdx          /* ptr = x */

.Lloop:
        decq    %rcx
        movsd   (%rdx), %xmm2
        addq    $8, %rdx
        andpd   %xmm8, %xmm2        /* t = |x| */

        ucomisd %xmm0, %xmm2        /* compare t (xmm2) vs scale (xmm0) */
        ja      .Lt_bigger          /* t  >  scale */
        jb      .Lt_smaller         /* t  <  scale */

        /* t == scale */
        addsd   %xmm7, %xmm1        /* ssq += 1 */
        jmp     .Lnext

.Lt_bigger:
        /* t > scale */
        ucomisd %xmm9, %xmm0        /* compare scale vs 0 */
        je      .Lt_gt_zero         /* scale == 0 */
        /* scale > 0 and t > scale */
        movapd  %xmm0, %xmm3
        divsd   %xmm2, %xmm3        /* scale/t       */
        mulsd   %xmm3, %xmm3        /* (scale/t)^2   */
        mulsd   %xmm1, %xmm3        /* ssq * (scale/t)^2 */
        addsd   %xmm7, %xmm3        /* + 1           */
        movapd  %xmm3, %xmm1        /* new ssq       */
        movapd  %xmm2, %xmm0        /* new scale = t */
        jmp     .Lnext

.Lt_gt_zero:
        /* scale == 0 and t > 0 */
        movapd  %xmm2, %xmm0        /* new scale = t */
        movapd  %xmm7, %xmm1        /* new ssq = 1   */
        jmp     .Lnext

.Lt_smaller:
        /* t < scale, implies scale > 0 since t >= 0 */
        divsd   %xmm0, %xmm2        /* t/scale       */
        mulsd   %xmm2, %xmm2        /* (t/scale)^2   */
        addsd   %xmm2, %xmm1        /* ssq += ...    */

.Lnext:
        testq   %rcx, %rcx
        jnz     .Lloop

        sqrtsd  %xmm1, %xmm1
        mulsd   %xmm1, %xmm0        /* result = scale * sqrt(ssq) */

        ret

        .size   nrm2, .-nrm2

        .section .rodata
        .align 8
.Lone:
        .double 1.0
