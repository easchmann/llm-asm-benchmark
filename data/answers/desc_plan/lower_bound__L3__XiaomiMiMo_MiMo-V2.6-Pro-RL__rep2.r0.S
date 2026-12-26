asm
/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * For every key, stores in idx[] the first position p in [0, n] with
 * sorted[p] >= key (or n if no such position exists).
 *
 * Implementation:
 *   - AVX2 4-lane binary search: 4 keys share the same sorted[] array but
 *     keep their own lo/hi per lane, so every step of the binary search is
 *     executed for 4 keys at once.
 *   - The array elements at the 4 lane midpoints are read with 4 scalar
 *     64-bit loads (the portable alternative to vpgatherqq, see plan §I).
 *   - A scalar loop handles the q % 4 leftover keys.
 *
 * Register use:
 *   rbx = sorted   rbp = n      r12 = keys   r13 = idx
 *   r14 = q>>2 groups left      r15 = q&3 tail keys left
 *   ymm0  = the 4 keys          ymm1 = lo        ymm2 = hi
 *   ymm4  = mid                 ymm5 = active    ymm6 = safe read index
 *   ymm7  = the 4 values        ymm8 = cond      ymm9 = update-lo mask
 *   ymm10 = update-hi mask      ymm11 = mid+1    ymm13 = {1,1,1,1}
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 4
lower_bound:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbp                  /* rbp = n               */
        movq    %rsi, %rbx                  /* rbx = sorted          */
        movq    %rcx, %r12                  /* r12 = keys            */
        movq    %r8,  %r13                  /* r13 = idx             */

        /* ymm13 = {1,1,1,1} */
        movq    $1, %r11
        vpbroadcastq %r11, %ymm13

        movq    %rdx, %r15
        andq    $3, %r15                    /* r15 = q & 3           */
        shrq    $2, %rdx
        movq    %rdx, %r14                  /* r14 = q >> 2          */

        testq   %r14, %r14
        jz      .Ltail

        .p2align 4
.Lvec_group:
        vmovdqu (%r12), %ymm0               /* ymm0 = 4 keys         */
        vpxor   %ymm1, %ymm1, %ymm1         /* lo = 0 in every lane  */
        vpbroadcastq %rbp, %ymm2            /* hi = n in every lane  */

        bsrq    %rbp, %r11
        incq    %r11                        /* steps = floor(log2 n)+1 */

        .p2align 4
.Lvec_step:
        /* mid = lo + ((hi - lo) >> 1)                                     */
        vpsubq   %ymm1, %ymm2, %ymm3        /* d   = hi - lo          */
        vpsrlq   $1, %ymm3, %ymm3
        vpaddq   %ymm1, %ymm3, %ymm4        /* mid = lo + (d >> 1)    */

        /* active = (hi > lo);  inactive lanes have already converged      */
        vpcmpgtq %ymm1, %ymm2, %ymm5        /* ymm5 = hi > lo         */

        /* index actually read: 0 in inactive lanes, always inside sorted  */
        vpand    %ymm5, %ymm4, %ymm6        /* ymm6 = act ? mid : 0   */

        /* read sorted[ mid_0 .. mid_3 ]                                   */
        vpextrq  $0, %xmm6, %rax
        vpextrq  $1, %xmm6, %rcx
        vextracti128 $1, %ymm6, %xmm15
        vpextrq  $0, %xmm15, %rdx
        vpextrq  $1, %xmm15, %rsi
        movq     (%rbx,%rax,8), %rax
        movq     (%rbx,%rcx,8), %rcx
        movq     (%rbx,%rdx,8), %rdx
        movq     (%rbx,%rsi,8), %rsi
        vmovq    %rax, %xmm7
        vpinsrq  $1, %rcx, %xmm7, %xmm7
        vmovq    %rdx, %xmm14
        vpinsrq  $1, %rsi, %xmm14, %xmm14
        vinserti128 $1, %xmm14, %ymm7, %ymm7  /* ymm7 = 4 values      */

        /* cond = (key > val);  only meaningful in active lanes            */
        vpcmpgtq %ymm7, %ymm0, %ymm8        /* ymm8 = key > val       */

        /* masks of the lanes that really have to change                   */
        vpand    %ymm8, %ymm5, %ymm9         /* m1 = act & cond        */
        vpandn   %ymm5, %ymm8, %ymm10        /* m2 = act & ~cond       */

        vpaddq   %ymm13, %ymm4, %ymm11       /* ymm11 = mid + 1        */

        /* lo = m1 ? mid+1 : lo ;  hi = m2 ? mid : hi                     */
        vpblendvb %ymm9, %ymm11, %ymm1, %ymm1
        vpblendvb %ymm10, %ymm4, %ymm2, %ymm2

        decq    %r11
        jnz     .Lvec_step

        /* all four lanes converged: lo == answer                          */
        vmovdqu %ymm1, (%r13)
        addq    $32, %r12
        addq    $32, %r13
        decq    %r14
        jnz     .Lvec_group

        .p2align 4
.Ltail:
        testq   %r15, %r15
        jz      .Ldone

        .p2align 4
.Ltail_key:
        movq    (%r12), %rcx                /* rcx = key              */
        addq    $8, %r12
        xorl    %eax, %eax                  /* lo = 0                 */
        movq    %rbp, %rdx                  /* hi = n                 */

        .p2align 4
.Ltail_search:
        cmpq    %rdx, %rax
        jae     .Ltail_store                /* lo == hi: done         */
        leaq    (%rax,%rdx), %r9
        shrq    %r9                         /* mid = (lo + hi) >> 1   */
        movq    (%rbx,%r9,8), %r10          /* value = sorted[mid]    */
        leaq    1(%r9), %r11                /* mid + 1                */
        cmpq    %r10, %rcx                  /* key vs value (signed)  */
        cmovgq  %r11, %rax                  /* key > value -> lo=mid+1 */
        cmovleq %r9, %rdx                   /* else         -> hi=mid */
        jmp     .Ltail_search

.Ltail_store:
        movq    %rax, (%r13)
        addq    $8, %r13
        decq    %r15
        jnz     .Ltail_key

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
```
