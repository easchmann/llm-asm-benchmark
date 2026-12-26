/*
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * For each key: idx[t] = first index i with sorted[i] >= keys[t]
 * (standard lower_bound via binary search).
 *
 * Register map (SysV x86-64):
 *   rdi = n            (kept)
 *   rsi = sorted       (kept)
 *   rdx = q, then remaining queries
 *   rcx = keys cursor
 *   r8  = idx cursor
 *   rax, r9, r10, r11  scalar scratch / tail search
 *
 * Vector path processes 4 queries at a time with AVX2 gather.
 * Remaining 1..3 queries handled by a scalar tail loop.
 * No calls, no stack usage, no callee-saved registers touched.
 *
 * Vector roles:
 *   ymm0  = keys block (4 longs)
 *   ymm1  = lo vector
 *   ymm2  = hi vector
 *   ymm3  = mid vector
 *   ymm4  = gathered sorted[mid]
 *   ymm5  = cmp mask (sorted[mid] < key)
 *   ymm6  = active mask (lo < hi); must live in its own register
 *           because the gather DISTROYS its own mask operand
 *           (bits of lanes that were gathered are cleared).
 *   ymm7  = mid + 1
 *   ymm8  = broadcast constant 1
 *   ymm9  = scratch (hi-lo, blend mask)
 *   ymm10 = scratch (broadcast n source, copy of active mask for the gather)
 *
 * Fixes over the previous attempt:
 *   - vpbroadcastq from a GPR does not exist in AVX2 (only in AVX-512
 *     EVEX encoding, which SIGILLs on non-AVX-512 cores). We now move n
 *     into an xmm with vmovq and broadcast from there.
 *   - vpandn operand order: AT&T `vpandn a, b, dst` yields dst =
 *     ~b & a; the previous code had the wrong pair, producing 0.
 *   - The AVX2 gather writes back into its mask register (clears bits
 *     of successfully gathered lanes), so the active mask is copied to
 *     a scratch register before the gather and the ORIGINAL mask is
 *     used for the blends and the loop latch.
 */

    .text
    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    /* ymm8 = broadcast 1 (for mid+1) */
    mov            $1, %rax
    vmovq          %rax, %xmm8
    vpbroadcastq   %xmm8, %ymm8

    /* ---------- main loop: blocks of 4 queries ---------- */
.Lblock:
    cmp            $4, %rdx
    jb             .Ltail

    /* load 4 keys */
    vmovdqu        (%rcx), %ymm0
    /* lo = 0, hi = n  (AVX2 has no GPR->broadcast, go via xmm) */
    vpxor          %ymm1, %ymm1, %ymm1
    mov            %rdi, %rax
    vmovq          %rax, %xmm10
    vpbroadcastq   %xmm10, %ymm2

.Linner:
    /* ymm9 = hi - lo */
    vpsubq         %ymm1, %ymm2, %ymm9
    /* ymm9 = (hi - lo) / 2   (floor, qword logical shift; hi-lo >= 0) */
    vpsrlq         $1, %ymm9, %ymm9
    /* ymm3 = mid = lo + (hi-lo)/2 */
    vpaddq         %ymm9, %ymm1, %ymm3
    /* ymm6 = active = (hi > lo), i.e. lo < hi (signed) */
    vpcmpgtq       %ymm1, %ymm2, %ymm6
    /* copy of the active mask for the gather: vpgatherqq zeroes the
       bits of the lanes it actually loads, and we still need the
       original mask afterwards. */
    vmovdqa        %ymm6, %ymm10
    /* ymm4 = sorted[mid] for active lanes (masked gather, vsib=8) */
    vpgatherqq     %ymm4, (%rsi,%ymm3,8), %ymm10
    /* ymm5 = (key > sorted[mid])  <=>  sorted[mid] < key */
    vpcmpgtq       %ymm4, %ymm0, %ymm5
    /* dead lanes must not update lo/hi: cmp &= active */
    vpand          %ymm5, %ymm6, %ymm5
    /* ymm7 = mid + 1 */
    vpaddq         %ymm8, %ymm3, %ymm7
    /* lo = cmp ? mid+1 : lo */
    vpblendvb      %ymm5, %ymm7, %ymm1, %ymm1
    /* ymm9 = notcmp = ~cmp & active
       (AT&T: vpandn a, b, dst -> dst = ~b & a) */
    vpandn         %ymm6, %ymm5, %ymm9
    /* hi = notcmp ? mid : hi */
    vpblendvb      %ymm9, %ymm3, %ymm2, %ymm2
    /* loop while some lane is still active */
    vptest         %ymm6, %ymm6
    jnz            .Linner

    /* store 4 results */
    vmovdqu        %ymm1, (%r8)
    add            $32, %rcx
    add            $32, %r8
    sub            $4, %rdx
    jmp            .Lblock

    /* ---------- tail: 1..3 remaining queries, scalar ---------- */
.Ltail:
    test           %rdx, %rdx
    jz             .Ldone

.Ltailq:
    mov            (%rcx), %rax        /* key */
    xor            %r11d, %r11d        /* lo = 0 */
    mov            %rdi, %r10          /* hi = n */

.Lssearch:
    cmp            %r11, %r10
    je             .Lstore             /* lo == hi -> done */

    /* mid = lo + (hi - lo) / 2 */
    mov            %r10, %r9
    sub            %r11, %r9
    shr            $1, %r9
    add            %r11, %r9

    cmp            (%rsi,%r9,8), %rax  /* key - sorted[mid] */
    jg             .Luplo              /* key > sorted[mid] -> lo = mid+1 */
    mov            %r9, %r10           /* sorted[mid] >= key -> hi = mid */
    jmp            .Lssearch

.Luplo:
    lea            1(%r9), %r9
    mov            %r9, %r11           /* lo = mid + 1 */
    jmp            .Lssearch

.Lstore:
    mov            %r11, (%r8)
    add            $8, %rcx
    add            $8, %r8
    dec            %rdx
    jnz            .Ltailq

.Ldone:
    ret

    .size lower_bound, . - lower_bound
