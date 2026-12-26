/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 *   rdi = n          rsi = sorted        rdx = q
 *   rcx = keys       r8  = idx
 *
 * x86-64 System V, AT&T syntax (GNU as), AVX2 used for the hot path.
 *
 * Strategy
 * --------
 * Four binary searches are carried out simultaneously with AVX2 64-bit
 * masked gathers.  Every lane keeps its own (lo, hi) pair in two ymm
 * registers; a lane that has finished (hi <= lo) is simply masked out of
 * the gather, so it is never dereferenced.
 *
 * The number of rounds is floor(log2(n)) + 1, which is enough for
 * hi - lo to reach 0 in every lane (the gap at least halves every round).
 * Since remaining rounds are still executed on finished lanes, such a lane
 * may end up as (e+1, e) instead of (e, e); the correct answer is therefore
 * min(vlo, vhi), computed at the end.
 *
 * Zero to three keys left over are processed by a plain scalar loop.
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        /* Fewer than four keys -> scalar code only                    */
        cmpq    $4, %rdx
        jb      .L_tail

        /* r10 = floor(log2(n)) + 1  (number of rounds per batch)      */
        movq    %rdi, %r10
        bsrq    %r10, %r10
        incq    %r10

        /* ymm8 = {1,1,1,1}                                            */
        vpcmpeqq %ymm7, %ymm7, %ymm8
        vpsrlq   $63, %ymm8, %ymm8

.L_vec_loop:
        vpbroadcastq %rdi, %ymm1        /* vhi = n                      */
        vpxor   %ymm0, %ymm0, %ymm0     /* vlo = 0                      */
        vmovdqu (%rcx), %ymm6           /* four keys                    */
        movq    %r10, %r11              /* loop counter                 */

.L_bs_loop:
        vpaddq  %ymm1, %ymm0, %ymm2     /* ymm2 = vlo + vhi             */
        vpsrlq  $1, %ymm2, %ymm2        /* vmid = (vlo + vhi) / 2       */

        /* active lanes: vhi > vlo   (ymm5 becomes the gather mask)     */
        vpcmpgtq %ymm0, %ymm1, %ymm5

        vpxor   %ymm3, %ymm3, %ymm3
        /* ymm3 = sorted[vmid]; masked-off lanes keep the zeros         */
        vpgatherqq (%rsi,%ymm2,8), %ymm5, %ymm3

        /* ymm4 = (key > sorted[vmid])  <=>  sorted[vmid] < key         */
        vpcmpgtq %ymm3, %ymm6, %ymm4

        vpaddq   %ymm8, %ymm2, %ymm3    /* vmid + 1                     */
        /* vlo = cmp ? vmid + 1 : vlo                                    */
        vpblendvb %ymm4, %ymm3, %ymm0, %ymm0
        /* vhi = cmp ? vhi : vmid                                        */
        vpblendvb %ymm4, %ymm1, %ymm2, %ymm1

        decq    %r11
        jnz     .L_bs_loop

        /* result = min(vlo, vhi)                                        */
        vpcmpgtq %ymm1, %ymm0, %ymm4    /* ymm4 = (vlo > vhi)           */
        vpblendvb %ymm4, %ymm1, %ymm0, %ymm3
        vmovdqu %ymm3, (%r8)

        addq    $32, %rcx
        addq    $32, %r8
        subq    $4, %rdx
        cmpq    $4, %rdx
        jae     .L_vec_loop

        /* 0 .. 3 keys are left in rdx                                   */
.L_tail:
        testq   %rdx, %rdx
        jz      .L_done

.L_tail_loop:
        movq    (%rcx), %r9             /* key                          */
        xorl    %r10d, %r10d            /* lo = 0                       */
        movq    %rdi, %r11              /* hi = n                       */

.L_bin_loop:
        cmpq    %r11, %r10              /* lo - hi                      */
        jge     .L_answer

        leaq    (%r10,%r11), %rax       /* lo + hi                      */
        shrq    $1, %rax                /* mid = (lo + hi) / 2          */
        cmpq    %r9, (%rsi,%rax,8)      /* sorted[mid] - key            */
        jge     .L_keep_hi

        leaq    1(%rax), %r10           /* lo = mid + 1                 */
        jmp     .L_bin_loop

.L_keep_hi:
        movq    %rax, %r11              /* hi = mid                     */
        jmp     .L_bin_loop

.L_answer:
        movq    %r10, (%r8)             /* idx[t] = lo                  */
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .L_tail_loop

.L_done:
        ret
        .size   lower_bound, .-lower_bound
